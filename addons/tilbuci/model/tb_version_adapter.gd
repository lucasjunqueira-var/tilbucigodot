# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciVersionAdapter
extends RefCounted
## Normalizes movie.json between TilBuci format versions.
##
## The models document version 25 while samples range from 14 to 27, and fields
## such as "inputs", "plugins" and "actions" are serialized as empty Arrays when
## unused. This adapter produces a single internal shape so the rest of the
## add-on never needs to guess.
##
## Older movies are accepted as-is: the adapter only fills missing fields. A
## movie newer than MAX_SUPPORTED is reported because new fields may be ignored.

const LEGACY_VERSION := 25
const MAX_SUPPORTED := 27


static func normalize(raw: Dictionary) -> Dictionary:
	var data: Dictionary = raw.duplicate(true)

	var version := TilBuciUtil.to_int(data.get("version", LEGACY_VERSION), LEGACY_VERSION)
	if version < LEGACY_VERSION:
		TilBuciLog.info("model", "Movie uses an older version than documented", {
			"version": version,
			"documented": LEGACY_VERSION,
		})
	if version > MAX_SUPPORTED:
		TilBuciLog.warning("model", "Movie is newer than the supported version", {
			"version": version,
			"max": MAX_SUPPORTED,
		})
	data["version"] = version

	for dictionary_key in ["inputs", "plugins"]:
		data[dictionary_key] = as_dictionary(data.get(dictionary_key, null))
	# "actions" is an Array of {name, ac} in the movie.json, but the player uses
	# it as a name -> actions map, so both shapes are normalized here.
	data["actions"] = as_actions(data.get("actions", null))

	for array_key in ["tags", "fonts", "texts", "numbers", "flags"]:
		if not (data.get(array_key, null) is Array):
			data[array_key] = []

	if data.get("theme", null) is Dictionary:
		data["theme"] = JSON.stringify(data["theme"])
	elif not (data.get("theme", null) is String):
		data["theme"] = ""

	if not (data.get("screen", null) is Dictionary):
		data["screen"] = {"big": 1920, "small": 1080, "type": "both", "bgcolor": "0x000000"}

	for string_key in ["acstart", "scstart", "style", "highlight", "loadingic",
			"origin", "animation"]:
		if data.get(string_key, null) == null:
			data[string_key] = ""

	return data


## Normalizes the named actions list: Array of {name, ac} or an id map.
static func as_actions(value) -> Dictionary:
	if value is Dictionary:
		return value
	var result: Dictionary = {}
	if value is Array:
		for entry in value:
			if not (entry is Dictionary):
				continue
			var action_name := TilBuciUtil.to_string_safe(entry.get("name", ""), "")
			if action_name.is_empty():
				continue
			result[action_name] = entry.get("ac", "")
	return result


## Returns {} for null/Array values and parses JSON object strings.
static func as_dictionary(value) -> Dictionary:
	if value is Dictionary:
		return value
	if value is String:
		return TilBuciUtil.to_dictionary(value)
	return {}


static func as_array(value) -> Array:
	if value is Array:
		return value
	return TilBuciUtil.to_array(value)
