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
		"data.save": "action_save",
		"data.savelocal": "action_save_local",
		"data.load": "action_load",
		"data.loadlocal": "action_load_local",
		"data.savestate": "action_save_state",
		"data.savestatelocal": "action_save_state_local",
		"data.loadstate": "action_load_state",
		"data.loadstatelocal": "action_load_state_local",
		"data.liststates": "action_list_states",
		"data.savequickstate": "action_save_quick_state",
		"data.loadquickstate": "action_load_quick_state",
		"runtime.savedata": "action_runtime_save",
		"runtime.loaddata": "action_runtime_load",
		"runtime.ifdataexist": "action_runtime_if_exists",
		"runtime.quit": "action_quit",
		"system.copytext": "action_copy_text",
		"system.fullscreen": "action_fullscreen",
		"system.quit": "action_system_quit",
		"system.openurl": "action_open_url",
		"system.ifhorizontal": "action_if_horizontal",
		"system.ifvertical": "action_if_vertical",
		"system.calljs": "action_system_calljs",
	}
	for action_name in map:
		engine.handlers[action_name] = Callable(self, String(map[action_name]))


## --- data.* -----------------------------------------------------------------
##
## The remote actions (data.save/load/savestate/loadstate/liststates and the
## quick state pair) are simulated entirely with the local store: remote and
## local counterparts share the same implementation and data location.

func action_save(params: Array, events: Dictionary) -> bool:
	return _save_values(params, events, "data.save")


func action_save_local(params: Array, events: Dictionary) -> bool:
	return _save_values(params, events, "data.savelocal")


func _save_values(params: Array, events: Dictionary, label: String) -> bool:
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
	TilBuciLog.info("data", label, {"name": save_name, "values": values.size(), "ok": ok})
	engine.run_event(events, "success" if ok else "error")
	return ok


func action_load(params: Array, events: Dictionary) -> bool:
	return _load_values(params, events, "data.load")


func action_load_local(params: Array, events: Dictionary) -> bool:
	return _load_values(params, events, "data.loadlocal")


func _load_values(params: Array, events: Dictionary, label: String) -> bool:
	if params.is_empty():
		engine.run_event(events, "error")
		return false
	var movie_id := _movie_id()
	var save_name: String = engine.resolve_string(params[0])
	var values: Array = engine.local.load_values(movie_id, save_name)
	if movie_id.is_empty() or values.is_empty():
		TilBuciLog.warning("data", label + " without data", {"name": save_name})
		engine.run_event(events, "error")
		return false
	var applied: int = engine.vars.apply_values(values)
	TilBuciLog.info("data", label, {"name": save_name, "values": applied})
	engine.run_event(events, "success")
	return true


func action_save_state(params: Array, events: Dictionary) -> bool:
	return _save_state(params, events, "data.savestate")


func action_save_state_local(params: Array, events: Dictionary) -> bool:
	return _save_state(params, events, "data.savestatelocal")


func _save_state(params: Array, events: Dictionary, label: String) -> bool:
	var movie_id := _movie_id()
	var scene_id := ""
	var keyframe := 0
	if engine.surface != null and engine.surface.scene != null:
		scene_id = engine.surface.scene.id
		keyframe = engine.surface.current_keyframe
	var about := ""
	if not params.is_empty():
		about = engine.resolve_string(params[0])
	var values: Array = engine.vars.snapshot_values()
	var record: Dictionary = {}
	if not movie_id.is_empty():
		record = engine.local.save_named_state(movie_id, values, scene_id, keyframe, about)
	var ok: bool = not record.is_empty()
	TilBuciLog.info("data", label, {
		"scene": scene_id,
		"keyframe": keyframe,
		"values": values.size(),
		"about": about,
		"ok": ok,
	})
	engine.run_event(events, "success" if ok else "error")
	return ok


