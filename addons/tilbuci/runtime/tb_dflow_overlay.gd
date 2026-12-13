# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciDflowOverlay
extends Control
## Decision flow contraption (contraptions.json "dflow").
##
## Mirrors DflowContraption/ContraptionButton from the Haxe player: a list of
## picture buttons (one per scene choice) placed as a group at the configured
## screen position. Clicking an option loads its target scene.

signal option_activated(index: int)

var movie: TilBuciMovie
var resolver: Callable = Callable()
## Optional parser for the option labels (TilBuci variables in the text).
var label_parser: Callable = Callable()
var config: Dictionary = {}
var font: Font
var font_color: Color = Color.WHITE
var font_size: int = 20
var gap: int = 10
var position_mode: String = "center"
var button_texture: Texture2D

var _menu_size := Vector2.ZERO
var _options: Array = []
var _buttons: Array[Control] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(setup_movie: TilBuciMovie, entry: Dictionary,
		setup_resolver: Callable = Callable(),
		setup_label_parser: Callable = Callable()) -> bool:
	movie = setup_movie
	resolver = setup_resolver if setup_resolver.is_valid() else Callable()
	label_parser = setup_label_parser if setup_label_parser.is_valid() else Callable()
	config = entry if entry != null else {}
	_options = []
	visible = false
	_clear_buttons()
	if movie == null or config.is_empty():
		return false
	font = TilBuciFonts.resolve(movie, TilBuciUtil.to_string_safe(config.get("font", "sans"), "sans"))
	font_color = TilBuciUtil.parse_color(config.get("fontcolor", "#FFFFFF"), Color.WHITE)
	font_size = maxi(1, TilBuciUtil.to_int(config.get("fontsize", 20), 20))
	gap = TilBuciUtil.to_int(config.get("gap", 10), 10)
	position_mode = TilBuciUtil.to_string_safe(config.get("position", "center"), "center")
	var button_file := TilBuciUtil.to_string_safe(config.get("buton", ""), "")
	if button_file.is_empty():
		TilBuciLog.warning("contraptions", "Dflow without a button image", {"id": config.get("id", "")})
		return false
	var path := movie.media_dir().path_join("picture").path_join(button_file)
	if resolver.is_valid():
		var resolved = resolver.call(path)
		if resolved is String and not String(resolved).is_empty():
			path = String(resolved)
	button_texture = TilBuciMediaLoader.load_texture(path)
	if button_texture == null:
		TilBuciLog.warning("contraptions", "Dflow image unavailable", {"file": button_file})
		return false
	return true


## Builds one button per [label, target] pair whose two values are non-empty.
func show_options(options: Array, logical: Vector2) -> bool:
	_clear_buttons()
	_options = options if options != null else []
	visible = false
	if button_texture == null:
		return false
	var button_size := button_texture.get_size()
	var used := 0
	for index in _options.size():
		var option = _options[index]
		if not (option is Array) or option.size() < 2:
			continue
		var label := String(option[0])
		var target := String(option[1])
		if label.is_empty() or target.is_empty():
			continue
		var button := _make_button(index, label, button_size)
		button.position = Vector2(0, (gap + button_size.y) * used)
		add_child(button)
		_buttons.append(button)
		used += 1
	if used == 0:
		_menu_size = Vector2.ZERO
		return false
	_menu_size = Vector2(button_size.x, used * button_size.y + gap * (used - 1))
	size = _menu_size
	position = _group_position(logical)
	visible = true
	return true


func hide_options() -> void:
	_clear_buttons()
	_options = []
	_menu_size = Vector2.ZERO
	visible = false


func is_open() -> bool:
	return visible and not _buttons.is_empty()


func option_count() -> int:
	return _buttons.size()


## Label of the visible button at index (visible buttons are 0..n-1).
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
	return Rect2(position + button.position, button.size)


func menu_size() -> Vector2:
	return _menu_size


func button_size() -> Vector2:
	return Vector2.ZERO if button_texture == null else button_texture.get_size()


## Activates an option as if its button was clicked (scene.load target).
func activate(index: int) -> bool:
	if index < 0 or index >= _buttons.size():
		return false
	option_activated.emit(index)
	return true


func _make_button(index: int, label: String, button_size: Vector2) -> Control:
	var button := Control.new()
	button.name = "DflowOption_%d" % index
	button.size = button_size
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.set_meta("tilbuci_dflow_index", index)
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
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			option_activated.emit(index)
			accept_event()


func _group_position(logical: Vector2) -> Vector2:
	var size := _menu_size
	var offset := float(gap)
	match position_mode:
		"top":
			return Vector2((logical.x - size.x) / 2.0, offset)
		"topleft":
			return Vector2(offset, offset)
		"topright":
			return Vector2(logical.x - size.x - offset, offset)
		"centerleft":
			return Vector2(offset, (logical.y - size.y) / 2.0)
		"centerright":
			return Vector2(logical.x - size.x - offset, (logical.y - size.y) / 2.0)
		"bottom":
			return Vector2((logical.x - size.x) / 2.0, logical.y - size.y - offset)
		"bottomleft":
			return Vector2(offset, logical.y - size.y - offset)
		"bottomright":
			return Vector2(logical.x - size.x - offset, logical.y - size.y - offset)
		_:
			return (logical - size) / 2.0


func _clear_buttons() -> void:
	for button in _buttons:
		if button != null and is_instance_valid(button):
			button.queue_free()
	_buttons.clear()
