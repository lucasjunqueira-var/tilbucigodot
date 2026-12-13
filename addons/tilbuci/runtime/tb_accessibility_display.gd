# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciAccessibilityDisplay
extends ColorRect
## Full-viewport filter overlay used by the accessibility actions.
##
## The filters are approximations of the Haxe shaders (documented as fidelity
## level B): grayscale and contrast are exact enough for reading, while the
## colorblind modes use simplified matrices.

const SHADER := preload("res://addons/tilbuci/shaders/tb_accessibility.gdshader")

const MODES := {
	"none": 0,
	"grayscale": 1,
	"contrast": 2,
	"deuteranopia": 3,
	"protanopia": 4,
	"tritanopia": 5,
	"unfocus": 6,
}

const CYCLE := ["none", "grayscale", "contrast", "deuteranopia", "protanopia", "tritanopia"]

var mode_name: String = "none"
var _material: ShaderMaterial


func _ready() -> void:
	color = Color.WHITE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	material = _material
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply()


func set_mode(new_mode: String) -> bool:
	var normalized := new_mode.to_lower()
	if not MODES.has(normalized):
		TilBuciLog.warning("accessibility", "Unknown filter", {"mode": new_mode})
		return false
	mode_name = normalized
	_apply()
	return true


## Advances to the next filter, returning the new mode name.
func cycle() -> String:
	var index := CYCLE.find(mode_name)
	if index < 0:
		index = 0
	mode_name = CYCLE[(index + 1) % CYCLE.size()]
	_apply()
	return mode_name


func is_active() -> bool:
	return mode_name != "none"


func mode_index() -> int:
	return int(MODES.get(mode_name, 0))


func _apply() -> void:
	visible = mode_name != "none"
	if _material != null:
		_material.set_shader_parameter("mode", mode_index())
