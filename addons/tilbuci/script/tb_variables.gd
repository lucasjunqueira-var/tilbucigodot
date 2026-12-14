# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciVariables
extends RefCounted
## Four value types used by TilBuci actions: bool, int, float and string.

var _bools: Dictionary = {}
var _ints: Dictionary = {}
var _floats: Dictionary = {}
var _strings: Dictionary = {}
## name -> {"values": Array[String], "index": int}
var _arrays: Dictionary = {}


func set_bool(variable_name: String, value: bool) -> bool:
	_bools[variable_name] = value
	return true


func get_bool(variable_name: String, fallback: bool = false) -> bool:
	return bool(_bools.get(variable_name, fallback))


func has_bool(variable_name: String) -> bool:
	return _bools.has(variable_name)


func clear_bool(variable_name: String) -> bool:
	_bools.erase(variable_name)
	return true


func clear_all_bools() -> bool:
	_bools.clear()
	return true


func set_int(variable_name: String, value: int) -> bool:
	_ints[variable_name] = value
	return true


func get_int(variable_name: String, fallback: int = 0) -> int:
	return int(_ints.get(variable_name, fallback))


func has_int(variable_name: String) -> bool:
	return _ints.has(variable_name)


func clear_int(variable_name: String) -> bool:
	_ints.erase(variable_name)
	return true


func clear_all_ints() -> bool:
	_ints.clear()
	return true


func set_float(variable_name: String, value: float) -> bool:
	_floats[variable_name] = value
	return true


func get_float(variable_name: String, fallback: float = 0.0) -> float:
	if _floats.has(variable_name):
		return float(_floats[variable_name])
	return fallback


func has_float(variable_name: String) -> bool:
	return _floats.has(variable_name)


func clear_float(variable_name: String) -> bool:
	_floats.erase(variable_name)
	return true


func clear_all_floats() -> bool:
	_floats.clear()
	return true


func set_string(variable_name: String, value: String) -> bool:
	_strings[variable_name] = value
	return true


func get_string(variable_name: String, fallback: String = "") -> String:
	if _strings.has(variable_name):
		return String(_strings[variable_name])
	return fallback


func has_string(variable_name: String) -> bool:
	return _strings.has(variable_name)


func clear_string(variable_name: String) -> bool:
	_strings.erase(variable_name)
	return true


func clear_all_strings() -> bool:
	_strings.clear()
	return true


## Resolves a "#name" value preferring floats over ints, as the player does.
func number_of(variable_name: String) -> Variant:
	if _floats.has(variable_name):
		return float(_floats[variable_name])
	if _ints.has(variable_name):
		return int(_ints[variable_name])
	return null


## --- arrays -----------------------------------------------------------------

func has_array(array_name: String) -> bool:
	return _arrays.has(array_name)


## Mirrors TBArray: a fresh array starts with the cursor at -1; current() and
## next()/previous() normalise it when the array is not empty.
func create_array(array_name: String) -> bool:
	if _arrays.has(array_name):
		return true
	_arrays[array_name] = {"values": [] as Array, "index": -1}
	return true


func remove_array(array_name: String) -> bool:
	if not _arrays.has(array_name):
		return false
	_arrays.erase(array_name)
	return true


func set_array_values(array_name: String, values: Array) -> bool:
	var clean: Array = []
	for value in values:
		clean.append(str(value))
	_arrays[array_name] = {"values": clean, "index": 0 if not clean.is_empty() else -1}
	return true


func array_values(array_name: String) -> Array:
	if not _arrays.has(array_name):
		return []
	var slot: Dictionary = _arrays[array_name]
	return slot.get("values", [])


func array_size(array_name: String) -> int:
	return array_values(array_name).size()


func array_push(array_name: String, value: String) -> bool:
	create_array(array_name)
	var slot: Dictionary = _arrays[array_name]
	var values: Array = slot.get("values", [])
	values.append(value)
	slot["values"] = values
	_arrays[array_name] = slot
	return true


func array_set(array_name: String, position: int, value: String) -> bool:
	# TBArray.set ignores negative positions instead of indexing from the end.
	if position < 0:
		return true
	create_array(array_name)
	var slot: Dictionary = _arrays[array_name]
	var values: Array = slot.get("values", [])
	while values.size() <= position:
		values.append("")
	values[position] = value
	slot["values"] = values
	_arrays[array_name] = slot
	return true


