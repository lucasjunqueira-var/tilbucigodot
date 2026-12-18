# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciActionsReplace
extends RefCounted
## Automatic replacements (replace.*) applied to strings and media paths.

const ORIGINS := [
	"center", "alpha", "top", "topkeep", "bottom", "bottomkeep",
	"left", "leftkeep", "right", "rightkeep", "none",
]

var engine


func _init(engine_ref) -> void:
	engine = engine_ref


func register() -> void:
	var map := {
		"replace.setstring": "action_set_string",
		"replace.clearstring": "action_clear_string",
		"replace.clearallstrings": "action_clear_all_strings",
		"replace.setfile": "action_set_file",
		"replace.clearfile": "action_clear_file",
		"replace.clearallfiles": "action_clear_all_files",
		"if.replacestringset": "action_if_string_set",
		"if.replacefileset": "action_if_file_set",
		"replace.origin": "action_origin",
	}
	for action_name in map:
		engine.handlers[action_name] = Callable(self, String(map[action_name]))


func action_set_string(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var needle: String = engine.resolve_plain_string(params[0])
	engine.replace_strings[needle] = engine.resolve_string(params[1])
	return true


func action_clear_string(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var key := _lookup_key(engine.replace_strings, params[0])
	engine.replace_strings.erase(key)
	return true


func action_clear_all_strings(_params: Array, _events: Dictionary) -> bool:
	engine.replace_strings.clear()
	return true


func action_set_file(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var original: String = engine.resolve_plain_string(params[0])
	var replacement: String = engine.resolve_string(params[1])
	engine.replace_files[original] = replacement
	return true


func action_clear_file(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var key := _lookup_key(engine.replace_files, params[0])
	engine.replace_files.erase(key)
	return true


func action_clear_all_files(_params: Array, _events: Dictionary) -> bool:
	engine.replace_files.clear()
	return true


func action_if_string_set(params: Array, events: Dictionary) -> bool:
	if params.is_empty():
		return false
	if engine.replace_strings.has(_lookup_key(engine.replace_strings, params[0])):
		return engine.run_event(events, "then")
	return engine.run_event(events, "else")


func action_if_file_set(params: Array, events: Dictionary) -> bool:
	if params.is_empty():
		return false
	if engine.replace_files.has(_lookup_key(engine.replace_files, params[0])):
		return engine.run_event(events, "then")
	return engine.run_event(events, "else")


## Resolves a replacement key for lookup/clear. The parsed string (Haxe
## parseString) is tried first to keep compatibility; when it replaces the key
## itself (for example "[NAME]" becomes its value), the plain string resolved
## without substitutions is used so the original entry can still be found.
func _lookup_key(values: Dictionary, value) -> String:
	var parsed: String = engine.resolve_string(value)
	if values.has(parsed):
		return parsed
	var plain: String = engine.resolve_plain_string(value)
	if values.has(plain):
		return plain
	return parsed


## replace.origin: accepted names come from ScriptParser; any other value
## falls back to "alpha" and still returns true, like the Haxe default case.
func action_origin(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var origin: String = engine.resolve_string(params[0])
	if not (origin in ORIGINS):
		TilBuciLog.warning("script", "Invalid origin; using alpha",
				{"origin": origin})
		origin = "alpha"
	if engine.surface != null and engine.surface.movie != null:
		engine.surface.movie.origin = origin
	return true
