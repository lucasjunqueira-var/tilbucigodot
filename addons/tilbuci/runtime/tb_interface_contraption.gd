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
var surface

var _spritemap: TilBuciSpritemapDisplay
var _text: Label
var _text_options: PackedStringArray = PackedStringArray()
var _playback_enabled := false
var _playback_use_progress := false
var _playback_play: Control
var _playback_pause: Control
var _playback_progress: TextureProgressBar
var _playback_instance: TilBuciInstanceNode
var _playback_scene := false
var _playback_timer: Timer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _exit_tree() -> void:
	_stop_playback_timer()


func setup(setup_id: String, elements: Array, setup_movie: TilBuciMovie,
		setup_resolver: Callable = Callable(), setup_surface = null) -> bool:
	interface_id = setup_id
	movie = setup_movie
	resolver = setup_resolver
	surface = setup_surface
	_stop_playback_timer()
	_playback_enabled = false
	_playback_use_progress = false
	_playback_play = null
	_playback_pause = null
	_playback_progress = null
	_playback_instance = null
	_playback_scene = false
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
	var playback_element: Dictionary = {}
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
			playback_element = entry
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
	if not playback_element.is_empty():
		_build_playback(playback_element)
	if not text_element.is_empty():
		_add_text(text_element)
	if _playback_progress != null:
		add_child(_playback_progress)

	TilBuciLog.info("contraptions", "Interface created", {
		"id": interface_id,
		"elements": get_child_count(),
	})
	return true


func element_count() -> int:
	var count := 0
	for child in get_children():
		if child is Control:
			count += 1
	return count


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


## --- playback controls ------------------------------------------------------

## Stops the playback link and timer (called when the interface is hidden).
func stop_playback() -> void:
	_playback_instance = null
	_playback_scene = false
	_stop_playback_timer()


## Connects the playback buttons/progress to an instance (video/audio/timed
## asset), mirroring InterfaceContraption.connectInstance.
func connect_instance(instance_name: String) -> bool:
	_stop_playback_timer()
	_playback_instance = null
	_playback_scene = false
	_hide_playback_controls()
	if not _playback_enabled:
		return false
	if surface == null or not surface.has_method("instance_node"):
		return false
	var node = surface.instance_node(instance_name)
	if node == null or not (node is TilBuciInstanceNode):
		return false
	_playback_instance = node as TilBuciInstanceNode
	_check_playback()
	_start_playback_timer()
	return true


## Connects the playback buttons/progress to the scene playback.
func connect_scene() -> bool:
	_stop_playback_timer()
	_playback_instance = null
	if not _playback_enabled:
		return false
	_playback_scene = true
	_start_playback_timer()
	_check_playback()
	return true


func playback_enabled() -> bool:
	return _playback_enabled


func playback_play_button() -> Control:
	return _playback_play


func playback_pause_button() -> Control:
	return _playback_pause


func playback_progress_bar() -> TextureProgressBar:
	return _playback_progress


func playback_instance_connected() -> bool:
	return _playback_instance != null


func playback_scene_connected() -> bool:
	return _playback_scene


## Handles the play/pause image buttons (mouse click or target activation).
func handle_playback_action(action: String) -> bool:
	match action:
		"play":
			if _playback_instance != null:
				_playback_instance.play_media()
			elif _playback_scene and surface != null:
				surface.play()
			_set_playback_buttons(true)
			return true
		"pause":
			if _playback_instance != null:
				_playback_instance.pause_media()
			elif _playback_scene and surface != null:
				surface.pause()
			_set_playback_buttons(false)
			return true
	return false


