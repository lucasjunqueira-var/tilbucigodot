# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciProfile
extends RefCounted
## Compatibility profile (addons/tilbuci/script/profile.json).
##
## Same data used by the movie validator and by the runtime when deciding what
## is blocked, optional or a harmless no-op inside a Godot host.

const PATH := "res://addons/tilbuci/script/profile.json"
const DEFAULT_PROFILE := "godot-core"
const EXTENDED_PROFILE := "godot-extended"

static var _data: Dictionary = {}
static var _loaded: bool = false


static func load_profile(force: bool = false) -> bool:
	if _loaded and not force:
		return not _data.is_empty()
	_loaded = true
	if not FileAccess.file_exists(PATH):
		TilBuciLog.error("profile", "profile.json not found", {"path": PATH})
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not (parsed is Dictionary):
		TilBuciLog.error("profile", "Invalid profile.json", {"path": PATH})
		return false
	_data = parsed
	TilBuciLog.info("profile", "Compatibility profile loaded", {
		"version": _data.get("version", 0),
		"profiles": profiles().size(),
	})
	return true


static func profiles() -> PackedStringArray:
	if not _loaded:
		load_profile()
	var names := PackedStringArray()
	var list = _data.get("profiles", {})
	if list is Dictionary:
		for key in list.keys():
			names.append(String(key))
	names.sort()
	return names


static func section(profile_name: String, key: String) -> Array:
	if not _loaded:
		load_profile()
	var list = _data.get("profiles", {})
	if not (list is Dictionary) or not list.has(profile_name):
		return []
	var profile = list[profile_name]
	if not (profile is Dictionary):
		return []
	return TilBuciUtil.to_array(profile.get(key, []))


static func blocked_prefixes(profile_name: String = DEFAULT_PROFILE) -> Array:
	return section(profile_name, "blocked_prefixes")


static func blocked_actions(profile_name: String = DEFAULT_PROFILE) -> Array:
	return section(profile_name, "blocked_actions")


static func extended_actions(profile_name: String = DEFAULT_PROFILE) -> Array:
	return section(profile_name, "extended_actions")


static func noop_actions(profile_name: String = DEFAULT_PROFILE) -> Array:
	return section(profile_name, "noop_actions")


## Actions that are reported but harmless (telemetry, for instance).
static func ignored_actions(profile_name: String = DEFAULT_PROFILE) -> Array:
	return section(profile_name, "ignored_actions")


## Prefixes whose actions are reported but not blocking (web-only features).
static func ignored_prefixes(profile_name: String = DEFAULT_PROFILE) -> Array:
	return section(profile_name, "ignored_prefixes")


static func is_ignored(action_name: String, profile_name: String = DEFAULT_PROFILE) -> bool:
	if action_name in ignored_actions(profile_name):
		return true
	for prefix in ignored_prefixes(profile_name):
		if action_name.begins_with(String(prefix)):
			return true
	return false


static func media_formats(kind: String) -> Array:
	if not _loaded:
		load_profile()
	var media = _data.get("media", {})
	if media is Dictionary:
		return TilBuciUtil.to_array(media.get(kind, []))
	return []


## A core profile also blocks everything listed as extended.
static func is_blocked(action_name: String, profile_name: String = DEFAULT_PROFILE) -> bool:
	if action_name.is_empty():
		return false
	if action_name in blocked_actions(profile_name):
		return true
	for prefix in blocked_prefixes(profile_name):
		if action_name.begins_with(String(prefix)):
			return true
	if profile_name == DEFAULT_PROFILE and action_name in extended_actions(DEFAULT_PROFILE):
		return true
	return false


static func is_extended(action_name: String) -> bool:
	return action_name in extended_actions(DEFAULT_PROFILE)


static func is_noop(action_name: String, profile_name: String = DEFAULT_PROFILE) -> bool:
	return action_name in noop_actions(profile_name)


static func reason(action_name: String) -> String:
	if not _loaded:
		load_profile()
	var reasons = _data.get("reasons", {})
	if reasons is Dictionary and reasons.has(action_name):
		return String(reasons[action_name])
	var prefixes = _data.get("prefix_reasons", {})
	if prefixes is Dictionary:
		for prefix in prefixes.keys():
			if action_name.begins_with(String(prefix)):
				return String(prefixes[prefix])
	if is_extended(action_name):
		return "optional feature of the godot-extended profile"
	return ""
