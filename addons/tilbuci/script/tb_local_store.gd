# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciLocalStore
extends RefCounted
## Local persistence for data.*local, runtime.savedata/loaddata and states.
##
## The HTML5 player uses SharedObject/IndexedDB. In Godot the equivalent is a
## per-movie folder under user://. Values keep the player format
## ({"n": name, "t": "S|I|F|B", "v": value}) so snippets written for the web
## player stay compatible.

const DEFAULT_ROOT := "user://tilbuci/data"
const STATE_FILE := "state.json"
const STATES_FILE := "states.json"
const QUICK_STATE_FILE := "quick_state.json"
const MAX_STATES := 3
const RUNTIME_FORMAT := "tilbuci-vars"


func movie_dir(movie_id: String) -> String:
	return root_path().path_join(_safe_name(movie_id))


func save_values(movie_id: String, save_name: String, values: Array) -> bool:
	var path := movie_dir(movie_id).path_join(_safe_name(save_name) + ".json")
	return _write_json(path, {"values": values})


func load_values(movie_id: String, save_name: String) -> Array:
	var path := movie_dir(movie_id).path_join(_safe_name(save_name) + ".json")
	var data := _read_json(path)
	return TilBuciUtil.to_array(data.get("values", []))


## Saves a named state in the local state list. The list keeps the newest
## MAX_STATES entries (the remote player keeps up to three states per movie),
## with the newest first, and returns the stored record ({} on failure).
func save_named_state(movie_id: String, values: Array, scene_id: String,
		keyframe: int, about: String) -> Dictionary:
	if movie_id.is_empty():
		return {}
	_state_serial += 1
	var record := {
		"id": "state_%d_%d" % [int(Time.get_unix_time_from_system() * 1000.0), _state_serial],
		"about": about,
		"date": Time.get_datetime_string_from_system(false, true),
		"values": values,
		"scene": scene_id,
		"keyframe": keyframe,
	}
	var states: Array = list_states(movie_id)
	states.push_front(record)
	if states.size() > MAX_STATES:
		states = states.slice(0, MAX_STATES)
	if not _write_json(movie_dir(movie_id).path_join(STATES_FILE), {"states": states}):
		return {}
	return record


## Legacy single-state entry point (data.savestatelocal/data.savestate);
## stores the state in the local state list like the remote player does.
func save_state(movie_id: String, values: Array, scene_id: String, keyframe: int) -> bool:
	return not save_named_state(movie_id, values, scene_id, keyframe, "").is_empty()


## Lists the saved states, newest first.
func list_states(movie_id: String) -> Array:
	if movie_id.is_empty():
		return []
	var data := _read_json(movie_dir(movie_id).path_join(STATES_FILE))
	var raw := TilBuciUtil.to_array(data.get("states", []))
	var states: Array = []
	for entry in raw:
		if entry is Dictionary:
			states.append(entry)
	return states


## Loads a state by id; an empty id returns the newest state. Falls back to
## the legacy state.json file when no state list exists yet.
func load_named_state(movie_id: String, state_id: String = "") -> Dictionary:
	if movie_id.is_empty():
		return {}
	var states: Array = list_states(movie_id)
	if state_id.is_empty():
		if not states.is_empty() and states[0] is Dictionary:
			return states[0]
		return _read_json(movie_dir(movie_id).path_join(STATE_FILE))
	for entry in states:
		if entry is Dictionary and TilBuciUtil.to_string_safe(entry.get("id", ""), "") == state_id:
			return entry
	return {}


func load_state(movie_id: String) -> Dictionary:
	return load_named_state(movie_id, "")


## Saves the quick state; a new quick state overrides the previous one.
func save_quick_state(movie_id: String, values: Array, scene_id: String,
		keyframe: int, about: String) -> bool:
	if movie_id.is_empty():
		return false
	return _write_json(movie_dir(movie_id).path_join(QUICK_STATE_FILE), {
		"id": "quick",
		"about": about,
		"date": Time.get_datetime_string_from_system(false, true),
		"values": values,
		"scene": scene_id,
		"keyframe": keyframe,
	})


func load_quick_state(movie_id: String) -> Dictionary:
	if movie_id.is_empty():
		return {}
	return _read_json(movie_dir(movie_id).path_join(QUICK_STATE_FILE))


func save_runtime(movie_id: String, file_name: String, values: Array) -> bool:
	var path := _runtime_path(movie_id, file_name)
	return _write_json(path, {
		"format": RUNTIME_FORMAT,
		"movie": movie_id,
		"values": values,
	})


func load_runtime(movie_id: String, file_name: String) -> Array:
	var data := _read_json(_runtime_path(movie_id, file_name))
	if TilBuciUtil.to_string_safe(data.get("format", ""), "") != RUNTIME_FORMAT:
		return []
	return TilBuciUtil.to_array(data.get("values", []))


func has_runtime(movie_id: String, file_name: String) -> bool:
	return FileAccess.file_exists(_runtime_path(movie_id, file_name))


func clear_movie(movie_id: String) -> void:
	var path := movie_dir(movie_id)
	var access := DirAccess.open(path)
	if access == null:
		return
	access.list_dir_begin()
	var entry := access.get_next()
	while entry != "":
		if not access.current_is_dir():
			access.remove(entry)
		entry = access.get_next()
	access.list_dir_end()


## --- internals --------------------------------------------------------------

## Overridable for tests; defaults to user://tilbuci/data.
var custom_root: String = ""
var _state_serial: int = 0


func root_path() -> String:
	return custom_root if not custom_root.is_empty() else DEFAULT_ROOT


func _runtime_path(movie_id: String, file_name: String) -> String:
	return movie_dir(movie_id).path_join(_safe_name(file_name) + "." + _safe_name(movie_id) + ".json")


func _safe_name(value: String) -> String:
	var clean := value.strip_edges().replace("/", "_").replace("\\", "_").replace(":", "_")
	if clean.is_empty():
		clean = "unnamed"
	return clean


func _write_json(path: String, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		TilBuciLog.error("data", "Failed to write local data", {"path": path})
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	return true


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		TilBuciLog.warning("data", "Invalid local data", {"path": path})
		return {}
	return parsed
