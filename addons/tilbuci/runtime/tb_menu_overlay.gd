# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciMenuOverlay
extends Control
## Menu contraption (contraptions.json "menus"), mirroring MenuContraption.
##
## The background picture is drawn at its native size and one button picture is
## stacked per option using the Haxe gap maths:
##   gap = (bgHeight - buttonHeight * count) / (count + 1)
##   buttonY = (i + 1) * gap + i * buttonHeight
## A click stores the 1-based option index in the configured integer variable
## and runs the "select" actions; the menu stays on screen until
## contraption.menuhide (or a scene load).

signal option_selected(value: int)

## Colours such as "#000000" or "0x000000" come from contraptions.json.
const DEFAULT_FONT_SIZE := 20
const MIN_GAP := 5.0

var movie: TilBuciMovie
var resolver: Callable = Callable()
## Optional parser for the option labels (TilBuci variables in the text).
var label_parser: Callable = Callable()
var config: Dictionary = {}
var layout_id: String = ""
var font: Font
var font_color: Color = Color.WHITE
var font_size: int = DEFAULT_FONT_SIZE
var background_color: Color = Color(0.0, 0.0, 0.0, 0.0)
var background_texture: Texture2D
var button_texture: Texture2D

var _fill: ColorRect
var _group: Control
var _bg_rect: TextureRect
var _buttons: Array[Control] = []
var _menu_size := Vector2.ZERO
var _logical := Vector2.ZERO
var _placement: String = "center"
var _offset := Vector2.ZERO


func _ready() -> void:
	_ensure_nodes()


## Loads the layout configuration (font, colours and the two pictures).
## Returns false when a required picture is missing, like MenuContraption.ok.
func setup(setup_movie: TilBuciMovie, entry: Dictionary,
		setup_resolver: Callable = Callable(),
		setup_label_parser: Callable = Callable()) -> bool:
	_ensure_nodes()
	hide_menu()
	movie = setup_movie
	resolver = setup_resolver if setup_resolver.is_valid() else Callable()
	label_parser = setup_label_parser if setup_label_parser.is_valid() else Callable()
	config = entry if entry is Dictionary else {}
	layout_id = TilBuciUtil.to_string_safe(config.get("id", ""), "")
	if movie == null or config.is_empty():
		return false
	font = TilBuciFonts.resolve(movie, TilBuciUtil.to_string_safe(config.get("font", "sans"), "sans"))
	font_color = TilBuciUtil.parse_color(config.get("fontcolor", "#FFFFFF"), Color.WHITE)
	font_size = maxi(1, TilBuciUtil.to_int(
			config.get("fontsize", DEFAULT_FONT_SIZE), DEFAULT_FONT_SIZE))
	var bg_color := TilBuciUtil.parse_color(config.get("bgcolor", "#000000"), Color.BLACK)
	var alpha := TilBuciUtil.to_float(config.get("bgalpha", 0.0), 0.0)
	# The editor stores the curtain alpha as 0..1; percentages are tolerated.
	if alpha > 1.0:
		alpha /= 100.0
	background_color = Color(bg_color.r, bg_color.g, bg_color.b, clampf(alpha, 0.0, 1.0))
	background_texture = _load_picture(TilBuciUtil.to_string_safe(config.get("background", ""), ""))
	button_texture = _load_picture(TilBuciUtil.to_string_safe(config.get("buton", ""), ""))
	return background_texture != null and button_texture != null


## Shows the given option labels. Placement follows Contraptions.menuShow.
func show_menu(labels: Array, logical: Vector2, placement: String, px: int, py: int) -> bool:
	_ensure_nodes()
	hide_menu()
	if background_texture == null or button_texture == null or labels.is_empty():
		return false
	var bg_size := background_texture.get_size()
	var button_size := button_texture.get_size()
	if bg_size.x <= 0.0 or bg_size.y <= 0.0 or button_size.x <= 0.0 or button_size.y <= 0.0:
		return false
	var count := labels.size()
	var gap: float = (bg_size.y - button_size.y * float(count)) / float(count + 1)
	if gap < 0.0:
		gap = MIN_GAP
	var left: float = (bg_size.x - button_size.x) * 0.5
	_menu_size = bg_size
	_group.size = bg_size
	_bg_rect.texture = background_texture
	_bg_rect.size = bg_size
	_bg_rect.position = Vector2.ZERO
	for index in count:
		var button := _make_button(index, String(labels[index]), button_size)
		button.position = Vector2(left, (index + 1) * gap + index * button_size.y)
		_group.add_child(button)
		_buttons.append(button)
	_logical = logical
	_placement = placement
	_offset = Vector2(float(px), float(py))
	_fill.color = background_color
	_fill.visible = background_color.a > 0.0
	# With no curtain the overlay has no hit area outside the menu, matching
	# the Haxe overlay (graphics cleared when bgalpha is zero).
	_fill.mouse_filter = Control.MOUSE_FILTER_STOP if _fill.visible else Control.MOUSE_FILTER_IGNORE
	_relayout()
	visible = true
	return true


