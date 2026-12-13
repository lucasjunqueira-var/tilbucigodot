# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciActionsTarget
extends RefCounted
## Target navigation (target.*): on-screen crosshair moved by keyboard/gamepad.
##
## Mirrors the target actions from the Haxe player (Target.hx / MovieArea.hx):
## when the target is visible the arrows/d-pad move it and the trigger button
## activates the instance under it.

var engine


func _init(engine_ref) -> void:
	engine = engine_ref


func register() -> void:
	var map := {
		"target.show": "action_show",
		"target.hide": "action_hide",
		"target.toggle": "action_toggle",
		"target.setposition": "action_set_position",
		"target.clear": "action_clear",
		"target.set": "action_set",
	}
	for action_name in map:
		engine.handlers[action_name] = Callable(self, String(map[action_name]))


func action_show(_params: Array, _events: Dictionary) -> bool:
	var surface = engine.surface
	if surface == null:
		return false
	surface.show_target()
	return true


func action_hide(_params: Array, _events: Dictionary) -> bool:
	var surface = engine.surface
	if surface == null:
		return false
	surface.hide_target()
	return true


func action_toggle(_params: Array, _events: Dictionary) -> bool:
	var surface = engine.surface
	if surface == null:
		return false
	surface.toggle_target()
	return true


func action_set_position(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var surface = engine.surface
	if surface == null:
		return false
	# Haxe uses parseInt for both coordinates.
	surface.set_target_position(Vector2(
		float(engine.resolve_int(params[0])),
		float(engine.resolve_int(params[1]))
	))
	return true


func action_clear(_params: Array, _events: Dictionary) -> bool:
	var surface = engine.surface
	if surface == null:
		return false
	surface.clear_target_graphic()
	return true


func action_set(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var surface = engine.surface
	if surface == null:
		return false
	return surface.set_target_graphic(engine.resolve_string(params[0]))
