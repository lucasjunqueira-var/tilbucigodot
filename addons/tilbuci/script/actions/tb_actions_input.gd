# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciActionsInput
extends RefCounted
## Input actions (input.*), mirroring ScriptParser input.* and Player.hx.
##
## Dialog actions show native Godot controls on the TilBuciInputOverlay near
## the top of the movie and run the "ok"/"cancel" events. Inline actions place
## LineEdit/TextEdit/SpinBox/CheckButton widgets directly over the movie with
## the coordinates and names from the script. input.login stays unsupported
## because it requires the TilBuci server authentication flow.

var engine


func _init(engine_ref) -> void:
	engine = engine_ref


func register() -> void:
	var map := {
		"input.message": "action_message",
		"input.string": "action_string",
		"input.int": "action_int",
		"input.float": "action_float",
		"input.list": "action_list",
		"input.email": "action_email",
		"input.add": "action_add",
		"input.place": "action_place",
		"input.remove": "action_remove",
		"input.removeall": "action_remove_all",
		"input.settext": "action_set_text",
		"input.setpassword": "action_set_password",
		"input.addtarea": "action_add_tarea",
		"input.placetarea": "action_place_tarea",
		"input.removetarea": "action_remove_tarea",
		"input.removealltareas": "action_remove_all_tareas",
		"input.settextarea": "action_set_tarea_text",
		"input.addnumeric": "action_add_numeric",
		"input.placenumeric": "action_place_numeric",
		"input.removenumeric": "action_remove_numeric",
		"input.removeallnumerics": "action_remove_all_numerics",
		"input.setnumeric": "action_set_numeric",
		"input.setnumericbounds": "action_set_numeric_bounds",
		"input.addtoggle": "action_add_toggle",
		"input.placetoggle": "action_place_toggle",
		"input.removetoggle": "action_remove_toggle",
		"input.removealltoggles": "action_remove_all_toggles",
		"input.settoggle": "action_set_toggle",
		"input.inverttoggle": "action_invert_toggle",
	}
	for action_name in map:
		engine.handlers[action_name] = Callable(self, String(map[action_name]))


## --- modal dialog actions ---------------------------------------------------

