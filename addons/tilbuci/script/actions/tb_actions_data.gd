# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciActionsData
extends RefCounted
## Local persistence (data.*local, runtime.savedata/loaddata) and the system
## actions that make sense in a native Godot host.

var engine


func _init(engine_ref) -> void:
	engine = engine_ref


func register() -> void:
	var map := {
		"data.savelocal": "action_save_local",
		"data.loadlocal": "action_load_local",
		"data.savestatelocal": "action_save_state_local",
		"data.loadstatelocal": "action_load_state_local",
		"runtime.savedata": "action_runtime_save",
		"runtime.loaddata": "action_runtime_load",
		"runtime.ifdataexist": "action_runtime_if_exists",
		"runtime.quit": "action_quit",
		"system.copytext": "action_copy_text",
		"system.fullscreen": "action_fullscreen",
		"system.openurl": "action_open_url",
		"system.ifhorizontal": "action_if_horizontal",
		"system.ifvertical": "action_if_vertical",
		"system.calljs": "action_system_calljs",
	}
	for action_name in map:
		engine.handlers[action_name] = Callable(self, String(map[action_name]))


## --- data.*local ------------------------------------------------------------

func action_save_local(params: Array, events: Dictionary) -> bool:
	if params.size() < 2:
		engine.run_event(events, "error")
		return false
	var movie_id := _movie_id()
	var values := _collect_values(params)
	if movie_id.is_empty() or values.is_empty():
		engine.run_event(events, "error")
		return false
	var save_name: String = engine.resolve_string(params[0])
	var ok: bool = engine.local.save_values(movie_id, save_name, values)
	TilBuciLog.info("data", "data.savelocal", {"name": save_name, "values": values.size(), "ok": ok})
	engine.run_event(events, "success" if ok else "error")
	return ok


func action_load_local(params: Array, events: Dictionary) -> bool:
	if params.is_empty():
		engine.run_event(events, "error")
		return false
	var movie_id := _movie_id()
	var save_name: String = engine.resolve_string(params[0])
	var values: Array = engine.local.load_values(movie_id, save_name)
	if movie_id.is_empty() or values.is_empty():
		TilBuciLog.warning("data", "data.loadlocal without data", {"name": save_name})
		engine.run_event(events, "error")
		return false
	var applied: int = engine.vars.apply_values(values)
	TilBuciLog.info("data", "data.loadlocal", {"name": save_name, "values": applied})
	engine.run_event(events, "success")
	return true


func action_save_state_local(_params: Array, events: Dictionary) -> bool:
	var movie_id := _movie_id()
	var scene_id := ""
	var keyframe := 0
	if engine.surface != null and engine.surface.scene != null:
		scene_id = engine.surface.scene.id
		keyframe = engine.surface.current_keyframe
	var values: Array = engine.vars.snapshot_values()
	var ok: bool = not movie_id.is_empty() and engine.local.save_state(
			movie_id, values, scene_id, keyframe)
	TilBuciLog.info("data", "data.savestatelocal", {
		"scene": scene_id,
		"keyframe": keyframe,
		"values": values.size(),
		"ok": ok,
	})
	engine.run_event(events, "success" if ok else "error")
	return ok


func action_load_state_local(_params: Array, events: Dictionary) -> bool:
	var movie_id := _movie_id()
	var state: Dictionary = engine.local.load_state(movie_id)
	var values := TilBuciUtil.to_array(state.get("values", []))
	if movie_id.is_empty() or values.is_empty():
		TilBuciLog.warning("data", "data.loadstatelocal without a saved state", {"movie": movie_id})
		engine.run_event(events, "error")
		return false
	engine.vars.apply_values(values)
	var scene_id := TilBuciUtil.to_string_safe(state.get("scene", ""), "")
	if not scene_id.is_empty() and engine.surface != null:
		engine.surface.goto_scene(scene_id)
		var keyframe := TilBuciUtil.to_int(state.get("keyframe", 0), 0)
		if keyframe > 0:
			engine.surface.load_keyframe(keyframe, false)
	TilBuciLog.info("data", "data.loadstatelocal", {"scene": scene_id, "values": values.size()})
	engine.run_event(events, "success")
	return true


## --- runtime data files -----------------------------------------------------

