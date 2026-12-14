# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciActionsArray
extends RefCounted
## Array handling plus the string/array data file loaders.

var engine


func _init(engine_ref) -> void:
	engine = engine_ref


func register() -> void:
	var map := {
		"array.create": "action_create",
		"array.remove": "action_remove",
		"array.push": "action_push",
		"array.set": "action_set",
		"array.clear": "action_clear",
		"array.get": "action_get_string",
		"array.getint": "action_get_int",
		"array.getfloat": "action_get_float",
		"array.getbool": "action_get_bool",
		"array.current": "action_current_string",
		"array.currentint": "action_current_int",
		"array.currentfloat": "action_current_float",
		"array.currentbool": "action_current_bool",
		"array.next": "action_next_string",
		"array.nextint": "action_next_int",
		"array.nextfloat": "action_next_float",
		"array.nextbool": "action_next_bool",
		"array.previous": "action_previous_string",
		"array.previousint": "action_previous_int",
		"array.previousfloat": "action_previous_float",
		"array.previousbool": "action_previous_bool",
		"array.setindex": "action_set_index",
		"array.getindex": "action_get_index",
		"array.tostring": "action_to_string",
		"array.fromstring": "action_from_string",
		"array.loadfile": "action_load_file",
		"string.loadfile": "action_string_load_file",
		"string.setgroup": "action_string_set_group",
		"string.setglobal": "action_string_set_global",
		"string.clearglobal": "action_string_clear_global",
	}
	for action_name in map:
		engine.handlers[action_name] = Callable(self, String(map[action_name]))


## --- structural actions -----------------------------------------------------

func action_create(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var array_name: String = engine.resolve_string(params[0])
	# ScriptParser returns false when the array already exists.
	if engine.vars.has_array(array_name):
		return false
	return engine.vars.create_array(array_name)


func action_remove(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.vars.remove_array(engine.resolve_string(params[0]))


func action_push(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var array_name: String = engine.resolve_string(params[0])
	# ScriptParser stores Std.string(param[1]); "$name"/"#name" values are
	# resolved when the value is read back by the get/current/next actions.
	return engine.vars.array_push(array_name, _stored(params[1]))


func action_set(params: Array, _events: Dictionary) -> bool:
	if params.size() < 3:
		return false
	var array_name: String = engine.resolve_string(params[0])
	var position: int = engine.resolve_int(params[1])
	return engine.vars.array_set(array_name, position, _stored(params[2]))


func action_clear(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.vars.array_clear(engine.resolve_string(params[0]))


func action_set_index(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var array_name: String = engine.resolve_string(params[0])
	if not engine.vars.has_array(array_name):
		return false
	return engine.vars.array_set_index(array_name, engine.resolve_int(params[1]))


func action_get_index(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var array_name: String = engine.resolve_string(params[0])
	if not engine.vars.has_array(array_name):
		return false
	var target: String = engine.resolve_string(params[1])
	engine.vars.set_int(target, engine.vars.array_index(array_name))
	return true


func action_to_string(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var array_name: String = engine.resolve_string(params[0])
	if not engine.vars.has_array(array_name):
		return false
	var target: String = engine.resolve_string(params[1])
	engine.vars.set_string(target, engine.vars.array_to_string(array_name))
	return true


## ScriptParser reads the JSON text from the string variable named by param[1].
func action_from_string(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var array_name: String = engine.resolve_string(params[0])
	var variable_name: String = engine.resolve_string(params[1])
	return engine.vars.array_from_string(array_name,
			engine.vars.get_string(variable_name))


## --- value readers ----------------------------------------------------------

## The TBArray readers run the stored text through the parser (`#$?` prefixes
## and literals), so the typed getters behave like parseInt/parseFloat/
## parseBool and string reads resolve "$name" and replacements.
func _stored(value) -> String:
	return TilBuciUtil.to_string_safe(value, "")


func _assign(kind: String, target: String, value: String) -> void:
	match kind:
		"int":
			engine.vars.set_int(target, engine.resolve_int(value))
		"float":
			engine.vars.set_float(target, engine.resolve_float(value))
		"bool":
			engine.vars.set_bool(target, engine.resolve_bool(value))
		_:
			engine.vars.set_string(target, engine.parse_text(value))


func _read(params: Array, kind: String, mode: String) -> bool:
	if params.size() < 2:
		return false
	var array_name: String = engine.resolve_string(params[0])
	var target: String = ""
	var value := ""
	if mode == "position":
		if params.size() < 3:
			return false
		var position: int = engine.resolve_int(params[1])
		target = engine.resolve_string(params[2])
		value = engine.vars.array_get(array_name, position)
	elif mode == "current":
		target = engine.resolve_string(params[1])
		value = engine.vars.array_current(array_name)
	else:
		target = engine.resolve_string(params[1])
		value = engine.vars.array_move(array_name, 1 if mode == "next" else -1)
	_assign(kind, target, value)
	return true


func action_get_string(params: Array, _events: Dictionary) -> bool:
	return _read(params, "string", "position")


func action_get_int(params: Array, _events: Dictionary) -> bool:
	return _read(params, "int", "position")


func action_get_float(params: Array, _events: Dictionary) -> bool:
	return _read(params, "float", "position")


func action_get_bool(params: Array, _events: Dictionary) -> bool:
	return _read(params, "bool", "position")


func action_current_string(params: Array, _events: Dictionary) -> bool:
	return _read(params, "string", "current")


func action_current_int(params: Array, _events: Dictionary) -> bool:
	return _read(params, "int", "current")


func action_current_float(params: Array, _events: Dictionary) -> bool:
	return _read(params, "float", "current")


func action_current_bool(params: Array, _events: Dictionary) -> bool:
	return _read(params, "bool", "current")


func action_next_string(params: Array, _events: Dictionary) -> bool:
	return _read(params, "string", "next")


func action_next_int(params: Array, _events: Dictionary) -> bool:
	return _read(params, "int", "next")


func action_next_float(params: Array, _events: Dictionary) -> bool:
	return _read(params, "float", "next")


func action_next_bool(params: Array, _events: Dictionary) -> bool:
	return _read(params, "bool", "next")


func action_previous_string(params: Array, _events: Dictionary) -> bool:
	return _read(params, "string", "previous")


func action_previous_int(params: Array, _events: Dictionary) -> bool:
	return _read(params, "int", "previous")


func action_previous_float(params: Array, _events: Dictionary) -> bool:
	return _read(params, "float", "previous")


func action_previous_bool(params: Array, _events: Dictionary) -> bool:
	return _read(params, "bool", "previous")


## --- data files -------------------------------------------------------------

func action_load_file(params: Array, events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var file_name: String = engine.resolve_string(params[0])
	var ok: bool = engine.load_array_file(file_name)
	engine.run_event(events, "success" if ok else "error")
	return ok


func action_string_load_file(params: Array, events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var file_name: String = engine.resolve_string(params[0])
	var ok: bool = engine.load_string_file(file_name)
	engine.run_event(events, "success" if ok else "error")
	return ok


func action_string_set_group(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	engine.string_group = engine.resolve_string(params[0])
	return true


func action_string_set_global(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var global_name: String = engine.resolve_string(params[0])
	engine.text_globals[global_name] = engine.resolve_string(params[1])
	return true


func action_string_clear_global(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	engine.text_globals.erase(engine.resolve_string(params[0]))
	return true
