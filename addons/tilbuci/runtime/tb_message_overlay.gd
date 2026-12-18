# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciMessageOverlay
extends Control
## Message contraption (contraptions.json "messages"), mirroring the Haxe
## MessagesContraption.
##
## The overlay draws a 50% black curtain over the movie and centers the
## configured background picture with the message text and up to three image
## buttons stacked bottom-up. A click stores the zero-based option index in the
## configured integer variable and runs the "select" actions; the movie decides
## when to hide the message with contraption.messagehide.

signal option_selected(index: int)

const DEFAULT_FONT_SIZE := 20
const DEFAULT_GAP := 10.0
const MAX_BUTTONS := 3
const CURTAIN_COLOR := Color(0.0, 0.0, 0.0, 0.5)

var movie: TilBuciMovie
var resolver: Callable = Callable()
## Optional parser for the button labels (TilBuci variables in the text).
var label_parser: Callable = Callable()
var config: Dictionary = {}
var layout_id: String = ""
var font: Font
var font_color: Color = Color.WHITE
var font_size: int = DEFAULT_FONT_SIZE
var gap: float = DEFAULT_GAP
var background_texture: Texture2D
var button_textures: Array[Texture2D] = []

var _curtain: ColorRect
var _panel: Control
var _bg_rect: TextureRect
var _text_label: Label
var _buttons: Array[Control] = []
var _panel_size := Vector2.ZERO
var _logical := Vector2.ZERO


func _ready() -> void:
	_ensure_nodes()


## Loads the layout configuration (font, colours, gap and the images).
## Returns false when the background or any button image is missing, matching
## the async load result of MessagesContraption.ok.
func setup(setup_movie: TilBuciMovie, entry: Dictionary,
		setup_resolver: Callable = Callable(),
		setup_label_parser: Callable = Callable()) -> bool:
	_ensure_nodes()
	hide_message()
	movie = setup_movie
	resolver = setup_resolver if setup_resolver.is_valid() else Callable()
	label_parser = setup_label_parser if setup_label_parser.is_valid() else Callable()
	config = entry if entry is Dictionary else {}
	layout_id = TilBuciUtil.to_string_safe(config.get("id", ""), "")
	if movie == null or config.is_empty():
		return false
	font = TilBuciFonts.resolve(movie,
		TilBuciUtil.to_string_safe(config.get("font", "sans"), "sans"))
	font_color = TilBuciUtil.parse_color(config.get("fontcolor", "#FFFFFF"),
		Color.WHITE)
	font_size = maxi(1, TilBuciUtil.to_int(
		config.get("fontsize", DEFAULT_FONT_SIZE), DEFAULT_FONT_SIZE))
	gap = maxf(0.0, TilBuciUtil.to_float(config.get("gap", DEFAULT_GAP),
		DEFAULT_GAP))
	background_texture = _load_picture(
		TilBuciUtil.to_string_safe(config.get("background", ""), ""))
	var files: Array[String] = []
	for key in ["buton0", "buton1", "buton2"]:
		files.append(TilBuciUtil.to_string_safe(config.get(key, ""), ""))
	if not files[0].is_empty():
		if files[1].is_empty():
			files[1] = files[0]
		if files[2].is_empty():
			files[2] = files[0]
	button_textures.clear()
	var buttons_ok := true
	for file in files:
		var texture := _load_picture(file)
		button_textures.append(texture)
		if texture == null:
			buttons_ok = false
	return background_texture != null and buttons_ok


## Shows the message centered in the movie area with the given options.
## Options beyond the three button images are dropped, like the Haxe
## "while (bts.length > 3) bts.pop()".
func show_message(message_text: String, labels: Array,
		logical: Vector2) -> bool:
	_ensure_nodes()
	hide_message()
	if background_texture == null or button_textures.size() < MAX_BUTTONS:
		return false
	for texture in button_textures:
		if texture == null:
			return false
	var bg_size := background_texture.get_size()
	if bg_size.x <= 0.0 or bg_size.y <= 0.0:
		return false
	var count := mini(labels.size(), MAX_BUTTONS)
	var button_sizes: Array[Vector2] = []
	for index in count:
		button_sizes.append(button_textures[index].get_size())
	_bg_rect.texture = background_texture
	_bg_rect.position = Vector2.ZERO
	_bg_rect.size = bg_size
	_text_label.text = message_text
	_text_label.add_theme_font_size_override("font_size", font_size)
	_text_label.add_theme_color_override("font_color", font_color)
	if font != null:
		_text_label.add_theme_font_override("font", font)
	_text_label.position = Vector2(gap, gap)
	var text_height := bg_size.y - gap * 2.0
	var button_bottom := bg_size.y - gap
	for index in count:
		var button_size := button_sizes[index]
		var button_y := button_bottom - button_size.y
		button_bottom = button_y - gap
		text_height -= gap + button_size.y
		var button := _make_button(index, String(labels[index]),
			button_textures[index], button_size)
		button.position = Vector2((bg_size.x - button_size.x) * 0.5, button_y)
		_panel.add_child(button)
		_buttons.append(button)
	_text_label.size = Vector2(maxf(0.0, bg_size.x - gap * 2.0),
		maxf(0.0, text_height))
	_panel_size = bg_size
	_panel.size = bg_size
	_logical = logical
	_panel.position = Vector2((logical.x - bg_size.x) * 0.5,
		(logical.y - bg_size.y) * 0.5)
	_panel.visible = true
	_curtain.visible = true
	visible = true
	return true


