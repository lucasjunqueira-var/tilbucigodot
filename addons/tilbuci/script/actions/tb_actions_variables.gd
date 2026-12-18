# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciActionsVariables
extends RefCounted
## Bool, int, float, string and their conditional actions.
##
## The engine is intentionally untyped, so every value coming from it is
## annotated explicitly (GDScript cannot infer types across untyped calls).

static var _email_regex: RegEx

var engine


func _init(engine_ref) -> void:
	engine = engine_ref


func register() -> void:
	var map := {
		"bool.set": "action_bool_set",
		"bool.setinverse": "action_bool_set_inverse",
		"bool.clear": "action_bool_clear",
		"bool.clearall": "action_bool_clear_all",
		"if.bool": "action_if_bool",
		"if.boolequal": "action_if_bool_equal",
		"if.boolset": "action_if_bool_set",
		"int.set": "action_int_set",
		"int.clear": "action_int_clear",
		"int.clearall": "action_int_clear_all",
		"int.sum": "action_int_sum",
		"int.subtract": "action_int_subtract",
		"int.multiply": "action_int_multiply",
		"int.divide": "action_int_divide",
		"int.random": "action_int_random",
		"int.min": "action_int_min",
		"int.max": "action_int_max",
		"int.abs": "action_int_abs",
		"int.tofloat": "action_int_to_float",
		"int.tostring": "action_int_to_string",
		"if.intsequal": "action_if_int_equal",
		"if.intsdifferent": "action_if_int_different",
		"if.intgreater": "action_if_int_greater",
		"if.intlower": "action_if_int_lower",
		"if.intgreaterequal": "action_if_int_greater_equal",
		"if.intlowerequal": "action_if_int_lower_equal",
		"if.intset": "action_if_int_set",
		"float.set": "action_float_set",
		"float.clear": "action_float_clear",
		"float.clearall": "action_float_clear_all",
		"float.sum": "action_float_sum",
		"float.subtract": "action_float_subtract",
		"float.multiply": "action_float_multiply",
		"float.divide": "action_float_divide",
		"float.random": "action_float_random",
		"float.min": "action_float_min",
		"float.max": "action_float_max",
		"float.abs": "action_float_abs",
		"float.toint": "action_float_to_int",
		"float.tostring": "action_float_to_string",
		"if.floatsequal": "action_if_float_equal",
		"if.floatsdifferent": "action_if_float_different",
		"if.floatgreater": "action_if_float_greater",
		"if.floatlower": "action_if_float_lower",
		"if.floatgreaterequal": "action_if_float_greater_equal",
		"if.floatlowerequal": "action_if_float_lower_equal",
		"if.floatset": "action_if_float_set",
		"string.set": "action_string_set",
		"string.clear": "action_string_clear",
		"string.clearall": "action_string_clear_all",
		"string.concat": "action_string_concat",
		"string.replace": "action_string_replace",
		"string.toint": "action_string_to_int",
		"string.tofloat": "action_string_to_float",
		"if.stringsequal": "action_if_string_equal",
		"if.stringsdifferent": "action_if_string_different",
		"if.stringset": "action_if_string_set",
		"if.stringcontains": "action_if_string_contains",
		"if.stringstartswith": "action_if_string_starts_with",
		"if.stringemail": "action_if_string_email",
		"if.stringendswith": "action_if_string_ends_with",
		"string.switch": "action_string_switch",
		"string.switchcase": "action_string_switch_case",
		"string.switchdefault": "action_string_switch_default",
		"int.switch": "action_int_switch",
		"int.switchcase": "action_int_switch_case",
		"int.switchdefault": "action_int_switch_default",
	}
	for action_name in map:
		engine.handlers[action_name] = Callable(self, String(map[action_name]))


## --- bool -------------------------------------------------------------------

