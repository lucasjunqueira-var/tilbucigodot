# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciScriptEngine
extends RefCounted
## Executes TilBuci action lists inside a TilBuciSurface.
##
## Group handlers are registered from addons/tilbuci/script/actions/*.gd, one
## class per TilBuci action group. Actions outside the Godot profile are logged
## and reported through action_failed instead of failing silently.

signal action_failed(action_name: String, reason: String)
## Emitted for every system.calljs, even when no callback is registered.
signal external_called(callback_name: String, args: Array)

const GROUP_PATHS := [
	"res://addons/tilbuci/script/actions/tb_actions_variables.gd",
	"res://addons/tilbuci/script/actions/tb_actions_scene.gd",
	"res://addons/tilbuci/script/actions/tb_actions_instance.gd",
	"res://addons/tilbuci/script/actions/tb_actions_array.gd",
	"res://addons/tilbuci/script/actions/tb_actions_input.gd",
	"res://addons/tilbuci/script/actions/tb_actions_replace.gd",
	"res://addons/tilbuci/script/actions/tb_actions_accessibility.gd",
	"res://addons/tilbuci/script/actions/tb_actions_contraptions.gd",
	"res://addons/tilbuci/script/actions/tb_actions_narrative.gd",
	"res://addons/tilbuci/script/actions/tb_actions_data.gd",
	"res://addons/tilbuci/script/actions/tb_actions_target.gd",
	"res://addons/tilbuci/script/actions/tb_actions_debug.gd",
]

## Actions refused by the compatibility profile (plans/tbgodot-plan.md, 2.2).
const BLOCKED_ACTIONS := [
	"system.getqr", "system.closeqr",
	"system.openembed", "system.closeembed", "system.embedplace",
	"system.embedreset", "system.embedshow", "system.embedtab",
	"system.ifpwa", "system.ifpwainstalled", "system.ifwebsite",
	"system.ifdesktop", "system.ifmobile", "system.ifpublish", "system.ifplayer",
	"system.logout", "system.visitoringroup", "system.sendevent",
	"runtime.ifbrowser", "input.login",
	"data.event", "data.eventclear",
	"call.process", "call.sdprocess", "call.url",
	"overlay.show",
	"css.set", "css.clear",
]

const BLOCKED_PREFIXES := ["showtime.", "elearning.", "share."]

## Actions accepted but without effect inside a Godot host.
const NOOP_ACTIONS := [
	"system.pwainstall", "runtime.install",
	"runtime.startkiosk", "runtime.endkiosk",
	# Telemetry: reported but harmless, so the movie keeps running.
	"analytics.event",
]

const CONTENT_KEYS := ["_CONTENTX", "_CONTENTY", "_CONTENTWIDTH", "_CONTENTHEIGHT"]

var surface
var vars: TilBuciVariables
var snippets: TilBuciSnippetStore
var local: TilBuciLocalStore
var handlers: Dictionary = {}
var timers: Dictionary = {}
var groups: Array = []
## Callables registered by the host and reachable through system.calljs.
var host_calls: Dictionary = {}
## Optional callback used by system.quit instead of closing the scene tree.
var quit_handler: Callable = Callable()
var runtime_id: String = "godot"
var version: String = "0.1.0"

## Current group of strings.json used to resolve "$name" values.
var string_group: String = "default"
## Values loaded by string.loadfile (replace the previous file content).
var loaded_strings: Dictionary = {}
## Values set by string.setglobal.
var text_globals: Dictionary = {}
## Substitutions set by replace.setstring and replace.setfile.
var replace_strings: Dictionary = {}
var replace_files: Dictionary = {}
## True after the first visitor interaction (used by ?_HADINTERACTION).
var had_interaction: bool = false


func _init(surface_ref = null) -> void:
	surface = surface_ref
	vars = TilBuciVariables.new()
	snippets = TilBuciSnippetStore.new()
	local = TilBuciLocalStore.new()
	TilBuciActionCatalog.load_catalog()
	register_defaults()


