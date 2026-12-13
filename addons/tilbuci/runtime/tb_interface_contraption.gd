# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciInterfaceContraption
extends Control
## Interface contraption: an overlay with pictures, a spritemap and a text.
##
## Elements are placed relative to the interface origin, exactly like the Haxe
## contraption (the interface itself is positioned by contraption.interface).
## Elements with an action name run movie-level actions on click.

signal element_activated(action_name: String)
signal element_hovered(action_name: String, hovered: bool)

var interface_id: String = ""
var movie: TilBuciMovie
var resolver: Callable = Callable()

var _spritemap: TilBuciSpritemapDisplay
var _text: Label
var _text_options: PackedStringArray = PackedStringArray()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(setup_id: String, elements: Array, setup_movie: TilBuciMovie,
		setup_resolver: Callable = Callable()) -> bool:
	interface_id = setup_id
	movie = setup_movie
	resolver = setup_resolver
	for child in get_children():
		child.queue_free()
	_spritemap = null
	_text = null
	_text_options = PackedStringArray()
	if movie == null or elements.is_empty():
		return false

	var background_elements: Array = []
	var picture_elements: Array = []
	var text_element: Dictionary = {}
	for entry in elements:
		if not (entry is Dictionary):
			continue
		var type := TilBuciUtil.to_string_safe(entry.get("type", ""), "")
		if type == "background":
			background_elements.append(entry)
		elif type == "spritemap":
			picture_elements.append(entry)
		elif type == "text":
			text_element = entry
		elif type == "playback":
			TilBuciLog.warning("contraptions",
					"Playback element belongs to the extended profile",
					{"interface": interface_id})
		else:
			picture_elements.append(entry)

	for entry in background_elements:
		# The Haxe contraption adds the background image at the interface
		# origin, ignoring its x/y fields.
		_add_picture(entry, true)
	for entry in picture_elements:
		var type := TilBuciUtil.to_string_safe(entry.get("type", ""), "")
		if type == "spritemap":
			_add_spritemap(entry)
		else:
			_add_picture(entry, false)
	if not text_element.is_empty():
		_add_text(text_element)

	TilBuciLog.info("contraptions", "Interface created", {
		"id": interface_id,
		"elements": get_child_count(),
	})
	return true


func element_count() -> int:
	return get_child_count()


func set_text(value: String) -> bool:
	if _text == null:
		return false
	_text.text = value
	return true


func set_frame(index: int) -> bool:
	if _spritemap == null:
		return false
	_spritemap.set_frame(index)
	return true


func play_map() -> bool:
	if _spritemap == null:
		return false
	_spritemap.play()
	return true


func pause_map() -> bool:
	if _spritemap == null:
		return false
	_spritemap.pause()
	return true


## --- element builders -------------------------------------------------------