func action_load_state(params: Array, events: Dictionary) -> bool:
	if params.is_empty():
		engine.run_event(events, "error")
		return false
	var movie_id := _movie_id()
	var state_id: String = engine.resolve_string(params[0])
	if movie_id.is_empty() or state_id.is_empty():
		engine.run_event(events, "error")
		return false
	var state: Dictionary = engine.local.load_named_state(movie_id, state_id)
	if state.is_empty():
		TilBuciLog.warning("data", "data.loadstate without a matching state", {
			"id": state_id,
			"movie": movie_id,
		})
		engine.run_event(events, "error")
		return false
	return _apply_state(state, events, "data.loadstate")


func action_load_state_local(_params: Array, events: Dictionary) -> bool:
	var movie_id := _movie_id()
	var state: Dictionary = engine.local.load_state(movie_id)
	if movie_id.is_empty() or state.is_empty():
		TilBuciLog.warning("data", "data.loadstatelocal without a saved state", {"movie": movie_id})
		engine.run_event(events, "error")
		return false
	return _apply_state(state, events, "data.loadstatelocal")


## Simulates the remote state selection window: the native runtime has no
## fixed selection UI, so it loads the newest saved state (first entry of the
## local list, as if selected in the web player's list).
func action_list_states(_params: Array, events: Dictionary) -> bool:
	var movie_id := _movie_id()
	var states: Array = engine.local.list_states(movie_id) if not movie_id.is_empty() else []
	if states.is_empty():
		TilBuciLog.warning("data", "data.liststates without saved states", {"movie": movie_id})
		engine.run_event(events, "error")
		return false
	var chosen: Dictionary = {}
	if states[0] is Dictionary:
		chosen = states[0]
	if chosen.is_empty():
		engine.run_event(events, "error")
		return false
	return _apply_state(chosen, events, "data.liststates")


func action_save_quick_state(params: Array, events: Dictionary) -> bool:
	var movie_id := _movie_id()
	var scene_id := ""
	var keyframe := 0
	if engine.surface != null and engine.surface.scene != null:
		scene_id = engine.surface.scene.id
		keyframe = engine.surface.current_keyframe
	var about := ""
	if not params.is_empty():
		about = engine.resolve_string(params[0])
	var values: Array = engine.vars.snapshot_values()
	var ok: bool = not movie_id.is_empty() and engine.local.save_quick_state(
			movie_id, values, scene_id, keyframe, about)
	TilBuciLog.info("data", "data.savequickstate", {
		"scene": scene_id,
		"keyframe": keyframe,
		"values": values.size(),
		"about": about,
		"ok": ok,
	})
	engine.run_event(events, "success" if ok else "error")
	return ok


func action_load_quick_state(_params: Array, events: Dictionary) -> bool:
	var movie_id := _movie_id()
	var state: Dictionary = engine.local.load_quick_state(movie_id)
	if movie_id.is_empty() or state.is_empty():
		TilBuciLog.warning("data", "data.loadquickstate without a quick state", {"movie": movie_id})
		engine.run_event(events, "error")
		return false
	return _apply_state(state, events, "data.loadquickstate")


func _apply_state(state: Dictionary, events: Dictionary, label: String) -> bool:
	var values := TilBuciUtil.to_array(state.get("values", []))
	var applied: int = engine.vars.apply_values(values)
	var scene_id := TilBuciUtil.to_string_safe(state.get("scene", ""), "")
	if not scene_id.is_empty() and engine.surface != null:
		engine.surface.goto_scene(scene_id)
		var keyframe := TilBuciUtil.to_int(state.get("keyframe", 0), 0)
		if keyframe > 0:
			engine.surface.load_keyframe(keyframe, false)
	TilBuciLog.info("data", label, {"scene": scene_id, "values": applied})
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


## Ends the Godot runtime (desktop appQuit in the Haxe player). Hosts and tests
## can intercept it through engine.quit_handler.
func action_system_quit(_params: Array, _events: Dictionary) -> bool:
	return engine.quit_runtime()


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