func action_bool_set(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	return engine.vars.set_bool(engine.resolve_string(params[0]), engine.resolve_bool(params[1]))


func action_bool_set_inverse(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var variable_name: String = engine.resolve_string(params[0])
	return engine.vars.set_bool(variable_name, not engine.vars.get_bool(variable_name))


func action_bool_clear(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.vars.clear_bool(engine.resolve_string(params[0]))


func action_bool_clear_all(_params: Array, _events: Dictionary) -> bool:
	return engine.vars.clear_all_bools()


func action_if_bool(params: Array, events: Dictionary) -> bool:
	if params.is_empty() or not events.has("then"):
		return false
	if engine.resolve_bool(params[0]):
		return engine.run_event(events, "then")
	return engine.run_event(events, "else")


func action_if_bool_equal(params: Array, events: Dictionary) -> bool:
	if params.size() < 2 or not events.has("then"):
		return false
	if engine.resolve_bool(params[0]) == engine.resolve_bool(params[1]):
		return engine.run_event(events, "then")
	return engine.run_event(events, "else")


func action_if_bool_set(params: Array, events: Dictionary) -> bool:
	if params.is_empty() or not events.has("then"):
		return false
	if engine.vars.has_bool(engine.resolve_string(params[0])):
		return engine.run_event(events, "then")
	return engine.run_event(events, "else")


## --- int --------------------------------------------------------------------

func action_int_set(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	return engine.vars.set_int(engine.resolve_string(params[0]), engine.resolve_int(params[1]))


func action_int_clear(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.vars.clear_int(engine.resolve_string(params[0]))


func action_int_clear_all(_params: Array, _events: Dictionary) -> bool:
	return engine.vars.clear_all_ints()


## The Haxe int.sum/subtract/multiply/divide accept more than three parameters
## and accumulate left to right (ScriptParser: param[1] op param[2], then every
## remaining parameter). divide also rounds each step with Math.round.
func _int_accumulate(params: Array, operation: Callable) -> bool:
	if params.size() < 3:
		return false
	var target: String = engine.resolve_string(params[0])
	var value: int = engine.resolve_int(params[1])
	for index in range(2, params.size()):
		value = int(operation.call(value, engine.resolve_int(params[index])))
	engine.vars.set_int(target, value)
	return true


func action_int_sum(params: Array, _events: Dictionary) -> bool:
	return _int_accumulate(params, func(a, b): return a + b)


func action_int_subtract(params: Array, _events: Dictionary) -> bool:
	return _int_accumulate(params, func(a, b): return a - b)


func action_int_multiply(params: Array, _events: Dictionary) -> bool:
	return _int_accumulate(params, func(a, b): return a * b)


func action_int_divide(params: Array, _events: Dictionary) -> bool:
	if params.size() < 3:
		return false
	for index in range(2, params.size()):
		if engine.resolve_int(params[index]) == 0:
			TilBuciLog.warning("script", "Integer division by zero", {"action": "int.divide"})
			return false
	return _int_accumulate(params, func(a, b): return roundi(float(a) / float(b)))


func action_int_random(params: Array, _events: Dictionary) -> bool:
	if params.size() < 3:
		return false
	var target: String = engine.resolve_string(params[0])
	var minimum: int = engine.resolve_int(params[1])
	var maximum: int = engine.resolve_int(params[2])
	engine.vars.set_int(target, randi_range(minimum, maximum))
	return true


func action_int_min(params: Array, _events: Dictionary) -> bool:
	return _int_accumulate(params, func(a, b): return mini(a, b))


func action_int_max(params: Array, _events: Dictionary) -> bool:
	return _int_accumulate(params, func(a, b): return maxi(a, b))


func action_int_abs(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	engine.vars.set_int(engine.resolve_string(params[0]), absi(engine.resolve_int(params[1])))
	return true


func action_int_to_float(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	engine.vars.set_float(engine.resolve_string(params[0]), float(engine.resolve_int(params[1])))
	return true


func action_int_to_string(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	engine.vars.set_string(engine.resolve_string(params[0]), str(engine.resolve_int(params[1])))
	return true


func _if_int(params: Array, events: Dictionary, comparison: Callable) -> bool:
	if params.size() < 2 or not events.has("then"):
		return false
	if bool(comparison.call(engine.resolve_int(params[0]), engine.resolve_int(params[1]))):
		return engine.run_event(events, "then")
	return engine.run_event(events, "else")


func action_if_int_equal(params: Array, events: Dictionary) -> bool:
	return _if_int(params, events, func(a, b): return a == b)


func action_if_int_different(params: Array, events: Dictionary) -> bool:
	return _if_int(params, events, func(a, b): return a != b)


func action_if_int_greater(params: Array, events: Dictionary) -> bool:
	return _if_int(params, events, func(a, b): return a > b)


func action_if_int_lower(params: Array, events: Dictionary) -> bool:
	return _if_int(params, events, func(a, b): return a < b)


func action_if_int_greater_equal(params: Array, events: Dictionary) -> bool:
	return _if_int(params, events, func(a, b): return a >= b)


func action_if_int_lower_equal(params: Array, events: Dictionary) -> bool:
	return _if_int(params, events, func(a, b): return a <= b)


func action_if_int_set(params: Array, events: Dictionary) -> bool:
	if params.is_empty() or not events.has("then"):
		return false
	var variable_name: String = engine.resolve_string(params[0])
	if engine.vars.has_int(variable_name) or engine.vars.has_float(variable_name):
		return engine.run_event(events, "then")
	return engine.run_event(events, "else")


## --- float ------------------------------------------------------------------

func action_float_set(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	return engine.vars.set_float(engine.resolve_string(params[0]), engine.resolve_float(params[1]))


func action_float_clear(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.vars.clear_float(engine.resolve_string(params[0]))


func action_float_clear_all(_params: Array, _events: Dictionary) -> bool:
	return engine.vars.clear_all_floats()


## Same variadic accumulation as the int operations (Haxe float.sum and
## friends also loop over every parameter after the first two).
func _float_accumulate(params: Array, operation: Callable) -> bool:
	if params.size() < 3:
		return false
	var target: String = engine.resolve_string(params[0])
	var value: float = engine.resolve_float(params[1])
	for index in range(2, params.size()):
		value = float(operation.call(value, engine.resolve_float(params[index])))
	engine.vars.set_float(target, value)
	return true


func action_float_sum(params: Array, _events: Dictionary) -> bool:
	return _float_accumulate(params, func(a, b): return a + b)


func action_float_subtract(params: Array, _events: Dictionary) -> bool:
	return _float_accumulate(params, func(a, b): return a - b)


func action_float_multiply(params: Array, _events: Dictionary) -> bool:
	return _float_accumulate(params, func(a, b): return a * b)


func action_float_divide(params: Array, _events: Dictionary) -> bool:
	if params.size() < 3:
		return false
	for index in range(2, params.size()):
		if is_zero_approx(engine.resolve_float(params[index])):
			TilBuciLog.warning("script", "Division by zero", {"action": "float.divide"})
			return false
	return _float_accumulate(params, func(a, b): return a / b)


func action_float_random(params: Array, _events: Dictionary) -> bool:
	if params.size() < 3:
		return false
	var target: String = engine.resolve_string(params[0])
	var minimum: float = engine.resolve_float(params[1])
	var maximum: float = engine.resolve_float(params[2])
	engine.vars.set_float(target, randf_range(minimum, maximum))
	return true


func action_float_min(params: Array, _events: Dictionary) -> bool:
	return _float_accumulate(params, func(a, b): return minf(a, b))


func action_float_max(params: Array, _events: Dictionary) -> bool:
	return _float_accumulate(params, func(a, b): return maxf(a, b))


func action_float_abs(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	engine.vars.set_float(engine.resolve_string(params[0]), absf(engine.resolve_float(params[1])))
	return true


func action_float_to_int(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	engine.vars.set_int(engine.resolve_string(params[0]), int(round(engine.resolve_float(params[1]))))
	return true


func action_float_to_string(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	engine.vars.set_string(engine.resolve_string(params[0]), str(engine.resolve_float(params[1])))
	return true


func _if_float(params: Array, events: Dictionary, comparison: Callable) -> bool:
	if params.size() < 2 or not events.has("then"):
		return false
	if bool(comparison.call(engine.resolve_float(params[0]), engine.resolve_float(params[1]))):
		return engine.run_event(events, "then")
	return engine.run_event(events, "else")


func action_if_float_equal(params: Array, events: Dictionary) -> bool:
	return _if_float(params, events, func(a, b): return is_equal_approx(a, b))


func action_if_float_different(params: Array, events: Dictionary) -> bool:
	return _if_float(params, events, func(a, b): return not is_equal_approx(a, b))


func action_if_float_greater(params: Array, events: Dictionary) -> bool:
	return _if_float(params, events, func(a, b): return a > b)


func action_if_float_lower(params: Array, events: Dictionary) -> bool:
	return _if_float(params, events, func(a, b): return a < b)


func action_if_float_greater_equal(params: Array, events: Dictionary) -> bool:
	return _if_float(params, events, func(a, b): return a >= b)


func action_if_float_lower_equal(params: Array, events: Dictionary) -> bool:
	return _if_float(params, events, func(a, b): return a <= b)


func action_if_float_set(params: Array, events: Dictionary) -> bool:
	if params.is_empty() or not events.has("then"):
		return false
	var variable_name: String = engine.resolve_string(params[0])
	if engine.vars.has_float(variable_name) or engine.vars.has_int(variable_name):
		return engine.run_event(events, "then")
	return engine.run_event(events, "else")


## --- string -----------------------------------------------------------------

func action_string_set(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	return engine.vars.set_string(engine.resolve_string(params[0]), engine.resolve_string(params[1]))


func action_string_clear(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.vars.clear_string(engine.resolve_string(params[0]))


func action_string_clear_all(_params: Array, _events: Dictionary) -> bool:
	return engine.vars.clear_all_strings()


## Mirrors ScriptParser.concatString(): "#name" resolves an int and then a
## float, "?name" resolves a boolean, "$name" resolves a string and any other
## text is kept after the replace.setstring substitutions.
func _concat_value(value) -> String:
	var text := TilBuciUtil.to_string_safe(value, "")
	if text.begins_with("#") and text.length() > 1:
		var key := text.substr(1)
		if engine.vars.has_int(key):
			return str(engine.vars.get_int(key))
		if engine.vars.has_float(key):
			return str(engine.vars.get_float(key))
		return engine.resolve_string(text)
	if text.begins_with("?") and text.length() > 1:
		var key := text.substr(1)
		if engine.vars.has_bool(key):
			return "true" if engine.vars.get_bool(key) else "false"
		return engine.resolve_string(text)
	return engine.resolve_string(text)


func action_string_concat(params: Array, _events: Dictionary) -> bool:
	if params.size() < 3:
		return false
	var target: String = engine.resolve_string(params[0])
	var parts := PackedStringArray()
	for index in range(1, params.size()):
		parts.append(_concat_value(params[index]))
	engine.vars.set_string(target, "".join(parts))
	return true


func action_string_replace(params: Array, _events: Dictionary) -> bool:
	if params.size() < 4:
		return false
	var target: String = engine.resolve_string(params[0])
	var source: String = engine.resolve_string(params[1])
	var search: String = engine.resolve_string(params[2])
	var replacement: String = engine.resolve_string(params[3])
	engine.vars.set_string(target, source.replace(search, replacement))
	return true


func action_string_to_int(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var text: String = engine.resolve_string(params[1])
	engine.vars.set_int(engine.resolve_string(params[0]), text.to_int() if text.is_valid_int() else 0)
	return true


func action_string_to_float(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var text: String = engine.resolve_string(params[1])
	engine.vars.set_float(engine.resolve_string(params[0]),
			text.to_float() if text.is_valid_float() else 0.0)
	return true


func _if_string(params: Array, events: Dictionary, comparison: Callable) -> bool:
	if params.size() < 2 or not events.has("then"):
		return false
	if bool(comparison.call(engine.resolve_string(params[0]), engine.resolve_string(params[1]))):
		return engine.run_event(events, "then")
	return engine.run_event(events, "else")


func action_if_string_equal(params: Array, events: Dictionary) -> bool:
	return _if_string(params, events, func(a, b): return a == b)


func action_if_string_different(params: Array, events: Dictionary) -> bool:
	return _if_string(params, events, func(a, b): return a != b)


func action_if_string_contains(params: Array, events: Dictionary) -> bool:
	return _if_string(params, events, func(a, b): return a.contains(b))


func action_if_string_starts_with(params: Array, events: Dictionary) -> bool:
	return _if_string(params, events, func(a, b): return a.begins_with(b))


func action_if_string_ends_with(params: Array, events: Dictionary) -> bool:
	return _if_string(params, events, func(a, b): return a.ends_with(b))


## Mirrors StringStatic.validateEmail in the Haxe player: a loose check that
## only requires at least one non-newline character before and after "@"
## (.+@.+). It is not a full e-mail address validation.
func action_if_string_email(params: Array, events: Dictionary) -> bool:
	if params.is_empty() or not events.has("then"):
		return false
	if _is_email_like(engine.resolve_string(params[0])):
		return engine.run_event(events, "then")
	return engine.run_event(events, "else")


func _is_email_like(value: String) -> bool:
	if _email_regex == null:
		_email_regex = RegEx.new()
		if _email_regex.compile(".+@.+") != OK:
			return false
	return _email_regex.search(value) != null


func action_if_string_set(params: Array, events: Dictionary) -> bool:
	if params.is_empty() or not events.has("then"):
		return false
	if engine.vars.has_string(engine.resolve_string(params[0])):
		return engine.run_event(events, "then")
	return engine.run_event(events, "else")


## --- switch ------------------------------------------------------------------

## Godot "match"-style switch: runs the "then" of the first switchcase whose
## value matches param[0] and, when no case matches, the "then" of the
## switchdefault entry. Only the switchcase/switchdefault pair of the same type
## is accepted inside "case"; unknown entries are ignored, like in ScriptParser.
func action_string_switch(params: Array, events: Dictionary) -> bool:
	if params.is_empty() or not events.has("case"):
		return false
	var value: String = engine.resolve_string(params[0])
	return _run_switch(events.get("case", []), "string", func(case_value) -> bool:
		return value == engine.resolve_string(case_value))


func action_int_switch(params: Array, events: Dictionary) -> bool:
	if params.is_empty() or not events.has("case"):
		return false
	var value: int = engine.resolve_int(params[0])
	return _run_switch(events.get("case", []), "int", func(case_value) -> bool:
		return value == engine.resolve_int(case_value))


## Standalone switchcase/switchdefault are only valid inside a switch "case"
## list, exactly like ScriptParser, and return false elsewhere.
func action_string_switch_case(_params: Array, _events: Dictionary) -> bool:
	return false


func action_string_switch_default(_params: Array, _events: Dictionary) -> bool:
	return false


func action_int_switch_case(_params: Array, _events: Dictionary) -> bool:
	return false


func action_int_switch_default(_params: Array, _events: Dictionary) -> bool:
	return false


func _run_switch(cases, kind: String, compare: Callable) -> bool:
	if not (cases is Array):
		return false
	var default_actions = null
	var default_found := false
	var matched := false
	for entry in cases:
		if not (entry is Dictionary):
			continue
		var case_action: Dictionary = entry
		if not case_action.has("then"):
			continue
		var action_name := TilBuciUtil.to_string_safe(case_action.get("ac", ""), "")
		var case_params: Array = TilBuciUtil.to_array(case_action.get("param", []))
		match action_name:
			"string.switchcase", "int.switchcase":
				if not action_name.begins_with(kind + "."):
					continue
				if matched or case_params.is_empty():
					continue
				if bool(compare.call(case_params[0])):
					matched = true
					engine.run(case_action["then"], true)
			"string.switchdefault", "int.switchdefault":
				if not action_name.begins_with(kind + "."):
					continue
				default_actions = case_action["then"]
				default_found = true
			_:
				continue
	if not matched and default_found:
		engine.run(default_actions, true)
	return true