func register_defaults() -> void:
	for path in GROUP_PATHS:
		if not ResourceLoader.exists(path):
			continue
		var script: GDScript = load(path)
		if script == null:
			TilBuciLog.warning("script", "Action group not loaded", {"path": path})
			continue
		var group = script.new(self)
		if group.has_method("register"):
			group.call("register")
			groups.append(group)
		else:
			TilBuciLog.warning("script", "Group without register()", {"path": path})
	TilBuciLog.info("script", "Action engine ready", {
		"handlers": handlers.size(),
		"catalog": TilBuciActionCatalog.summary(),
	})


## --- execution --------------------------------------------------------------

func run(value, already_parsed: bool = false) -> bool:
	var actions: Array = []
	if already_parsed and value is Array:
		actions = value
	elif already_parsed and value is Dictionary:
		actions = [value] as Array
	else:
		actions = TilBuciActionList.parse(value)
	for action in actions:
		if not (action is Dictionary):
			continue
		if not execute(action):
			return false
	return true


## Parses and runs a TilBuci action script, mirroring
## com.tilbuci.script.ScriptParser.run(scr, false): a JSON object is a single
## action, a JSON array is a list (nested arrays are accepted).
## Returns false when the text is not valid JSON or is not an object/array.
func run_script(text: String) -> bool:
	var trimmed := text.strip_edges()
	if trimmed.is_empty():
		return false
	var json := JSON.new()
	if json.parse(trimmed) != OK:
		TilBuciLog.warning("script", "Invalid script", {
			"error": json.get_error_message(),
			"line": json.get_error_line(),
			"raw": trimmed.substr(0, 120),
		})
		return false
	return run_parsed(json.data)


## Runs an already parsed script: a Dictionary executes one action and an
## Array runs every entry in order. Mirrors the recursive part of
## ScriptParser.run.
func run_parsed(value) -> bool:
	if value is Dictionary:
		var action := value as Dictionary
		if TilBuciUtil.to_string_safe(action.get("ac", ""), "").is_empty():
			TilBuciLog.warning("script", "Action without 'ac' field", {"action": action})
			return false
		return execute(action)
	if value is Array:
		var ok := true
		for item in value:
			if not run_parsed(item):
				ok = false
		return ok
	return false


func execute(action: Dictionary) -> bool:
	var action_name := TilBuciUtil.to_string_safe(action.get("ac", ""), "")
	if action_name.is_empty():
		return true
	var params: Array = TilBuciUtil.to_array(action.get("param", []))
	var handler: Callable = handlers.get(action_name, Callable())
	if handler.is_valid():
		return bool(handler.call(params, action))
	# Blocked and unknown actions are reported but do not abort the list: the
	# movie keeps running and the host can decide what to do with the report.
	if is_blocked(action_name):
		TilBuciLog.warning("script", "Action blocked by the Godot profile", {"ac": action_name})
		action_failed.emit(action_name, "blocked")
		run_event(action, "error")
		return true
	if action_name in NOOP_ACTIONS:
		TilBuciLog.info("script", "Action has no effect on the Godot host", {"ac": action_name})
		return true
	TilBuciLog.error("script", "Action not implemented", {"ac": action_name})
	action_failed.emit(action_name, "not_implemented")
	run_event(action, "error")
	return true


func run_event(events: Dictionary, key: String) -> bool:
	if events == null or not events.has(key):
		return true
	return run(events[key], true)


func run_named_action(action_name: String) -> bool:
	if surface == null or surface.movie == null:
		return false
	return run(surface.movie.named_action(action_name), true)


func is_blocked(action_name: String) -> bool:
	if action_name in BLOCKED_ACTIONS:
		return true
	for prefix in BLOCKED_PREFIXES:
		if action_name.begins_with(prefix):
			return true
	return false


