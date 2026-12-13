# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciNoticeOverlay
extends Control
## Non-blocking list of profile notices (refused media, blocked actions).
##
## Drawn above the movie content and interfaces, below the accessibility
## filter. Notices never stop the movie: they only explain what was dropped.

const MAX_NOTICES := 5
const PANEL_WIDTH := 660.0

var _box: VBoxContainer
var _texts: Array[String] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_update_position)
	_ensure_box()


func add_notice(text: String, severity: String = "warning") -> void:
	_ensure_box()
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.04, 0.04, 0.92)
	style.border_width_left = 6
	style.border_color = _severity_color(severity)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(label)
	_box.add_child(panel)
	_texts.append(text)
	while _box.get_child_count() > MAX_NOTICES:
		var oldest := _box.get_child(0)
		_box.remove_child(oldest)
		oldest.queue_free()
		_texts.pop_front()
	_update_position()


func clear() -> void:
	_texts.clear()
	if _box == null:
		return
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()


func notice_count() -> int:
	return _texts.size()


func notice_texts() -> PackedStringArray:
	var result := PackedStringArray()
	for text in _texts:
		result.append(text)
	return result


func has_notice_containing(fragment: String) -> bool:
	if fragment.is_empty():
		return false
	var needle := fragment.to_lower()
	for text in _texts:
		if text.to_lower().contains(needle):
			return true
	return false


func _ensure_box() -> void:
	if _box != null:
		return
	_box = VBoxContainer.new()
	_box.name = "Notices"
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 8)
	add_child(_box)
	_update_position()


func _update_position() -> void:
	if _box == null:
		return
	var right := maxf(0.0, size.x - PANEL_WIDTH - 20.0)
	_box.position = Vector2(right, 16.0)


func _severity_color(severity: String) -> Color:
	match severity:
		"error":
			return Color(0.95, 0.25, 0.25)
		"info":
			return Color(0.35, 0.65, 1.0)
		_:
			return Color(1.0, 0.65, 0.15)
