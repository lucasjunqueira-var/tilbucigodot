# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciUtil
extends RefCounted
## Small conversion helpers shared by the model and the script engine.

## Parses TilBuci colour values such as "0xFF9900", "#ff9900" or 8 digits.
static func parse_color(value, fallback: Color = Color.WHITE) -> Color:
	if value is Color:
		return value
	if value is int or value is float:
		var numeric := int(value)
		return Color(
			float((numeric >> 16) & 0xFF) / 255.0,
			float((numeric >> 8) & 0xFF) / 255.0,
			float(numeric & 0xFF) / 255.0
		)
	if not (value is String):
		return fallback
	var text := String(value).strip_edges()
	if text.is_empty():
		return fallback
	if text.begins_with("0x") or text.begins_with("0X"):
		text = text.substr(2)
	elif text.begins_with("#"):
		text = text.substr(1)
	if text.length() >= 1 and text.length() <= 6 and text.is_valid_hex_number():
		# TilBuci/OpenFL store colours shortened: black is "0x0", not
		# "0x000000". Pad on the left before parsing, otherwise the fallback
		# (usually white) would win.
		return Color.html("#" + "0".repeat(6 - text.length()) + text)
	if text.length() == 8:
		# 0xAARRGGBB, the layout used by Flash/OpenFL 32-bit colours.
		var alpha := text.substr(0, 2)
		var rgb := text.substr(2)
		var color := Color.html("#" + rgb)
		color.a = float(("0x" + alpha).hex_to_int()) / 255.0
		return color
	return fallback


static func to_float(value, fallback: float = 0.0) -> float:
	if value is float or value is int:
		return float(value)
	if value is String:
		var text := String(value).strip_edges()
		if text.is_valid_float():
			return text.to_float()
	return fallback


static func to_int(value, fallback: int = 0) -> int:
	if value is int:
		return value
	if value is float:
		return int(round(float(value)))
	if value is String:
		var text := String(value).strip_edges()
		if text.is_valid_int():
			return text.to_int()
		if text.is_valid_float():
			return int(round(text.to_float()))
	return fallback


static func to_bool(value, fallback: bool = false) -> bool:
	if value is bool:
		return value
	if value is int or value is float:
		return float(value) != 0.0
	if value is String:
		var text := String(value).strip_edges().to_lower()
		if text == "true" or text == "1":
			return true
		if text == "false" or text == "0" or text.is_empty():
			return false
	return fallback


static func to_string_safe(value, fallback: String = "") -> String:
	if value == null:
		return fallback
	if value is String:
		return value
	return str(value)


## Accepts either a Dictionary or a JSON object string and returns a Dictionary.
static func to_dictionary(value) -> Dictionary:
	if value is Dictionary:
		return value
	if value is String:
		var text := String(value).strip_edges()
		if text.is_empty():
			return {}
		var parsed = JSON.parse_string(text)
		if parsed is Dictionary:
			return parsed
	return {}


## Accepts either an Array or a JSON array string and returns an Array.
static func to_array(value) -> Array:
	if value is Array:
		return value
	if value is String:
		var text := String(value).strip_edges()
		if text.is_empty():
			return []
		var parsed = JSON.parse_string(text)
		if parsed is Array:
			return parsed
	return []
