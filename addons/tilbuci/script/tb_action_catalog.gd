# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciActionCatalog
extends RefCounted
## Read-only access to the action catalog generated from the Haxe sources.

const CATALOG_PATH := "res://addons/tilbuci/script/action_catalog.json"

static var _data: Dictionary = {}
static var _loaded: bool = false


static func load_catalog(force: bool = false) -> bool:
	if _loaded and not force:
		return not _data.is_empty()
	_loaded = true
	if not FileAccess.file_exists(CATALOG_PATH):
		TilBuciLog.error("catalog", "Action catalog not found", {"path": CATALOG_PATH})
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
	if not (parsed is Dictionary):
		TilBuciLog.error("catalog", "Invalid action catalog", {"path": CATALOG_PATH})
		return false
	_data = parsed
	TilBuciLog.info("catalog", "Action catalog loaded", {
		"total": count(),
		"groups": groups().size(),
	})
	return true


static func is_loaded() -> bool:
	return _loaded


static func count() -> int:
	return actions().size()


static func actions() -> Dictionary:
	if not _loaded:
		load_catalog()
	var list = _data.get("actions", {})
	return list if list is Dictionary else {}


static func groups() -> Dictionary:
	if not _loaded:
		load_catalog()
	var list = _data.get("groups", {})
	return list if list is Dictionary else {}


static func has(action_name: String) -> bool:
	return actions().has(action_name)


static func entry(action_name: String) -> Dictionary:
	var list := actions()
	if list.has(action_name):
		return list[action_name]
	return {}


static func group_of(action_name: String) -> String:
	return String(entry(action_name).get("group", ""))


static func params_of(action_name: String) -> Array:
	return TilBuciUtil.to_array(entry(action_name).get("params", []))


static func events_of(action_name: String) -> Array:
	return TilBuciUtil.to_array(entry(action_name).get("events", []))


static func summary() -> String:
	if not _loaded:
		load_catalog()
	var sources: Dictionary = _data.get("sources", {})
	var parts := PackedStringArray()
	for key in sources.keys():
		parts.append("%s=%s" % [key, sources[key]])
	return "actions=%d | %s" % [count(), ", ".join(parts)]