func action_runtime_save(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var movie_id := _movie_id()
	var file_name: String = engine.resolve_string(params[0])
	if movie_id.is_empty():
		return false
	return engine.local.save_runtime(movie_id, file_name, engine.vars.snapshot_values())


func action_runtime_load(params: Array, events: Dictionary) -> bool:
	if params.is_empty():
		engine.run_event(events, "error")
		return false
	var movie_id := _movie_id()
	var file_name: String = engine.resolve_string(params[0])
	var values: Array = engine.local.load_runtime(movie_id, file_name)
	if movie_id.is_empty() or values.is_empty():
		TilBuciLog.warning("data", "runtime.loaddata without data", {"name": file_name})
		engine.run_event(events, "error")
		return false
	engine.vars.apply_values(values)
	engine.run_event(events, "success")
	return true


func action_runtime_if_exists(params: Array, events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var exists: bool = engine.local.has_runtime(_movie_id(), engine.resolve_string(params[0]))
	return engine.run_event(events, "then" if exists else "else")


func action_quit(_params: Array, _events: Dictionary) -> bool:
	# Kept as a no-op so a movie exported to a kiosk cannot close the host
	# process by accident; hosts may listen to action_failed if they want it.
	TilBuciLog.info("data", "runtime.quit ignored by the Godot host")
	return true


## --- system actions applicable to a native host ---------------------------

func action_copy_text(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	DisplayServer.clipboard_set(engine.resolve_string(params[0]))
	return true


func action_fullscreen(_params: Array, _events: Dictionary) -> bool:
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN \
			or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	return true


func action_open_url(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var url: String = engine.resolve_string(params[0])
	if url.is_empty():
		return false
	return OS.shell_open(url) == OK


func action_if_horizontal(_params: Array, events: Dictionary) -> bool:
	var horizontal: bool = engine.surface == null or engine.surface.orientation() == "horizontal"
	return engine.run_event(events, "then" if horizontal else "else")


func action_if_vertical(_params: Array, events: Dictionary) -> bool:
	var vertical: bool = engine.surface != null and engine.surface.orientation() == "vertical"
	return engine.run_event(events, "then" if vertical else "else")


## --- host bridge ------------------------------------------------------------

## Mirrors system.calljs from the Haxe player: param[0] is the host callback
## name and param[1..7] are string arguments passed in order. Arguments accept
## the same "$var" substitution as the rest of the script.
func action_system_calljs(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		TilBuciLog.warning("system", "system.calljs without a function name")
		engine.action_failed.emit("system.calljs", "missing_callback_name")
		return false
	var callback_name: String = engine.resolve_string(params[0])
	if callback_name.is_empty():
		engine.action_failed.emit("system.calljs", "missing_callback_name")
		return false
	var args: Array = []
	# Name + up to seven string arguments; extra entries are ignored.
	var limit := mini(params.size(), 8)
	for index in range(1, limit):
		args.append(engine.resolve_string(params[index]))
	TilBuciLog.info("system", "system.calljs", {"name": callback_name, "args": args.size()})
	return engine.call_host(callback_name, args)


## --- helpers ----------------------------------------------------------------

func _movie_id() -> String:
	if engine.surface == null or engine.surface.movie == null:
		return ""
	return engine.surface.movie.id


## Reads "S:name", "I:name", "F:name" and "B:name" parameters, like the Haxe
## player does for data.savelocal.
func _collect_values(params: Array) -> Array:
	var values: Array = []
	for index in range(1, params.size()):
		var entry := _value_obj(engine.resolve_string(params[index]))
		if not entry.is_empty():
			values.append(entry)
	return values


func _value_obj(spec: String) -> Dictionary:
	var parts := spec.split(":")
	if parts.size() != 2:
		return {}
	var variable_name := parts[1].strip_edges()
	if variable_name.is_empty():
		return {}
	match parts[0]:
		"S":
			return {"n": variable_name, "t": "S", "v": engine.resolve_string("$" + variable_name)}
		"F":
			return {"n": variable_name, "t": "F", "v": engine.resolve_float("#" + variable_name)}
		"I":
			return {"n": variable_name, "t": "I", "v": engine.resolve_int("#" + variable_name)}
		"B":
			return {"n": variable_name, "t": "B", "v": engine.resolve_bool("?" + variable_name)}
	return {}