## Ends the running Godot scene tree (system.quit). When the host registers a
## quit_handler it is called instead, allowing graceful shutdown or tests.
func quit_runtime() -> bool:
	if quit_handler.is_valid():
		quit_handler.call()
		return true
	if surface == null or not (surface is Node):
		TilBuciLog.warning("system", "system.quit without a host node")
		return false
	var node := surface as Node
	if not node.is_inside_tree():
		TilBuciLog.warning("system", "system.quit outside the scene tree")
		return false
	var tree := node.get_tree()
	if tree == null:
		return false
	TilBuciLog.info("system", "system.quit requested; quitting the runtime")
	tree.quit()
	return true


## --- host callbacks (system.calljs) -----------------------------------------

## Registers the callable used when a movie runs system.calljs with this name.
## Returns false for an empty name or an invalid callable.
func register_host_call(callback_name: String, callback: Callable) -> bool:
	var name := callback_name.strip_edges()
	if name.is_empty() or not callback.is_valid():
		TilBuciLog.warning("script", "Invalid host callback", {"name": callback_name})
		return false
	host_calls[name] = callback
	TilBuciLog.info("script", "Host callback registered", {"name": name})
	return true


func unregister_host_call(callback_name: String) -> void:
	host_calls.erase(callback_name)


func has_host_call(callback_name: String) -> bool:
	return host_calls.has(callback_name)


## Calls the callback registered under `callback_name`, mirroring TBB_callJs
## from the Haxe player: returns false when the name is unknown. Extra arguments
## are dropped and missing ones use the callback defaults, like a JS function
## would ignore extra arguments.
func call_host(callback_name: String, args: Array) -> bool:
	if surface != null and not bool(surface.allow_host_calls):
		TilBuciLog.warning("script", "Host calls disabled", {"name": callback_name})
		action_failed.emit("system.calljs", "host_calls_disabled:" + callback_name)
		return false
	external_called.emit(callback_name, args)
	if not host_calls.has(callback_name):
		TilBuciLog.warning("script", "Host callback not registered", {
			"name": callback_name, "args": args.size(),
		})
		action_failed.emit("system.calljs", "host_callback_missing:" + callback_name)
		return false
	var callback: Callable = host_calls[callback_name]
	if not callback.is_valid():
		TilBuciLog.warning("script", "Invalid host callback", {"name": callback_name})
		action_failed.emit("system.calljs", "host_callback_invalid:" + callback_name)
		return false
	var arity := callback.get_argument_count()
	if arity >= 0 and args.size() > arity:
		TilBuciLog.info("script", "Host callback ignores extra arguments", {
			"name": callback_name, "sent": args.size(), "accepted": arity,
		})
		callback.callv(args.slice(0, arity))
	else:
		callback.callv(args)
	return true


## --- timers -----------------------------------------------------------------

func set_timer(timer_name: String, milliseconds: int, repeat: int, events: Dictionary) -> bool:
	clear_timer(timer_name)
	var host := host_node()
	if host == null:
		TilBuciLog.warning("script", "Timer without a valid host",
				{"timer": timer_name, "surface": surface})
		return false
	if not host.is_inside_tree():
		TilBuciLog.warning("script", "Timer created outside the tree", {"timer": timer_name})
		return false
	var node := Timer.new()
	node.name = "TilBuciTimer_" + timer_name.replace(" ", "_")
	# Haxe ActionTimer: stp is the number of ticks; the last tick also runs the
	# "end" event. stp == 1 therefore fires once and ends (one_shot); stp <= 0
	# was accepted as a single run by older fixtures.
	node.one_shot = repeat <= 1
	node.wait_time = maxf(0.001, float(milliseconds) / 1000.0)
	timers[timer_name] = {"node": node, "events": events, "repeat": repeat, "count": 0}
	node.timeout.connect(_on_timer_timeout.bind(timer_name))
	host.add_child(node)
	node.start()
	return true


## Node used to host timers (the surface itself).
func host_node() -> Node:
	if surface is Node:
		return surface as Node
	return null


