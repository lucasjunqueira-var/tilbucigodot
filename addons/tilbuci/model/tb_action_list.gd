# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciActionList
extends RefCounted
## Normalizes the several action list representations used by TilBuci.
##
## Action lists are stored as escaped JSON strings inside movie.json, scenes and
## collections, but may also appear already parsed as Array or as a single
## Dictionary. Empty values are allowed and mean "no action".
##
## Parsed strings are memoized: the same escaped JSON is parsed once and the
## returned Array is shared. Callers must treat it as read-only.

## Maximum number of distinct action strings kept in the cache.
const CACHE_LIMIT := 512

static var _cache: Dictionary = {}
static var _cache_order: Array[String] = []
static var _hits: int = 0
static var _misses: int = 0


## Returns the action list as Array of Dictionaries (possibly empty).
static func parse(value) -> Array:
	if value == null:
		return []
	if value is Array:
		return value
	if value is Dictionary:
		return [value] as Array
	if value is String:
		return _parse_text(String(value))
	return []


static func is_empty(value) -> bool:
	return parse(value).is_empty()


## Returns the action names of a list, useful for validation and coverage.
static func names(value) -> PackedStringArray:
	var result := PackedStringArray()
	for action in parse(value):
		if action is Dictionary:
			result.append(String(action.get("ac", "")))
	return result


## Cache counters for benchmarks and diagnostics.
static func cache_stats() -> Dictionary:
	return {
		"size": _cache.size(),
		"limit": CACHE_LIMIT,
		"hits": _hits,
		"misses": _misses,
	}


static func reset_cache() -> void:
	_cache.clear()
	_cache_order.clear()
	_hits = 0
	_misses = 0


static func _parse_text(value: String) -> Array:
	var text := value.strip_edges()
	if text.is_empty():
		return []
	if _cache.has(text):
		_hits += 1
		var cached: Array = _cache[text]
		return cached
	_misses += 1
	var result: Array = []
	var parsed = JSON.parse_string(text)
	if parsed is Array:
		result = parsed
	elif parsed is Dictionary:
		result = [parsed] as Array
	else:
		TilBuciLog.warning("actions", "Invalid action list", {
			"raw": text.substr(0, 120)})
	_store(text, result)
	return result


static func _store(text: String, actions: Array) -> void:
	_cache[text] = actions
	_cache_order.append(text)
	while _cache_order.size() > CACHE_LIMIT:
		var oldest: String = _cache_order.pop_front()
		_cache.erase(oldest)