func hide_menu() -> void:
	_clear_buttons()
	_menu_size = Vector2.ZERO
	visible = false
	if _fill != null:
		_fill.visible = false
		_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Repositions an open menu after an orientation/size change.
func relayout(logical: Vector2) -> void:
	_logical = logical
	_relayout()


func is_open() -> bool:
	return visible and not _buttons.is_empty()


func option_count() -> int:
	return _buttons.size()


## 1-based value stored in the variable when the option is chosen (Haxe button
## value).
func option_value(index: int) -> int:
	return index + 1


func option_label(index: int) -> String:
	if index < 0 or index >= _buttons.size():
		return ""
	for child in _buttons[index].get_children():
		if child is Label:
			return (child as Label).text
	return ""


func option_rect(index: int) -> Rect2:
	if index < 0 or index >= _buttons.size():
		return Rect2()
	var button := _buttons[index]
	return Rect2(_group.position + button.position, button.size)


func menu_size() -> Vector2:
	return _menu_size


func menu_rect() -> Rect2:
	if _menu_size == Vector2.ZERO:
		return Rect2()
	return Rect2(_group.position, _menu_size)


func button_size() -> Vector2:
	return Vector2.ZERO if button_texture == null else button_texture.get_size()


func background_size() -> Vector2:
	return Vector2.ZERO if background_texture == null else background_texture.get_size()


func placement() -> String:
	return _placement


func fill_color() -> Color:
	return background_color


## Index of the option under a stage point (-1 when none).
func option_at(point: Vector2) -> int:
	for index in _buttons.size():
		if option_rect(index).has_point(point):
			return index
	return -1


## Activates an option as if its button was clicked (1-based value in the
## signal, like the Haxe ContraptionButton).
func activate(index: int) -> bool:
	if index < 0 or index >= _buttons.size():
		return false
	option_selected.emit(index + 1)
	return true


func _ensure_nodes() -> void:
	if _fill != null and is_instance_valid(_fill):
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fill = ColorRect.new()
	_fill.name = "MenuFill"
	_fill.color = background_color
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fill)
	_fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_group = Control.new()
	_group.name = "MenuGroup"
	_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_group)
	_bg_rect = TextureRect.new()
	_bg_rect.name = "MenuBackground"
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_group.add_child(_bg_rect)


func _load_picture(file: String) -> Texture2D:
	if movie == null or file.is_empty():
		return null
	var path := movie.media_dir().path_join("picture").path_join(file)
	if resolver.is_valid():
		var resolved = resolver.call(path)
		if resolved is String and not String(resolved).is_empty():
			path = String(resolved)
	var texture := TilBuciMediaLoader.load_texture(path)
	if texture == null:
		TilBuciLog.warning("contraptions", "Menu image unavailable", {"file": file})
	return texture


func _make_button(index: int, label: String, button_size: Vector2) -> Control:
	var button := Control.new()
	button.name = "MenuOption_%d" % index
	button.size = button_size
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.set_meta("tilbuci_menu_index", index)
	button.gui_input.connect(_on_button_input.bind(index))

	var background := TextureRect.new()
	background.texture = button_texture
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_SCALE
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(background)

	var text := Label.new()
	text.text = String(label_parser.call(label)) if label_parser.is_valid() else label
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.clip_text = false
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.add_theme_font_size_override("font_size", font_size)
	text.add_theme_color_override("font_color", font_color)
	if font != null:
		text.add_theme_font_override("font", font)
	text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(text)
	return button


func _on_button_input(event: InputEvent, index: int) -> void:
	if not (event is InputEventMouseButton):
		return
	var button := event as InputEventMouseButton
	if button.button_index == MOUSE_BUTTON_LEFT and button.pressed:
		accept_event()
		option_selected.emit(index + 1)


func _relayout() -> void:
	if _group == null:
		return
	_group.position = _menu_position()


## Placement maths from Contraptions.menuShow (px/py are the action params).
func _menu_position() -> Vector2:
	var size := _menu_size
	var logical := _logical
	if logical.x <= 0.0 or logical.y <= 0.0:
		logical = size
	match _placement:
		"top":
			return Vector2((logical.x - size.x) * 0.5, _offset.y)
		"topleft":
			return Vector2(_offset.x, _offset.y)
		"topright":
			return Vector2(logical.x - size.x - _offset.x, _offset.y)
		"centerleft":
			return Vector2(_offset.x, (logical.y - size.y) * 0.5)
		"centerright":
			return Vector2(logical.x - size.x - _offset.x, (logical.y - size.y) * 0.5)
		"bottom":
			return Vector2((logical.x - size.x) * 0.5, logical.y - size.y - _offset.y)
		"bottomleft":
			return Vector2(_offset.x, logical.y - size.y - _offset.y)
		"bottomright":
			return Vector2(logical.x - size.x - _offset.x, logical.y - size.y - _offset.y)
		"absolute":
			return _offset
		_:
			return (logical - size) * 0.5


func _clear_buttons() -> void:
	for button in _buttons:
		if button != null and is_instance_valid(button):
			button.queue_free()
	_buttons.clear()