func _on_timer_timeout(timer_name: String) -> void:
	if not timers.has(timer_name):
		return
	var info: Dictionary = timers[timer_name]
	info["count"] = int(info["count"]) + 1
	run_event(info["events"], "tick")
	var repeat := int(info["repeat"])
	if repeat <= 1 or int(info["count"]) >= repeat:
		_finish_timer(timer_name)
		run_event(info["events"], "end")


func clear_timer(timer_name: String) -> bool:
	if not timers.has(timer_name):
		return false
	_finish_timer(timer_name)
	return true


func clear_all_timers() -> bool:
	for timer_name in timers.keys():
		_finish_timer(String(timer_name))
	timers.clear()
	return true


func _finish_timer(timer_name: String) -> void:
	if not timers.has(timer_name):
		return
	var info: Dictionary = timers[timer_name]
	var node = info.get("node", null)
	timers.erase(timer_name)
	if node != null and is_instance_valid(node):
		if node is Timer:
			(node as Timer).stop()
		node.queue_free()


## --- value resolution -------------------------------------------------------

func resolve_string(value) -> String:
	return _resolve_string(value, true)


## Resolves `$variables` like resolve_string() but does not run the
## replace.setstring substitutions. Used for replace.* keys, which must keep
## their literal marker (for example "[NAME]") when looked up or cleared.
func resolve_plain_string(value) -> String:
	return _resolve_string(value, true, false)


## Equivalent to Haxe `ScriptParser.parseString()`: text instances run their
## asset content through it (ParagraphImage.setText/load), so `$variables` are
## resolved and `replace.setstring` markers such as [NAME] are substituted.
## Unknown "$..." text returns unchanged and without a warning, because a
## paragraph may legitimately start with a dollar sign.
func parse_text(value) -> String:
	return _resolve_string(value, false)


func _resolve_string(value, warn: bool, replacements: bool = true) -> String:
	var text := TilBuciUtil.to_string_safe(value, "")
	if not text.begins_with("$") or text.length() < 2:
		return _maybe_replace(text, replacements)
	var key := text.substr(1)
	var resolved = string_global(key)
	if resolved == null and text_globals.has(key):
		resolved = text_globals[key]
	if resolved == null and vars.has_string(key):
		resolved = vars.get_string(key)
	if resolved == null and loaded_strings.has(key):
		resolved = loaded_strings[key]
	if resolved == null:
		resolved = _group_string(key)
	if resolved != null:
		return _maybe_replace(String(resolved), replacements)
	if warn:
		TilBuciLog.warning("script", "Unresolved string", {"key": key})
	return _maybe_replace(text, replacements)


func _maybe_replace(text: String, replacements: bool) -> String:
	return apply_replacements(text) if replacements else text


## Resolves a key inside strings.json for the active group (default fallback).
func _group_string(key: String) -> Variant:
	if surface == null or surface.movie == null:
		return null
	var groups: Dictionary = surface.movie.strings
	if groups.has(string_group):
		var group = groups[string_group]
		if group is Dictionary and group.has(key):
			return group[key]
	if groups.has("default"):
		var fallback = groups["default"]
		if fallback is Dictionary and fallback.has(key):
			return fallback[key]
	return null


func apply_replacements(text: String) -> String:
	if replace_strings.is_empty() or text.is_empty():
		return text
	var result := text
	for needle in replace_strings.keys():
		result = result.replace(String(needle), String(replace_strings[needle]))
	return result


## Applies replace.setfile to a media path (see plans, section 2.2.E).
## Haxe ScriptParser.parsePath() does a raw StringTools.replace() for each
## entry, so a key such as "default" also rewrites "media/picture/default/x.png".
func resolve_media_path(path: String) -> String:
	if replace_files.is_empty():
		return path
	var result := path
	for key in replace_files.keys():
		result = result.replace(String(key), String(replace_files[key]))
	return result


