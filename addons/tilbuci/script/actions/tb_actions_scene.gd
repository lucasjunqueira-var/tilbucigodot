# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciActionsScene
extends RefCounted
## Scene, movie navigation, mouse and snippet actions.

var engine


func _init(engine_ref) -> void:
	engine = engine_ref


func register() -> void:
	var map := {
		"scene.load": "action_load",
		"scene.loadkeyframe": "action_load_keyframe",
		"scene.nextkeyframe": "action_next_keyframe",
		"scene.previouskeyframe": "action_previous_keyframe",
		"scene.loadfirstkeyframe": "action_first_keyframe",
		"scene.loadlastkeyframe": "action_last_keyframe",
		"scene.play": "action_play",
		"scene.pause": "action_pause",
		"scene.playpause": "action_play_pause",
		"scene.navigate": "action_navigate",
		"scene.historyback": "action_history_back",
		"movie.load": "action_movie_load",
		"animation.method": "action_animation_method",
		"system.setkftime": "action_set_keyframe_time",
		"scene.shake": "action_shake",
		"scene.zoomset": "action_zoom_set",
		"scene.zoomreset": "action_zoom_reset",
		"scene.zoomincrease": "action_zoom_increase",
		"scene.zoomdecrease": "action_zoom_decrease",
		"scene.reset": "action_scene_reset",
		"scene.movecenter": "action_move_center",
		"scene.movetop": "action_move_top",
		"scene.movebottom": "action_move_bottom",
		"scene.moveleft": "action_move_left",
		"scene.moveright": "action_move_right",
		"scene.movereset": "action_move_reset",
		"scene.move": "action_scene_move",
		"mouse.hide": "action_mouse_hide",
		"mouse.show": "action_mouse_show",
		"snippets.load": "action_snippets_load",
		"snippets.unload": "action_snippets_unload",
		"run": "action_run_snippet",
		"timer.set": "action_timer_set",
		"timer.clear": "action_timer_clear",
		"timer.clearall": "action_timer_clear_all",
	}
	for action_name in map:
		engine.handlers[action_name] = Callable(self, String(map[action_name]))


