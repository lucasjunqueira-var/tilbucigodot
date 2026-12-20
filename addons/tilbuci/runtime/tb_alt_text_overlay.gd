# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

extends Control
## Alt text popup for instances with "alttext" in the scene keyframe.
##
## It replaces the native tooltip so the same popup appears for both mouse and
## target hover and can follow movie.json.theme header properties
## (headerFillColor, headerFontSize and headerTextColor).

const DEFAULT_BACKGROUND := Color(0.12, 0.12, 0.12, 0.94)
const DEFAULT_TEXT_COLOR := Color(1.0, 1.0, 1.0, 1.0)
const DEFAULT_FONT_SIZE := 16
const MAX_WIDTH := 480.0
const EDGE_MARGIN := 12.0
const ANCHOR_GAP := 8.0

var _panel: PanelContainer
var _label: Label
var _style: StyleBoxFlat
var _background: Color = DEFAULT_BACKGROUND
var _text_color: Color = DEFAULT_TEXT_COLOR
var _font_size: int = DEFAULT_FONT_SIZE
var _anchor: Control
var _anchor_name: String = ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_nodes()
	if not resized.is_connected(_reposition):
		resized.connect(_reposition)
	if _anchor == null:
		visible = false
		set_process(false)
	else:
		_apply_style()
		_reposition()


func _ensure_nodes() -> void:
	if _panel != null and is_instance_valid(_panel):
		return
	_style = StyleBoxFlat.new()
	_style.corner_radius_top_left = 4
	_style.corner_radius_top_right = 4
	_style.corner_radius_bottom_left = 4
	_style.corner_radius_bottom_right = 4
	_panel = PanelContainer.new()
	_panel.name = "AltTextPopup"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	_panel.add_theme_stylebox_override("panel", _style)
	add_child(_panel)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_panel.add_child(_label)
	_apply_style()


## Reads headerFillColor, headerFontSize and headerTextColor from movie.theme.
func set_theme_json(theme_json: String) -> void:
	_ensure_nodes()
	_background = DEFAULT_BACKGROUND
	_text_color = DEFAULT_TEXT_COLOR
	_font_size = DEFAULT_FONT_SIZE
	var trimmed := theme_json.strip_edges()
	if not trimmed.is_empty():
		var parsed = JSON.parse_string(trimmed)
		if parsed is Dictionary:
			var theme: Dictionary = parsed
			if theme.has("headerFillColor"):
				_background = TilBuciUtil.parse_color(
					theme["headerFillColor"], DEFAULT_BACKGROUND)
				_background.a = 1.0
			if theme.has("headerTextColor"):
				_text_color = TilBuciUtil.parse_color(
					theme["headerTextColor"], DEFAULT_TEXT_COLOR)
				_text_color.a = 1.0
			if theme.has("headerFontSize"):
				_font_size = maxi(1,
					TilBuciUtil.to_int(theme["headerFontSize"], DEFAULT_FONT_SIZE))
	_apply_style()
	if popup_visible():
		_refresh_text_layout()
		_reposition()


func show_for(node: Control) -> void:
	if node == null or not is_instance_valid(node):
		hide_popup()
		return
	_ensure_nodes()
	var value = node.get("alt_text")
	var text := "" if value == null else String(value)
	if text.strip_edges().is_empty():
		hide_popup()
		return
	_anchor = node
	_anchor_name = String(node.get_meta("tilbuci_instance", ""))
	_label.text = text
	_refresh_text_layout()
	_panel.visible = true
	visible = true
	set_process(true)
	_reposition()


func hide_popup() -> void:
	_anchor = null
	_anchor_name = ""
	if _panel != null and is_instance_valid(_panel):
		_panel.visible = false
	visible = false
	set_process(false)


func popup_visible() -> bool:
	return visible and _panel != null and is_instance_valid(_panel) and _panel.visible


func popup_text() -> String:
	return "" if _label == null or not is_instance_valid(_label) else _label.text


func anchor_instance_name() -> String:
	return _anchor_name


func background_color() -> Color:
	return _background


func text_color() -> Color:
	return _text_color


func font_size() -> int:
	return _font_size


func _process(_delta: float) -> void:
	if not visible or _anchor == null or not is_instance_valid(_anchor):
		hide_popup()
		return
	_reposition()


func _apply_style() -> void:
	if _style == null:
		return
	_style.bg_color = _background
	_style.border_color = _background.darkened(0.25)
	_style.border_width_left = 1
	_style.border_width_right = 1
	_style.border_width_top = 1
	_style.border_width_bottom = 1
	var pad_x := maxf(8.0, roundf(float(_font_size) * 0.4))
	var pad_y := maxf(4.0, roundf(float(_font_size) * 0.25))
	_style.content_margin_left = pad_x
	_style.content_margin_right = pad_x
	_style.content_margin_top = pad_y
	_style.content_margin_bottom = pad_y
	if _label != null and is_instance_valid(_label):
		_label.add_theme_font_size_override("font_size", _font_size)
		_label.add_theme_color_override("font_color", _text_color)


func _refresh_text_layout() -> void:
	if _label == null or _panel == null:
		return
	var available := size.x - EDGE_MARGIN * 2.0
	if available <= 0.0:
		available = MAX_WIDTH
	var max_width := clampf(available, 80.0, MAX_WIDTH)
	var font := _label.get_theme_font("font")
	var text_width := 0.0
	if font != null:
		text_width = font.get_string_size(_label.text,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, _font_size).x
	if text_width > max_width:
		_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_label.custom_minimum_size = Vector2(max_width, 0.0)
	else:
		_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		_label.custom_minimum_size = Vector2.ZERO
	_panel.reset_size()


func _reposition() -> void:
	if not visible or _panel == null:
		return
	if _anchor == null or not is_instance_valid(_anchor):
		hide_popup()
		return
	if not _anchor.is_visible_in_tree():
		hide_popup()
		return
	var value = _anchor.get("alt_text")
	var text := "" if value == null else String(value)
	if text.strip_edges().is_empty():
		hide_popup()
		return
	var transform := _anchor.get_global_transform()
	var top_point := transform * Vector2(_anchor.size.x * 0.5, 0.0)
	var bottom_point := transform * Vector2(_anchor.size.x * 0.5, _anchor.size.y)
	var popup_size := _panel.get_combined_minimum_size()
	var x := top_point.x - popup_size.x * 0.5
	var y := top_point.y - popup_size.y - ANCHOR_GAP
	if y < EDGE_MARGIN:
		y = bottom_point.y + ANCHOR_GAP
	# Scene zoom/pan can move the anchor anywhere; keep the popup inside the
	# logical movie screen.
	x = clampf(x, EDGE_MARGIN,
		maxf(EDGE_MARGIN, size.x - popup_size.x - EDGE_MARGIN))
	y = clampf(y, EDGE_MARGIN,
		maxf(EDGE_MARGIN, size.y - popup_size.y - EDGE_MARGIN))
	_panel.position = Vector2(roundf(x), roundf(y))
	_panel.size = popup_size