## Locates a string/array data file: media/strings first, then the media root.
func data_file_path(file_name: String) -> String:
	if surface == null or surface.movie == null:
		return ""
	var base: String = surface.movie.media_dir()
	var candidates := [
		base.path_join("strings").path_join(file_name + ".json"),
		base.path_join(file_name + ".json"),
	]
	for candidate in candidates:
		if FileAccess.file_exists(candidate):
			return candidate
	return ""


func load_string_file(file_name: String) -> bool:
	var path := data_file_path(file_name)
	if path.is_empty():
		TilBuciLog.error("script", "String file not found", {"name": file_name})
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		TilBuciLog.error("script", "Invalid string file", {"path": path})
		return false
	loaded_strings = parsed
	TilBuciLog.info("script", "String file loaded", {
		"name": file_name,
		"keys": loaded_strings.size(),
	})
	return true


func load_array_file(file_name: String) -> bool:
	var path := data_file_path(file_name)
	if path.is_empty():
		TilBuciLog.error("script", "Array file not found", {"name": file_name})
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Array):
		TilBuciLog.error("script", "Invalid array file", {"path": path})
		return false
	vars.set_array_values(file_name, parsed)
	TilBuciLog.info("script", "Array file loaded", {
		"name": file_name,
		"values": vars.array_size(file_name),
	})
	return true


func resolve_int(value) -> int:
	if value is int or value is float:
		return int(value)
	var text := TilBuciUtil.to_string_safe(value, "")
	if text.begins_with("#") and text.length() > 1:
		var key := text.substr(1)
		var number = number_global(key)
		if number != null:
			return int(round(float(number)))
		if vars.has_float(key):
			return int(round(vars.get_float(key)))
		if vars.has_int(key):
			return vars.get_int(key)
		TilBuciLog.warning("script", "Unresolved number", {"key": key})
		return 0
	# Haxe uses Std.parseInt for literals: it stops at the decimal point
	# ("7.9" -> 7) instead of rounding. String.to_int() has the same rule.
	return text.strip_edges().to_int()


func resolve_float(value) -> float:
	if value is int or value is float:
		return float(value)
	var text := TilBuciUtil.to_string_safe(value, "")
	if text.begins_with("#") and text.length() > 1:
		var key := text.substr(1)
		var number = number_global(key)
		if number != null:
			return float(number)
		if vars.has_float(key):
			return vars.get_float(key)
		if vars.has_int(key):
			return float(vars.get_int(key))
		TilBuciLog.warning("script", "Unresolved number", {"key": key})
		return 0.0
	return TilBuciUtil.to_float(text, 0.0)


func resolve_bool(value) -> bool:
	if value is bool:
		return value
	var text := TilBuciUtil.to_string_safe(value, "")
	if text.begins_with("?") and text.length() > 1:
		var key := text.substr(1)
		var flag = bool_global(key)
		if flag != null:
			return bool(flag)
		if vars.has_bool(key):
			return vars.get_bool(key)
		TilBuciLog.warning("script", "Unresolved boolean", {"key": key})
		return false
	return TilBuciUtil.to_bool(text, false)


