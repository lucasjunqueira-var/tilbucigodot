# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciSnippetStore
extends RefCounted
## Runtime store for dynamic snippet groups (snippets.load and "sn").
##
## Snippets are part of the normal movie flow, so they are supported rather
## than blocked; every loaded group is validated when it arrives because its
## content is not known at import time.

var _groups: Dictionary = {}
## Parsed snippets per group, so unloading one group can fall back to a
## snippet with the same name from another loaded group (like Haxe scans
## every group in _dSnippets on run()).
var _group_actions: Dictionary = {}
var _actions: Dictionary = {}


func register_group_group(group_name: String, data: Dictionary) -> int:
	var entries: Dictionary = {}
	for snippet_name in data.keys():
		var name := String(snippet_name)
		entries[name] = TilBuciActionList.parse(data[snippet_name])
	_group_actions[group_name] = entries
	_groups[group_name] = entries.keys()
	_rebuild_actions()
	TilBuciLog.info("snippets", "Snippet group loaded", {
		"group": group_name,
		"snippets": entries.size(),
	})
	return entries.size()


func _rebuild_actions() -> void:
	_actions.clear()
	for group_name in _groups.keys():
		var entries = _group_actions.get(group_name, {})
		if not (entries is Dictionary):
			continue
		for snippet_name in (entries as Dictionary).keys():
			_actions[String(snippet_name)] = (entries as Dictionary)[snippet_name]


func load_group_file(group_name: String, path: String) -> bool:
	if not FileAccess.file_exists(path):
		TilBuciLog.error("snippets", "Snippet file not found", {"path": path})
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		TilBuciLog.error("snippets", "Invalid snippet file", {"path": path})
		return false
	register_group_group(group_name, parsed)
	return true


func has(snippet_name: String) -> bool:
	return _actions.has(snippet_name)


func actions(snippet_name: String) -> Array:
	return TilBuciActionList.parse(_actions.get(snippet_name, []))


func names() -> PackedStringArray:
	var result := PackedStringArray()
	for key in _actions.keys():
		result.append(String(key))
	result.sort()
	return result


func unload_group(group_name: String) -> bool:
	if not _groups.has(group_name):
		return false
	_groups.erase(group_name)
	_group_actions.erase(group_name)
	_rebuild_actions()
	return true


func clear() -> void:
	_groups.clear()
	_group_actions.clear()
	_actions.clear()


func group_count() -> int:
	return _groups.size()
