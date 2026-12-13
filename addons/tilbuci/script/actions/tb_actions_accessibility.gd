# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciActionsAccessibility
extends RefCounted
## Accessibility actions: viewport filters, focus mode and alt descriptions.

var engine


func _init(engine_ref) -> void:
	engine = engine_ref


func register() -> void:
	var map := {
		"accessibility.setdescription": "action_set_description",
		"accessibility.setshader": "action_set_shader",
		"accessibility.changeshader": "action_change_shader",
		"accessibility.focuson": "action_focus_on",
		"accessibility.focusoff": "action_focus_off",
		"accessibility.focusooff": "action_focus_off",
		"accessibility.focusswitch": "action_focus_switch",
	}
	for action_name in map:
		engine.handlers[action_name] = Callable(self, String(map[action_name]))


func action_set_description(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var description: String = engine.resolve_string(params[0])
	var surface = engine.surface
	if surface == null:
		return false
	if params.size() > 1:
		var instance_name: String = engine.resolve_string(params[1])
		var node = surface.instance_node(instance_name)
		if node == null:
			return false
		node.set_alt_text(description)
		return true
	surface.a11y_description = description
	return true


func action_set_shader(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var surface = engine.surface
	if surface == null or surface.accessibility_display == null:
		return false
	return surface.accessibility_display.set_mode(engine.resolve_string(params[0]))


func action_change_shader(_params: Array, _events: Dictionary) -> bool:
	var surface = engine.surface
	if surface == null or surface.accessibility_display == null:
		return false
	surface.accessibility_display.cycle()
	return true


func action_focus_on(_params: Array, _events: Dictionary) -> bool:
	if engine.surface == null:
		return false
	engine.surface.set_focus_enabled(true)
	return true


func action_focus_off(_params: Array, _events: Dictionary) -> bool:
	if engine.surface == null:
		return false
	engine.surface.set_focus_enabled(false)
	return true


func action_focus_switch(_params: Array, _events: Dictionary) -> bool:
	if engine.surface == null:
		return false
	engine.surface.set_focus_enabled(not engine.surface.focus_mode_enabled)
	return true
