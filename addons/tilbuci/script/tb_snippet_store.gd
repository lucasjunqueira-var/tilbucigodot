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
var _actions: Dictionary = {}


func register_group_group(group_name: String, data: Dictionary) -> int:
	var registered := 0
	for snippet_name in data.keys():
		var value = data[snippet_name]
		var list := TilBuciActionList.parse(value)
		_actions[String(snippet_name)] = list
		registered += 1
		var group_list: Array = _groups.get(group_name, [])
		if not group_list.has(String(snippet_name)):
			group_list.append(String(snippet_name))
		_groups[group_name] = group_list
	TilBuciLog.info("snippets", "Snippet group loaded", {
		"group": group_name,
		"snippets": registered,
	})
	return registered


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
	for snippet_name in _groups[group_name]:
		if not _owns_other_group(String(snippet_name), group_name):
			_actions.erase(String(snippet_name))
	_groups.erase(group_name)
	return true


func clear() -> void:
	_groups.clear()
	_actions.clear()


func group_count() -> int:
	return _groups.size()


func _owns_other_group(snippet_name: String, except_group: String) -> bool:
	for group_name in _groups.keys():
		if String(group_name) == except_group:
			continue
		var list: Array = _groups[group_name]
		if list.has(snippet_name):
			return true
	return false