func string_global(key: String) -> Variant:
	var movie = surface.movie if surface != null else null
	var scene = surface.scene if surface != null else null
	match key:
		"_MOVIETITLE":
			return movie.title if movie != null else ""
		"_MOVIEID":
			return movie.id if movie != null else ""
		"_SCENETITLE":
			return scene.title if scene != null else ""
		"_SCENEID":
			return scene.id if scene != null else ""
		"_ORIENTATION":
			return surface.orientation() if surface != null else "horizontal"
		"_RENDER":
			return "native"
		"_RUNTIME":
			return runtime_id
		"_VERSION":
			return version
		"_URLMOVIE":
			return ""
		"_URLSCENE":
			return ""
		"_USERNAME":
			return ""
		"_WSSERVER":
			return ""
		"_SESSION":
			return ""
		"_YEAR":
			return Time.get_date_string_from_system().substr(0, 4)
		"_MONTH":
			return Time.get_date_string_from_system().substr(5, 2)
		"_DAY":
			return Time.get_date_string_from_system().substr(8, 2)
		"_HOUR":
			return Time.get_time_string_from_system().substr(0, 2)
		"_MINUTE":
			return Time.get_time_string_from_system().substr(3, 2)
		"_SECOND":
			return Time.get_time_string_from_system().substr(6, 2)
		"_DATE":
			return Time.get_date_string_from_system()
		"_TIME":
			return Time.get_time_string_from_system()
	if key == "_FORM" or key.begins_with("_FORM:"):
		if surface == null:
			return ""
		var form_field := key.substr(6) if key.begins_with("_FORM:") else ""
		return surface.get_form_value(form_field)
	if key.begins_with("_TEXTS:"):
		var text_name := key.substr(7)
		if movie != null and movie.strings.has("default"):
			var group = movie.strings["default"]
			if group is Dictionary:
				return TilBuciUtil.to_string_safe(group.get(text_name, ""), "")
		return ""
	if key.begins_with("_INSTANCE"):
		return _instance_string_global(key)
	return null


func number_global(key: String) -> Variant:
	var movie = surface.movie if surface != null else null
	match key:
		"_KEYFRAME":
			return surface.current_keyframe if surface != null else 0
		"_AREABIG":
			return movie.screen.big if movie != null else 0
		"_AREASMALL":
			return movie.screen.small if movie != null else 0
		"_CONTENTX":
			return surface.display_rect().position.x if surface != null else 0.0
		"_CONTENTY":
			return surface.display_rect().position.y if surface != null else 0.0
		"_CONTENTWIDTH":
			return surface.display_rect().size.x if surface != null else 0.0
		"_CONTENTHEIGHT":
			return surface.display_rect().size.y if surface != null else 0.0
	if key.begins_with("_INSTANCE"):
		var node = _instance_from_global(key)
		if node != null:
			return node.get_prop(_prop_from_global(key))
	return null


func bool_global(key: String) -> Variant:
	match key:
		"_PLAYING":
			return surface.playing if surface != null else false
		"_SERVER", "_USERLOGGED":
			return false
		"_HADINTERACTION":
			return had_interaction
	if key.begins_with("_INSTANCE"):
		var node = _instance_from_global(key)
		if node == null:
			return null
		var prop := _prop_from_global(key)
		match prop:
			"playing":
				return node.is_media_playing()
			"visible":
				return node.visible
			"fontbold":
				return node.current_layout.text_bold
			"fontitalic":
				return node.current_layout.text_italic
	return null


func _instance_from_global(key: String):
	if surface == null:
		return null
	var separator := key.find(":")
	if separator < 0:
		return null
	return surface.instance_node(key.substr(separator + 1))


func _prop_from_global(key: String) -> String:
	var separator := key.find(":")
	var base := key.substr(0, separator) if separator > 0 else key
	base = base.trim_prefix("_INSTANCE").to_lower()
	match base:
		"x":
			return "x"
		"y":
			return "y"
		"width":
			return "width"
		"height":
			return "height"
		"alpha":
			return "alpha"
		"volume":
			return "volume"
		"order":
			return "order"
		"coloralpha":
			return "coloralpha"
		"rotation":
			return "rotation"
		"fontsize":
			return "fontsize"
		"fontleading":
			return "fontleading"
		"playing":
			return "playing"
		"visible":
			return "visible"
		_: 
			return base


func _instance_string_global(key: String) -> Variant:
	var node = _instance_from_global(key)
	if node == null:
		return null
	var prop := _prop_from_global(key)
	match prop:
		"color":
			return node.current_layout.color.to_html(false)
		"text":
			return node.text_content()
		"font":
			return node.current_layout.text_font
		"fontcolor":
			return node.current_layout.text_color.to_html(false)
	return null
