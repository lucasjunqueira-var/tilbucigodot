# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciScreen
extends RefCounted
## Logical screen description of a movie (movie.json "screen" object).

const TYPE_BOTH := "both"
const TYPE_LANDSCAPE := "landscape"
const TYPE_PORTRAIT := "portrait"

const DEFAULT_BIG := 1920
const DEFAULT_SMALL := 1080

var big: int = DEFAULT_BIG
var small: int = DEFAULT_SMALL
var type: String = TYPE_BOTH
var bgcolor: Color = Color.BLACK


static func from_dict(data) -> TilBuciScreen:
	var screen := TilBuciScreen.new()
	if not (data is Dictionary):
		return screen
	screen.big = maxi(1, TilBuciUtil.to_int(data.get("big", DEFAULT_BIG), DEFAULT_BIG))
	screen.small = maxi(1, TilBuciUtil.to_int(data.get("small", DEFAULT_SMALL), DEFAULT_SMALL))
	screen.type = TilBuciUtil.to_string_safe(data.get("type", TYPE_BOTH), TYPE_BOTH)
	screen.bgcolor = TilBuciUtil.parse_color(data.get("bgcolor", "0x000000"), Color.BLACK)
	return screen


func is_landscape_only() -> bool:
	return type == TYPE_LANDSCAPE


func is_portrait_only() -> bool:
	return type == TYPE_PORTRAIT


func is_square() -> bool:
	return big == small


## orientation is "horizontal" or "vertical".
func logical_size(orientation: String = "horizontal") -> Vector2i:
	if is_landscape_only():
		return Vector2i(big, small)
	if is_portrait_only():
		return Vector2i(small, big)
	if orientation == "vertical" and not is_square():
		return Vector2i(small, big)
	return Vector2i(big, small)


func allows_orientation(orientation: String) -> bool:
	if is_landscape_only():
		return orientation != "vertical"
	if is_portrait_only():
		return orientation == "vertical"
	return true