func action_load(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.surface.goto_scene(engine.resolve_string(params[0]))


func action_load_keyframe(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	# The action parameter is 1-based ("keyframe numbers start at 1"), like the
	# Haxe parser does with parseInt(param[0]) - 1.
	var index: int = engine.resolve_int(params[0]) - 1
	var scene = engine.surface.scene
	if index < 0 or scene == null or index >= scene.keyframe_count():
		TilBuciLog.warning("script", "Keyframe out of range", {
			"requested": engine.resolve_int(params[0]),
			"count": 0 if scene == null else scene.keyframe_count(),
		})
		return false
	return engine.surface.load_keyframe(index, true)


func action_next_keyframe(_params: Array, _events: Dictionary) -> bool:
	return engine.surface.next_keyframe()


func action_previous_keyframe(_params: Array, _events: Dictionary) -> bool:
	return engine.surface.previous_keyframe()


func action_first_keyframe(_params: Array, _events: Dictionary) -> bool:
	return engine.surface.load_keyframe(0, true)


func action_last_keyframe(_params: Array, _events: Dictionary) -> bool:
	var scene = engine.surface.scene
	if scene == null:
		return false
	return engine.surface.load_keyframe(maxi(0, scene.keyframe_count() - 1), true)


func action_play(_params: Array, _events: Dictionary) -> bool:
	engine.surface.play()
	return true


func action_pause(_params: Array, _events: Dictionary) -> bool:
	engine.surface.pause()
	return true


func action_play_pause(_params: Array, _events: Dictionary) -> bool:
	if engine.surface.playing:
		engine.surface.pause()
	else:
		engine.surface.play()
	return true


func action_navigate(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var scene = engine.surface.scene
	if scene == null:
		return false
	var direction: String = engine.resolve_string(params[0])
	var target: String = scene.navigation_target(direction)
	if target.is_empty():
		TilBuciLog.info("script", "Navigation without a destination", {"direction": direction})
		return false
	return engine.surface.goto_scene(target)


## Haxe ScriptParser: pops the last scene from the history and loads it without
## recording the scene being left (preventHistory).
func action_history_back(_params: Array, _events: Dictionary) -> bool:
	var surface = engine.surface
	if surface == null or surface.scene_history.is_empty():
		return false
	var target: String = surface.scene_history.pop_back()
	return surface.goto_scene(target, false)


func action_reset(_params: Array, _events: Dictionary) -> bool:
	return engine.surface.goto_scene(engine.surface.scene.id)


func action_movie_load(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.surface.load_movie_id(engine.resolve_string(params[0]))


func action_animation_method(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	engine.surface.animation_mode = engine.resolve_string(params[0])
	return true


## system.setkftime: value is in milliseconds and must be at least 250,
## storing movie.time in seconds like ScriptParser.
func action_set_keyframe_time(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.surface.set_keyframe_time_ms(engine.resolve_int(params[0]))


func action_shake(params: Array, events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	return engine.surface.scene_shake(engine.resolve_float(params[0]),
			engine.resolve_float(params[1]), events)


func action_zoom_set(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.surface.scene_zoom(engine.resolve_float(params[0]))


func action_zoom_reset(_params: Array, _events: Dictionary) -> bool:
	return engine.surface.scene_zoom(100.0)


func action_zoom_increase(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.surface.scene_change_zoom(engine.resolve_float(params[0]))


func action_zoom_decrease(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.surface.scene_change_zoom(-engine.resolve_float(params[0]))


func action_scene_reset(_params: Array, _events: Dictionary) -> bool:
	return engine.surface.scene_reset()


func action_move_center(_params: Array, _events: Dictionary) -> bool:
	return engine.surface.scene_move_center()


func action_move_top(_params: Array, _events: Dictionary) -> bool:
	return engine.surface.scene_move_top()


func action_move_bottom(_params: Array, _events: Dictionary) -> bool:
	return engine.surface.scene_move_bottom()


func action_move_left(_params: Array, _events: Dictionary) -> bool:
	return engine.surface.scene_move_left()


func action_move_right(_params: Array, _events: Dictionary) -> bool:
	return engine.surface.scene_move_right()


func action_move_reset(_params: Array, _events: Dictionary) -> bool:
	return engine.surface.scene_position_reset()


func action_scene_move(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	return engine.surface.scene_move(engine.resolve_float(params[0]), engine.resolve_float(params[1]))


func action_mouse_hide(_params: Array, _events: Dictionary) -> bool:
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
	return true


func action_mouse_show(_params: Array, _events: Dictionary) -> bool:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	return true


## Haxe returns true as soon as the group load is requested and reports the
## result through the success/error events (DataLoader). The Godot load is
## synchronous, so the event runs during this action, but the return value is
## kept the same (true whenever the group name is present).
func action_snippets_load(params: Array, events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var group_name: String = engine.resolve_string(params[0])
	var movie = engine.surface.movie
	if movie == null:
		engine.run_event(events, "error")
		return false
	var path: String = movie.media_dir().path_join("snippets").path_join(group_name + ".json")
	if engine.snippets.load_group_file(group_name, path):
		engine.run_event(events, "success")
	else:
		engine.run_event(events, "error")
	return true


## Like ScriptParser, unloading an unknown group is a no-op that still returns
## true; only a missing group name parameter returns false.
func action_snippets_unload(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	engine.snippets.unload_group(engine.resolve_string(params[0]))
	return true


func action_timer_set(params: Array, events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var timer_name: String = engine.resolve_string(params[0])
	var milliseconds: int = engine.resolve_int(params[1])
	var repeat: int = engine.resolve_int(params[2]) if params.size() > 2 else 0
	return engine.set_timer(timer_name, milliseconds, repeat, events)


func action_timer_clear(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.clear_timer(engine.resolve_string(params[0]))


func action_timer_clear_all(_params: Array, _events: Dictionary) -> bool:
	return engine.clear_all_timers()


func action_run_snippet(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var snippet_name: String = engine.resolve_string(params[0])
	if engine.snippets.has(snippet_name):
		return engine.run(engine.snippets.actions(snippet_name), true)
	var movie = engine.surface.movie
	if movie != null and movie.actions.has(snippet_name):
		return engine.run(movie.named_action(snippet_name), true)
	TilBuciLog.error("script", "Snippet not found", {"snippet": snippet_name})
	return false