func array_get(array_name: String, position: int) -> String:
	var values := array_values(array_name)
	if position < 0 or position >= values.size():
		return ""
	return String(values[position])


func array_clear(array_name: String) -> bool:
	if not _arrays.has(array_name):
		return false
	var slot: Dictionary = _arrays[array_name]
	slot["values"] = [] as Array
	slot["index"] = -1
	_arrays[array_name] = slot
	return true


func array_index(array_name: String) -> int:
	if not _arrays.has(array_name):
		return -1
	var slot: Dictionary = _arrays[array_name]
	return int(slot.get("index", -1))


func array_set_index(array_name: String, position: int) -> bool:
	create_array(array_name)
	var slot: Dictionary = _arrays[array_name]
	var values: Array = slot.get("values", [])
	if values.is_empty():
		slot["index"] = -1
	else:
		slot["index"] = clampi(position, 0, values.size() - 1)
	_arrays[array_name] = slot
	return true


## TBArray.current(): a -1 cursor becomes 0 when the array has values.
func array_current(array_name: String) -> String:
	if not _arrays.has(array_name):
		return ""
	var slot: Dictionary = _arrays[array_name]
	var values: Array = slot.get("values", [])
	var index := int(slot.get("index", -1))
	if index < 0 and not values.is_empty():
		index = 0
		slot["index"] = 0
		_arrays[array_name] = slot
	if index < 0 or index >= values.size():
		return ""
	return String(values[index])


## Moves the cursor by one position with the TBArray wrap rules: the first next
## after creation goes from -1 to 0, next past the end goes to 0 and previous
## before the start goes to the last value.
func array_move(array_name: String, delta: int) -> String:
	var values := array_values(array_name)
	if values.is_empty():
		return ""
	var index := array_index(array_name) + delta
	if index >= values.size():
		index = 0
	elif index < 0:
		index = values.size() - 1
	var slot: Dictionary = _arrays[array_name]
	slot["index"] = index
	_arrays[array_name] = slot
	return array_get(array_name, index)


func array_to_string(array_name: String) -> String:
	return JSON.stringify(array_values(array_name))


func array_from_string(array_name: String, text: String) -> bool:
	var parsed = JSON.parse_string(text)
	if not (parsed is Array):
		TilBuciLog.warning("script", "String does not contain a JSON array", {"array": array_name})
		set_array_values(array_name, [])
		return false
	set_array_values(array_name, parsed)
	return not parsed.is_empty()


func clear_all_arrays() -> bool:
	_arrays.clear()
	return true


func dump() -> Dictionary:
	return {
		"bools": _bools.duplicate(),
		"ints": _ints.duplicate(),
		"floats": _floats.duplicate(),
		"strings": _strings.duplicate(),
		"arrays": _arrays.keys(),
	}


## Player-compatible list used by data.save*/state actions.
func snapshot_values() -> Array:
	var values: Array = []
	for key in _strings.keys():
		values.append({"n": String(key), "t": "S", "v": String(_strings[key])})
	for key in _floats.keys():
		values.append({"n": String(key), "t": "F", "v": float(_floats[key])})
	for key in _ints.keys():
		values.append({"n": String(key), "t": "I", "v": int(_ints[key])})
	for key in _bools.keys():
		values.append({"n": String(key), "t": "B", "v": bool(_bools[key])})
	return values


## Restores values saved by snapshot_values(); returns how many were applied.
func apply_values(values) -> int:
	if not (values is Array):
		return 0
	var applied := 0
	for entry in values:
		if not (entry is Dictionary):
			continue
		var variable_name := TilBuciUtil.to_string_safe(entry.get("n", ""), "")
		if variable_name.is_empty():
			continue
		match TilBuciUtil.to_string_safe(entry.get("t", ""), ""):
			"S":
				_strings[variable_name] = TilBuciUtil.to_string_safe(entry.get("v", ""), "")
			"F":
				_floats[variable_name] = TilBuciUtil.to_float(entry.get("v", 0.0), 0.0)
			"I":
				_ints[variable_name] = TilBuciUtil.to_int(entry.get("v", 0), 0)
			"B":
				_bools[variable_name] = TilBuciUtil.to_bool(entry.get("v", false), false)
			_:
				continue
		applied += 1
	return applied


func clear_all() -> void:
	_bools.clear()
	_ints.clear()
	_floats.clear()
	_strings.clear()
	_arrays.clear()