func action_message(params: Array, events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	var title: String = engine.resolve_string(params[0])
	var message: String = engine.resolve_string(params[1])
	var allow_cancel: bool = events.has("cancel")
	overlay.ask_message(title, message, allow_cancel,
		func(_result): _run(events, "ok"),
		func(): _run(events, "cancel"))
	return true


func action_string(params: Array, events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	var var_name: String = engine.resolve_string(params[0])
	var title: String = engine.resolve_string(params[1])
	var initial: String = engine.vars.get_string(var_name)
	overlay.ask_text(title, initial,
		func(result): _set_string(var_name, result, events),
		func(): _run(events, "cancel"))
	return true


func action_int(params: Array, events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	var var_name: String = engine.resolve_string(params[0])
	var title: String = engine.resolve_string(params[1])
	var step: int = 1
	var minimum: int = 0
	var maximum: int = 100
	if params.size() > 2:
		step = engine.resolve_int(params[2])
	if params.size() > 3:
		minimum = engine.resolve_int(params[3])
	if params.size() > 4:
		maximum = engine.resolve_int(params[4])
	var initial: int = engine.vars.get_int(var_name)
	overlay.ask_int(title, initial, minimum, maximum, step,
		func(result): _set_int(var_name, result, events),
		func(): _run(events, "cancel"))
	return true


func action_float(params: Array, events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	var var_name: String = engine.resolve_string(params[0])
	var title: String = engine.resolve_string(params[1])
	var step: float = 1.0
	var minimum: float = 0.0
	var maximum: float = 100.0
	if params.size() > 2:
		step = engine.resolve_float(params[2])
	if params.size() > 3:
		minimum = engine.resolve_float(params[3])
	if params.size() > 4:
		maximum = engine.resolve_float(params[4])
	var initial: float = engine.vars.get_float(var_name)
	overlay.ask_float(title, initial, minimum, maximum, step,
		func(result): _set_float(var_name, result, events),
		func(): _run(events, "cancel"))
	return true


func action_list(params: Array, events: Dictionary) -> bool:
	if params.size() < 4:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	var var_name: String = engine.resolve_string(params[0])
	var title: String = engine.resolve_string(params[1])
	var options: Array = []
	for index in range(2, params.size()):
		options.append(engine.resolve_string(params[index]))
	overlay.ask_list(title, options,
		func(result): _set_string(var_name, result, events),
		func(): _run(events, "cancel"))
	return true


func action_email(params: Array, events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	var var_name: String = engine.resolve_string(params[0])
	var title: String = engine.resolve_string(params[1])
	var domains: Array = []
	for index in range(2, params.size()):
		domains.append(engine.resolve_string(params[index]))
	var initial: String = engine.vars.get_string(var_name)
	overlay.ask_email(title, initial, domains,
		func(result): _set_string(var_name, result, events),
		func(): _run(events, "cancel"))
	return true


## --- inline text inputs -----------------------------------------------------

func action_add(params: Array, _events: Dictionary) -> bool:
	if params.size() < 4:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	var input_name: String = engine.resolve_string(params[0])
	var px: int = engine.resolve_int(params[1])
	var py: int = engine.resolve_int(params[2])
	var width: int = engine.resolve_int(params[3])
	var placeholder: String = ""
	if params.size() > 4:
		placeholder = engine.resolve_string(params[4])
	return overlay.add_input(input_name, float(px), float(py), float(width),
		placeholder)


func action_place(params: Array, _events: Dictionary) -> bool:
	if params.size() < 4:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.place_input(engine.resolve_string(params[0]),
		float(engine.resolve_int(params[1])),
		float(engine.resolve_int(params[2])),
		float(engine.resolve_int(params[3])))
	return true


func action_remove(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.remove_input(engine.resolve_string(params[0]))
	return true


func action_remove_all(_params: Array, _events: Dictionary) -> bool:
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.remove_all_inputs()
	return true


func action_set_text(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.set_input_text(engine.resolve_string(params[0]),
		engine.resolve_string(params[1]))
	return true


func action_set_password(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.set_input_password(engine.resolve_string(params[0]),
		engine.resolve_bool(params[1]))
	return true


## --- inline text areas ------------------------------------------------------

func action_add_tarea(params: Array, _events: Dictionary) -> bool:
	if params.size() != 5:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	return overlay.add_tarea(engine.resolve_string(params[0]),
		float(engine.resolve_int(params[1])),
		float(engine.resolve_int(params[2])),
		float(engine.resolve_int(params[3])),
		float(engine.resolve_int(params[4])))


func action_place_tarea(params: Array, _events: Dictionary) -> bool:
	if params.size() < 5:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.place_tarea(engine.resolve_string(params[0]),
		float(engine.resolve_int(params[1])),
		float(engine.resolve_int(params[2])),
		float(engine.resolve_int(params[3])),
		float(engine.resolve_int(params[4])))
	return true


func action_remove_tarea(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.remove_tarea(engine.resolve_string(params[0]))
	return true


func action_remove_all_tareas(_params: Array, _events: Dictionary) -> bool:
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.remove_all_tareas()
	return true


func action_set_tarea_text(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.set_tarea_text(engine.resolve_string(params[0]),
		engine.resolve_string(params[1]))
	return true


## --- inline numeric steppers ------------------------------------------------

func action_add_numeric(params: Array, _events: Dictionary) -> bool:
	if params.size() < 5:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	return overlay.add_numeric(engine.resolve_string(params[0]),
		engine.resolve_int(params[1]),
		engine.resolve_int(params[2]),
		engine.resolve_int(params[3]),
		engine.resolve_int(params[4]))


func action_place_numeric(params: Array, _events: Dictionary) -> bool:
	if params.size() < 4:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.place_numeric(engine.resolve_string(params[0]),
		float(engine.resolve_int(params[1])),
		float(engine.resolve_int(params[2])),
		float(engine.resolve_int(params[3])))
	return true


func action_remove_numeric(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.remove_numeric(engine.resolve_string(params[0]))
	return true


func action_remove_all_numerics(_params: Array, _events: Dictionary) -> bool:
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.remove_all_numerics()
	return true


func action_set_numeric(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.set_numeric_value(engine.resolve_string(params[0]),
		engine.resolve_int(params[1]))
	return true


func action_set_numeric_bounds(params: Array, _events: Dictionary) -> bool:
	if params.size() < 4:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.set_numeric_bounds(engine.resolve_string(params[0]),
		engine.resolve_int(params[1]),
		engine.resolve_int(params[2]),
		engine.resolve_int(params[3]))
	return true


## --- inline toggles ---------------------------------------------------------

func action_add_toggle(params: Array, _events: Dictionary) -> bool:
	if params.size() < 4:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	return overlay.add_toggle(engine.resolve_string(params[0]),
		engine.resolve_bool(params[1]),
		float(engine.resolve_int(params[2])),
		float(engine.resolve_int(params[3])))


func action_place_toggle(params: Array, _events: Dictionary) -> bool:
	if params.size() < 3:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.place_toggle(engine.resolve_string(params[0]),
		float(engine.resolve_int(params[1])),
		float(engine.resolve_int(params[2])))
	return true


func action_remove_toggle(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.remove_toggle(engine.resolve_string(params[0]))
	return true


func action_remove_all_toggles(_params: Array, _events: Dictionary) -> bool:
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.remove_all_toggles()
	return true


func action_set_toggle(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.set_toggle_value(engine.resolve_string(params[0]),
		engine.resolve_bool(params[1]))
	return true


func action_invert_toggle(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var overlay = _overlay()
	if overlay == null:
		return false
	overlay.invert_toggle(engine.resolve_string(params[0]))
	return true


## --- helpers ----------------------------------------------------------------

func _overlay():
	var surface = engine.surface
	if surface == null:
		return null
	if surface.input_overlay == null:
		surface._ensure_initialized()
	return surface.input_overlay


func _run(events: Dictionary, key: String) -> void:
	engine.run_event(events, key)


func _set_string(var_name: String, value, events: Dictionary) -> void:
	engine.vars.set_string(var_name, String(value))
	engine.run_event(events, "ok")


func _set_int(var_name: String, value, events: Dictionary) -> void:
	engine.vars.set_int(var_name, int(value))
	engine.run_event(events, "ok")


func _set_float(var_name: String, value, events: Dictionary) -> void:
	engine.vars.set_float(var_name, float(value))
	engine.run_event(events, "ok")