func _build_playback(element: Dictionary) -> void:
	var file_text := TilBuciUtil.to_string_safe(element.get("file", ""), "")
	var options_text := TilBuciUtil.to_string_safe(element.get("options", ""), "")
	if file_text.is_empty() or options_text.is_empty():
		return
	var parsed_file = JSON.parse_string(file_text)
	var parsed_options = JSON.parse_string(options_text)
	var file_data: Dictionary = parsed_file if parsed_file is Dictionary else {}
	var options_data: Dictionary = (
		parsed_options if parsed_options is Dictionary else {})
	var play_file := TilBuciUtil.to_string_safe(file_data.get("play", ""), "")
	var pause_file := TilBuciUtil.to_string_safe(file_data.get("pause", ""), "")
	if play_file.is_empty() or pause_file.is_empty():
		return
	var play_texture := TilBuciMediaLoader.load_movie_picture(
		movie, play_file, resolver)
	var pause_texture := TilBuciMediaLoader.load_movie_picture(
		movie, pause_file, resolver)
	if play_texture == null or pause_texture == null:
		TilBuciLog.warning("contraptions",
				"Playback interface images unavailable",
				{"interface": interface_id})
		return
	var button_pos := Vector2(
		TilBuciUtil.to_int(options_data.get("btx", 0), 0),
		TilBuciUtil.to_int(options_data.get("bty", 0), 0))
	_playback_play = _make_playback_button(play_texture, "play", button_pos)
	_playback_pause = _make_playback_button(pause_texture, "pause", button_pos)
	_playback_pause.visible = false
	add_child(_playback_play)
	add_child(_playback_pause)
	_playback_enabled = true
	var progress_file := TilBuciUtil.to_string_safe(
		file_data.get("progress", ""), "")
	if progress_file.is_empty():
		return
	var progress_texture := TilBuciMediaLoader.load_movie_picture(
		movie, progress_file, resolver)
	if progress_texture == null:
		return
	var progress := TextureProgressBar.new()
	progress.name = "PlaybackProgress"
	progress.texture_progress = progress_texture
	progress.fill_mode = TextureProgressBar.FILL_LEFT_TO_RIGHT
	progress.nine_patch_stretch = false
	progress.min_value = 0.0
	progress.max_value = 1.0
	progress.step = 0.0
	progress.value = 0.0
	progress.position = Vector2(
		TilBuciUtil.to_int(options_data.get("prx", 0), 0),
		TilBuciUtil.to_int(options_data.get("pry", 0), 0))
	progress.size = progress_texture.get_size()
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.visible = false
	_playback_progress = progress
	_playback_use_progress = true


func _make_playback_button(texture: Texture2D, kind: String,
		pos: Vector2) -> Control:
	var rect := TextureRect.new()
	rect.name = "Playback_" + kind
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.position = pos
	rect.size = texture.get_size()
	rect.mouse_filter = Control.MOUSE_FILTER_STOP
	rect.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	rect.set_meta("tilbuci_playback", kind)
	rect.set_meta("tilbuci_action", _playback_marker(kind))
	rect.gui_input.connect(_on_playback_input.bind(kind))
	return rect


func _playback_marker(kind: String) -> String:
	return "@playback:%s:%s" % [interface_id, kind]


func _on_playback_input(event: InputEvent, kind: String) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			handle_playback_action(kind)


func _start_playback_timer() -> void:
	_stop_playback_timer()
	if not is_inside_tree():
		return
	_playback_timer = Timer.new()
	_playback_timer.name = "PlaybackTimer"
	_playback_timer.wait_time = 1.0
	_playback_timer.one_shot = false
	_playback_timer.timeout.connect(_update_playback)
	add_child(_playback_timer)
	_playback_timer.start()


func _stop_playback_timer() -> void:
	if _playback_timer != null and is_instance_valid(_playback_timer):
		_playback_timer.stop()
		_playback_timer.queue_free()
	_playback_timer = null


func _hide_playback_controls() -> void:
	if _playback_progress != null:
		_playback_progress.visible = false
	if _playback_play != null:
		_playback_play.visible = false
	if _playback_pause != null:
		_playback_pause.visible = false


func _set_playback_buttons(playing: bool) -> void:
	if _playback_play != null:
		_playback_play.visible = not playing
	if _playback_pause != null:
		_playback_pause.visible = playing


func _check_playback() -> void:
	if _playback_instance != null:
		_set_playback_buttons(_playback_instance.is_media_playing())
	elif _playback_scene:
		_set_playback_buttons(surface != null and surface.playing)


func _update_playback() -> void:
	if _playback_use_progress and _playback_progress != null:
		if _playback_instance != null:
			if _playback_instance.is_media_playing():
				_playback_progress.value = _instance_progress()
				_playback_progress.visible = true
		elif _playback_scene:
			_playback_progress.value = _scene_progress()
			_playback_progress.visible = true
		else:
			_playback_progress.visible = false
	elif _playback_progress != null:
		_playback_progress.visible = false
	_check_playback()


func _instance_progress() -> float:
	if _playback_instance == null:
		return 0.0
	var total := _playback_instance.media_total_time()
	if total <= 0.0:
		return 0.0
	return clampf(_playback_instance.media_time() / total, 0.0, 1.0)


func _scene_progress() -> float:
	if surface == null or surface.scene == null:
		return 0.0
	var count: int = surface.scene.keyframe_count()
	if count <= 0:
		return 0.0
	return clampf(float(surface.current_keyframe) / float(count), 0.0, 1.0)


## --- element builders -------------------------------------------------------

func _add_picture(element: Dictionary, at_origin: bool = false) -> Control:
	var file := TilBuciUtil.to_string_safe(element.get("file", ""), "")
	if file.is_empty():
		return null
	var texture := TilBuciMediaLoader.load_movie_picture(movie, file, resolver)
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
	var texture := TilBuciMediaLoader.load_movie_picture(movie, file, resolver)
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