func _add_picture(element: Dictionary, at_origin: bool = false) -> Control:
	var file := TilBuciUtil.to_string_safe(element.get("file", ""), "")
	if file.is_empty():
		return null
	var texture := TilBuciMediaLoader.load_texture(_picture_path(file))
	if texture == null:
		return null
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	if at_origin:
		rect.position = Vector2.ZERO
	else:
		rect.position = Vector2(
			TilBuciUtil.to_float(element.get("x", 0), 0.0),
			TilBuciUtil.to_float(element.get("y", 0), 0.0)
		)
	rect.size = texture.get_size()
	rect.rotation_degrees = TilBuciUtil.to_float(element.get("rot", 0), 0.0)
	var alpha := TilBuciUtil.to_float(element.get("alpha", 100), 100.0) / 100.0
	rect.modulate.a = clampf(alpha, 0.0, 1.0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	_apply_action(rect, element)
	return rect


func _add_spritemap(element: Dictionary) -> Control:
	var file := TilBuciUtil.to_string_safe(element.get("file", ""), "")
	if file.is_empty():
		# Empty placeholder written by the editor for unused element types.
		return null
	var options := TilBuciUtil.to_string_safe(element.get("options", ""), "").split(";")
	if options.size() != 2:
		TilBuciLog.warning("contraptions", "Invalid interface spritemap", {"interface": interface_id})
		return null
	var texture := TilBuciMediaLoader.load_texture(_picture_path(file))
	if texture == null:
		return null
	var display := TilBuciSpritemapDisplay.new()
	display.position = Vector2(
		TilBuciUtil.to_float(element.get("x", 0), 0.0),
		TilBuciUtil.to_float(element.get("y", 0), 0.0)
	)
	if not display.setup(texture, TilBuciUtil.to_int(options[0], 1),
			TilBuciUtil.to_int(options[1], 100)):
		return null
	display.size = Vector2(texture.get_width() / float(display.frame_count()), texture.get_height())
	var alpha := TilBuciUtil.to_float(element.get("alpha", 100), 100.0) / 100.0
	display.modulate.a = clampf(alpha, 0.0, 1.0)
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(display)
	_spritemap = display
	_apply_action(display, element)
	return display


func _add_text(element: Dictionary) -> Control:
	var raw_options := TilBuciUtil.to_string_safe(element.get("options", ""), "")
	if raw_options.is_empty():
		# Empty placeholder written by the editor for unused element types.
		return null
	var options := raw_options.split(";")
	if options.size() != 7:
		TilBuciLog.warning("contraptions", "Invalid interface text", {"interface": interface_id})
		return null
	_text_options = options
	_text = Label.new()
	_text.position = Vector2(
		TilBuciUtil.to_float(element.get("x", 0), 0.0),
		TilBuciUtil.to_float(element.get("y", 0), 0.0)
	)
	_text.size = Vector2(TilBuciUtil.to_int(options[0], 100), TilBuciUtil.to_int(options[2], 20) + 12)
	_text.add_theme_font_size_override("font_size", maxi(1, TilBuciUtil.to_int(options[2], 20)))
	_text.add_theme_color_override("font_color", TilBuciUtil.parse_color(options[3], Color.WHITE))
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var variation := FontVariation.new()
	if options[4] == "true":
		variation.variation_embolden = 0.6
	if options[5] == "true":
		variation.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(-0.2, 1.0), Vector2.ZERO)
	_text.add_theme_font_override("font", variation)
	match TilBuciUtil.to_string_safe(options[6], "").to_lower():
		"center":
			_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		"right":
			_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_:
			_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_child(_text)
	return _text


## Returns the action name of the topmost clickable element containing a point
## in interface-local coordinates (used by the target navigation).
func action_at(local_point: Vector2) -> String:
	return action_in_rect(Rect2(local_point, Vector2.ONE))


## Returns the action name of the topmost clickable element intersecting a
## rectangle in interface-local coordinates. The Haxe player uses
## hitTestObject (bounding boxes), not a single point.
func action_in_rect(local_rect: Rect2) -> String:
	var found := ""
	for index in get_child_count():
		var child := get_child(index)
		if not (child is Control):
			continue
		var control := child as Control
		if not control.visible:
			continue
		var action_name := String(control.get_meta("tilbuci_action", ""))
		if action_name.is_empty():
			continue
		if Rect2(control.position, control.size).intersects(local_rect):
			found = action_name
	return found


## Makes an element clickable/hoverable when it declares an action name.
func _apply_action(control: Control, element: Dictionary) -> void:
	var action_name := TilBuciUtil.to_string_safe(element.get("action", ""), "")
	if action_name.is_empty():
		return
	control.set_meta("tilbuci_action", action_name)
	control.mouse_filter = Control.MOUSE_FILTER_STOP
	control.tooltip_text = action_name
	control.gui_input.connect(_on_element_input.bind(action_name))
	control.mouse_entered.connect(_on_element_enter.bind(action_name))
	control.mouse_exited.connect(_on_element_exit.bind(action_name))


func _on_element_input(event: InputEvent, action_name: String) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			element_activated.emit(action_name)


func _on_element_enter(action_name: String) -> void:
	element_hovered.emit(action_name, true)


func _on_element_exit(action_name: String) -> void:
	element_hovered.emit(action_name, false)


func _picture_path(file: String) -> String:
	if movie == null:
		return file
	var path := movie.media_dir().path_join("picture").path_join(file)
	if resolver.is_valid():
		var resolved = resolver.call(path)
		if resolved is String and not String(resolved).is_empty():
			return String(resolved)
	return path
