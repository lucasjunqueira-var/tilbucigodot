# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciLog
extends RefCounted
## Structured logging shared by every TilBuci add-on subsystem.
##
## The player never fails silently: unknown actions, refused media and missing
## files all go through this log and are also forwarded to registered
## listeners, so a surface can turn them into signals.

enum Severity {
	DEBUG,
	INFO,
	WARNING,
	ERROR,
	NONE,
}

const MAX_ENTRIES := 2000
## Project setting read on first use (debug/info/warning/error/none).
const SETTING := "tilbuci/log_level"

static var _entries: Array[Dictionary] = []
static var _listeners: Array[Callable] = []
static var _min_severity: int = Severity.INFO
static var _configured: bool = false


## Applies the project setting once. Call with force=true to re-read it.
static func configure(force: bool = false) -> void:
	if _configured and not force:
		return
	_configured = true
	_min_severity = severity_from_name(String(
		ProjectSettings.get_setting(SETTING, "info")))


static func severity_from_name(name: String) -> int:
	match name.strip_edges().to_lower():
		"debug":
			return Severity.DEBUG
		"info":
			return Severity.INFO
		"warning", "warn":
			return Severity.WARNING
		"error":
			return Severity.ERROR
		"none", "silent", "off":
			return Severity.NONE
	return Severity.INFO


static func set_min_severity(value: int) -> void:
	_min_severity = value
	_configured = true


static func get_min_severity() -> int:
	return _min_severity


static func add_listener(callback: Callable) -> void:
	if not _listeners.has(callback):
		_listeners.append(callback)


static func remove_listener(callback: Callable) -> void:
	_listeners.erase(callback)


static func debug(source: String, message: String, data: Dictionary = {}) -> void:
	_push(Severity.DEBUG, source, message, data)


static func info(source: String, message: String, data: Dictionary = {}) -> void:
	_push(Severity.INFO, source, message, data)


static func warning(source: String, message: String, data: Dictionary = {}) -> void:
	_push(Severity.WARNING, source, message, data)


static func error(source: String, message: String, data: Dictionary = {}) -> void:
	_push(Severity.ERROR, source, message, data)


static func entries() -> Array[Dictionary]:
	return _entries.duplicate()


static func entries_by_severity(severity: int) -> Array[Dictionary]:
	var filtered: Array[Dictionary] = []
	for entry in _entries:
		if int(entry["severity"]) == severity:
			filtered.append(entry)
	return filtered


static func last_entry() -> Dictionary:
	if _entries.is_empty():
		return {}
	return _entries[_entries.size() - 1]


static func clear() -> void:
	_entries.clear()


static func _push(severity: int, source: String, message: String, data: Dictionary) -> void:
	configure()
	if severity < _min_severity:
		return
	var entry: Dictionary = {
		"time": Time.get_time_string_from_system(),
		"severity": severity,
		"source": source,
		"message": message,
		"data": data,
	}
	_entries.append(entry)
	if _entries.size() > MAX_ENTRIES:
		_entries.pop_front()
	_print_entry(entry)
	for listener in _listeners:
		if listener.is_valid():
			listener.call(entry)


static func _print_entry(entry: Dictionary) -> void:
	var line := "%s %s: %s" % [_tag(int(entry["severity"])), entry["source"], entry["message"]]
	var data: Dictionary = entry["data"]
	if not data.is_empty():
		line += " " + JSON.stringify(data)
	match int(entry["severity"]):
		Severity.ERROR:
			push_error(line)
		Severity.WARNING:
			push_warning(line)
		_:
			print(line)


static func _tag(severity: int) -> String:
	match severity:
		Severity.DEBUG:
			return "[TilBuci][debug]"
		Severity.WARNING:
			return "[TilBuci][warning]"
		Severity.ERROR:
			return "[TilBuci][error]"
		_:
			return "[TilBuci]"
