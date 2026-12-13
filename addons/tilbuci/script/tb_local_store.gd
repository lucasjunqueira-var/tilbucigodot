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


func save_state(movie_id: String, values: Array, scene_id: String, keyframe: int) -> bool:
	var path := movie_dir(movie_id).path_join(STATE_FILE)
	return _write_json(path, {
		"values": values,
		"scene": scene_id,
		"keyframe": keyframe,
	})


func load_state(movie_id: String) -> Dictionary:
	return _read_json(movie_dir(movie_id).path_join(STATE_FILE))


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
