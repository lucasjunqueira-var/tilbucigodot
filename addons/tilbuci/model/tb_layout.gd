# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciLayout
extends RefCounted
## Instance layout for one orientation ("horizontal" or "vertical" block).
##
## Values map 1:1 to the properties documented in modelos/tbmodels/movie.md.
## Coordinates are the top-left corner in movie pixels (the original player
## animates Sprite.x/y), so no anchoring is applied here.

var order: int = 0
var x: float = 0.0
var y: float = 0.0
var alpha: float = 1.0
var width: float = 100.0
var height: float = 100.0
var rotation: float = 0.0
var visible: bool = true
var color: Color = Color.WHITE
var color_alpha: float = 0.0
var volume: float = 1.0
var pan: float = 0.0
var blur: String = ""
var drop_shadow: String = ""
var glow: String = ""
var blend: String = "normal"
var text_font: String = "sans"
var text_size: int = 20
var text_color: Color = Color.WHITE
var text_bold: bool = false
var text_italic: bool = false
var text_leading: float = 10.0
var text_spacing: float = 0.0
var text_background: String = ""
var text_align: String = "left"


static func from_dict(data) -> TilBuciLayout:
	var layout := TilBuciLayout.new()
	if not (data is Dictionary):
		return layout
	layout.order = TilBuciUtil.to_int(data.get("order", 0), 0)
	layout.x = TilBuciUtil.to_float(data.get("x", 0.0), 0.0)
	layout.y = TilBuciUtil.to_float(data.get("y", 0.0), 0.0)
	layout.alpha = clampf(TilBuciUtil.to_float(data.get("alpha", 1.0), 1.0), 0.0, 1.0)
	layout.width = TilBuciUtil.to_float(data.get("width", 100.0), 100.0)
	layout.height = TilBuciUtil.to_float(data.get("height", 100.0), 100.0)
	layout.rotation = TilBuciUtil.to_float(data.get("rotation", 0.0), 0.0)
	layout.visible = TilBuciUtil.to_bool(data.get("visible", true), true)
	layout.color = TilBuciUtil.parse_color(data.get("color", "0xFFFFFF"), Color.WHITE)
	layout.color_alpha = clampf(TilBuciUtil.to_float(data.get("colorAlpha", 0.0), 0.0), 0.0, 1.0)
	layout.volume = clampf(TilBuciUtil.to_float(data.get("volume", 1.0), 1.0), 0.0, 1.0)
	layout.pan = clampf(TilBuciUtil.to_float(data.get("pan", 0.0), 0.0), -1.0, 1.0)
	layout.blur = TilBuciUtil.to_string_safe(data.get("blur", ""), "")
	layout.drop_shadow = TilBuciUtil.to_string_safe(data.get("dropshadow", ""), "")
	layout.glow = TilBuciUtil.to_string_safe(data.get("glow", ""), "")
	layout.blend = TilBuciUtil.to_string_safe(data.get("blend", "normal"), "normal")
	layout.text_font = TilBuciUtil.to_string_safe(data.get("textFont", "sans"), "sans")
	layout.text_size = TilBuciUtil.to_int(data.get("textSize", 20), 20)
	layout.text_color = TilBuciUtil.parse_color(data.get("textColor", "0xFFFFFF"), Color.WHITE)
	layout.text_bold = TilBuciUtil.to_bool(data.get("textBold", false), false)
	layout.text_italic = TilBuciUtil.to_bool(data.get("textItalic", false), false)
	layout.text_leading = TilBuciUtil.to_float(data.get("textLeading", 10.0), 10.0)
	layout.text_spacing = TilBuciUtil.to_float(data.get("textSpacing", 0.0), 0.0)
	layout.text_background = TilBuciUtil.to_string_safe(data.get("textBackground", ""), "")
	layout.text_align = TilBuciUtil.to_string_safe(data.get("textAlign", "left"), "left")
	return layout


## Deep copy used whenever a layout is mutated at runtime, so the keyframe
## definition keeps its original values for clear* actions.
func copy() -> TilBuciLayout:
	var other := TilBuciLayout.new()
	other.order = order
	other.x = x
	other.y = y
	other.alpha = alpha
	other.width = width
	other.height = height
	other.rotation = rotation
	other.visible = visible
	other.color = color
	other.color_alpha = color_alpha
	other.volume = volume
	other.pan = pan
	other.blur = blur
	other.drop_shadow = drop_shadow
	other.glow = glow
	other.blend = blend
	other.text_font = text_font
	other.text_size = text_size
	other.text_color = text_color
	other.text_bold = text_bold
	other.text_italic = text_italic
	other.text_leading = text_leading
	other.text_spacing = text_spacing
	other.text_background = text_background
	other.text_align = text_align
	return other


func to_dictionary() -> Dictionary:
	return {
		"order": order,
		"x": x,
		"y": y,
		"alpha": alpha,
		"width": width,
		"height": height,
		"rotation": rotation,
		"visible": visible,
		"color": color.to_html(false),
		"colorAlpha": color_alpha,
		"volume": volume,
		"pan": pan,
		"blur": blur,
		"dropshadow": drop_shadow,
		"glow": glow,
		"blend": blend,
		"textFont": text_font,
		"textSize": text_size,
		"textColor": text_color.to_html(false),
		"textBold": text_bold,
		"textItalic": text_italic,
		"textLeading": text_leading,
		"textSpacing": text_spacing,
		"textBackground": text_background,
		"textAlign": text_align,
	}