func hide_message() -> void:
	for button in _buttons:
		if button != null and is_instance_valid(button):
			button.queue_free()
	_buttons.clear()
	_panel_size = Vector2.ZERO
	if _text_label != null:
		_text_label.text = ""
	if _bg_rect != null:
		_bg_rect.texture = null
	if _panel != null:
		_panel.visible = false
	if _curtain != null:
		_curtain.visible = false
	visible = false


func relayout(logical: Vector2) -> void:
	_logical = logical
	if _panel == null or _panel_size == Vector2.ZERO:
		return
	_panel.position = Vector2((logical.x - _panel_size.x) * 0.5,
		(logical.y - _panel_size.y) * 0.5)


func is_open() -> bool:
	return visible and _panel != null and _panel.visible


func option_count() -> int:
	return _buttons.size()


func option_control(index: int) -> Control:
	if index < 0 or index >= _buttons.size():
		return null
	return _buttons[index]


func option_label(index: int) -> String:
	var control := option_control(index)
	if control == null:
		return ""
	for child in control.get_children():
		if child is Label:
			return (child as Label).text
	return ""


## Option rectangle in movie logical coordinates (relative to the overlay).
func option_rect(index: int) -> Rect2:
	var control := option_control(index)
	if control == null:
		return Rect2()
	return Rect2(_panel.position + control.position, control.size)


func button_size(index: int) -> Vector2:
	if index < 0 or index >= button_textures.size():
		return Vector2.ZERO
	var texture := button_textures[index]
	return Vector2.ZERO if texture == null else texture.get_size()


func background_size() -> Vector2:
	return Vector2.ZERO if background_texture == null else background_texture.get_size()


func panel_size() -> Vector2:
	return _panel_size


func panel_rect() -> Rect2:
	if _panel == null or _panel_size == Vector2.ZERO:
		return Rect2()
	return Rect2(_panel.position, _panel_size)


func message_text() -> String:
	return _text_label.text if _text_label != null else ""


func text_size() -> Vector2:
	return _text_label.size if _text_label != null else Vector2.ZERO


func curtain() -> ColorRect:
	return _curtain


func gap_size() -> float:
	return gap


func font_px() -> int:
	return font_size


func color() -> Color:
	return font_color


func option_at(point: Vector2) -> int:
	for index in _buttons.size():
		if option_rect(index).has_point(point):
			return index
	return -1


## Activates an option as if its button was clicked.
func activate(index: int) -> bool:
	if index < 0 or index >= _buttons.size():
		return false
	option_selected.emit(index)
	return true


func _ensure_nodes() -> void:
	if _curtain != null and is_instance_valid(_curtain):
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_curtain = ColorRect.new()
	_curtain.name = "MessageCurtain"
	_curtain.color = CURTAIN_COLOR
	_curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	_curtain.visible = false
	add_child(_curtain)
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = Control.new()
	_panel.name = "MessagePanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	add_child(_panel)
	_bg_rect = TextureRect.new()
	_bg_rect.name = "MessageBackground"
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_bg_rect)
	_text_label = Label.new()
	_text_label.name = "MessageText"
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_text_label.clip_text = true
	_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_text_label)


func _load_picture(file: String) -> Texture2D:
	var texture := TilBuciMediaLoader.load_movie_picture(movie, file, resolver)
	if texture == null and movie != null and not file.is_empty():
		TilBuciLog.warning("contraptions", "Message image unavailable", {"file": file})
	return texture


func _make_button(index: int, label: String, texture: Texture2D,
		button_size: Vector2) -> Control:
	var button := Control.new()
	button.name = "MessageOption_%d" % index
	button.size = button_size
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.set_meta("tilbuci_message_index", index)
	button.gui_input.connect(_on_button_input.bind(index))
	var background := TextureRect.new()
	background.texture = texture
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_SCALE
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(background)
	var text := Label.new()
	text.text = String(label_parser.call(label)) if label_parser.is_valid() else label
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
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
		option_selected.emit(index)
