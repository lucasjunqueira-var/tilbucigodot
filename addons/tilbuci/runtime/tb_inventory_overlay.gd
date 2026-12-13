# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciInventoryOverlay
extends Control
## Inventory contraption (contraptions.json group "inv").
##
## Mirrors com.tilbuci.contraptions.InventoryContraption: a full-screen panel
## with horizontal/vertical background, close bitmap and three rows of four
## item boxes (key row + two consumable rows). Clicking a box whose item has an
## action consumes one unit (when a quantity is shown), plays the configured
## sound and runs the item action.

signal close_requested
signal closed(events: Dictionary)

const ROWS := 3
const BOXES_PER_ROW := 4
const SPRITE_MARGIN := 5.0

var surface
var movie: TilBuciMovie
var narrative: TilBuciNarrative

var definition: Dictionary = {}
var complete_events: Dictionary = {}
var mode: String = "a"
var font_family: String = "sans"
var font_size: int = 20
var font_color: Color = Color.WHITE
var sound_id: String = ""

var _background: TextureRect
var _close_button: TextureButton
var _rows: Array = []
var _horizontal_texture: Texture2D
var _vertical_texture: Texture2D
var _close_texture: Texture2D
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false


## Keeps the movie/narrative references current without rebuilding the nodes;
## the overlay is created by the surface before any movie is loaded.
func setup(surface_ref, movie_ref: TilBuciMovie, narrative_ref: TilBuciNarrative) -> void:
	surface = surface_ref
	movie = movie_ref
	narrative = narrative_ref
	if _background == null:
		_build()


func is_open() -> bool:
	return visible


## Opens the panel for a contraption entry. `events` is the action object that
## ran inventory.show; its "complete" list runs when the inventory closes.
func open(entry: Dictionary, events: Dictionary = {}) -> bool:
	reset()
	if surface == null or movie == null or narrative == null:
		return false
	if not (entry is Dictionary) or entry.is_empty():
		TilBuciLog.warning("narrative", "Inventory without a configured contraption")
		return false
	definition = entry
	complete_events = events if events is Dictionary else {}
	mode = TilBuciUtil.to_string_safe(entry.get("mode", "a"), "a")
	if mode.is_empty():
		mode = "a"
	font_family = TilBuciUtil.to_string_safe(entry.get("font", "sans"), "sans")
	font_size = maxi(1, TilBuciUtil.to_int(entry.get("fontsize", 20), 20))
	font_color = TilBuciUtil.parse_color(entry.get("fontcolor", "0xFFFFFF"), Color.WHITE)
	sound_id = TilBuciUtil.to_string_safe(entry.get("sound", ""), "")
	_font = TilBuciFonts.resolve(movie, font_family)
	_horizontal_texture = _load_picture(TilBuciUtil.to_string_safe(entry.get("horizontal", ""), ""))
	_vertical_texture = _load_picture(TilBuciUtil.to_string_safe(entry.get("vertical", ""), ""))
	_close_texture = _load_picture(TilBuciUtil.to_string_safe(entry.get("close", ""), ""))
	if _horizontal_texture == null and _vertical_texture == null:
		TilBuciLog.warning("narrative", "Inventory without a background image",
				{"id": entry.get("id", "")})
		return false
	visible = true
	_refresh()
	return true


## Closes the panel and runs the "complete" events from inventory.show.
func close() -> bool:
	if not visible:
		return false
	visible = false
	var events := complete_events
	complete_events = {}
	closed.emit(events)
	if surface != null and surface.engine != null and not events.is_empty():
		surface.engine.run_event(events, "complete")
	return true


func reset() -> void:
	visible = false
	definition = {}
	complete_events = {}
	_horizontal_texture = null
	_vertical_texture = null
	_close_texture = null
	_font = null


## --- layout -----------------------------------------------------------------

func _build() -> void:
	for child in get_children():
		child.queue_free()
	_rows.clear()
	_background = TextureRect.new()
	_background.name = "InventoryBackground"
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(_background)

	for row_index in ROWS:
		var row := Control.new()
		row.name = "InventoryRow%d" % row_index
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(row)
		var boxes: Array = []
		var labels: Array = []
		for box_index in BOXES_PER_ROW:
			var box := TextureButton.new()
			box.name = "Box%d_%d" % [row_index, box_index]
			box.ignore_texture_size = true
			box.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
			box.mouse_filter = Control.MOUSE_FILTER_STOP
			box.visible = false
			box.pressed.connect(_on_box_pressed.bind(row_index, box_index))
			row.add_child(box)
			boxes.append(box)
			var label := Label.new()
			label.name = "Amount%d_%d" % [row_index, box_index]
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.visible = false
			row.add_child(label)
			labels.append(label)
		_rows.append({"control": row, "boxes": boxes, "labels": labels, "items": []})

	_close_button = TextureButton.new()
	_close_button.name = "InventoryClose"
	_close_button.ignore_texture_size = true
	_close_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_close_button.pressed.connect(_on_close_pressed)
	add_child(_close_button)


func _refresh() -> void:
	if surface == null or narrative == null or _rows.is_empty():
		return
	_close_button.texture_normal = _close_texture
	_close_button.visible = _close_texture != null
	_apply_fonts()
	_fill_rows()
	_layout_rows()


func _apply_fonts() -> void:
	for row in _rows:
		for label in row["labels"]:
			_style_label(label)


func _style_label(label: Label) -> void:
	if _font != null:
		label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", font_color)


func _fill_rows() -> void:
	for row in _rows:
		row["items"] = []
		for i in BOXES_PER_ROW:
			var box: TextureButton = row["boxes"][i]
			box.texture_normal = null
			box.visible = false
			box.tooltip_text = ""
			var label: Label = row["labels"][i]
			label.text = ""
			label.visible = false
	if narrative == null:
		return
	# Row 0: key items (no quantities).
	var key_row: Dictionary = _rows[0]
	for i in mini(narrative.key_items.size(), BOXES_PER_ROW):
		var item_id := String(narrative.key_items[i])
		key_row["items"].append(item_id)
		_set_box(0, i, item_id, 0)
	# Rows 1 and 2: consumables split 4 + 4 with amounts.
	for i in narrative.cons_names.size():
		var row_index := 1 + (i / BOXES_PER_ROW)
		if row_index >= ROWS:
			break
		var box_index := i % BOXES_PER_ROW
		var item_id := String(narrative.cons_names[i])
		_rows[row_index]["items"].append(item_id)
		_set_box(row_index, box_index, item_id, int(narrative.cons_amounts[i]))


func _set_box(row_index: int, box_index: int, item_id: String, amount: int) -> void:
	var row: Dictionary = _rows[row_index]
	var box: TextureButton = row["boxes"][box_index]
	var label: Label = row["labels"][box_index]
	var texture := _load_item_texture(item_id)
	if texture == null:
		return
	box.texture_normal = texture
	box.visible = true
	box.tooltip_text = item_id
	if amount != 0:
		label.text = str(amount)
		label.visible = true


func _layout_rows() -> void:
	var orientation: String = surface.orientation() if surface != null else "horizontal"
	var logical: Vector2i = surface.logical_size() if surface != null else Vector2i(1920, 1080)
	var horizontal: bool = orientation != "vertical"
	_background.texture = _horizontal_texture if horizontal else _vertical_texture
	if _background.texture == null:
		_background.texture = _vertical_texture if horizontal else _horizontal_texture
	var bg_size := Vector2(logical)
	_background.position = Vector2.ZERO
	_background.size = bg_size
	_background.visible = _background.texture != null
	var close_size := _close_size()
	_close_button.position = Vector2(bg_size.x - close_size.x, 0.0)
	_close_button.size = close_size
	var areax := bg_size.x - (2.0 * close_size.x)
	var areay := bg_size.y - (2.0 * close_size.y)
	var rowref := (areay if horizontal else areax) / 5.0
	for row_index in _rows.size():
		var row: Dictionary = _rows[row_index]
		var control: Control = row["control"]
		control.visible = false
		control.size = Vector2(areax, areay)
		var origin := Vector2.ZERO
		if mode == "k":
			if row_index != 0:
				continue
			if horizontal:
				origin = Vector2(close_size.x, close_size.y + rowref * 2.0)
			else:
				origin = Vector2(close_size.x + rowref * 2.0, close_size.y)
		elif mode == "c":
			if row_index == 0:
				continue
			var offset := rowref if row_index == 1 else rowref * 3.0
			origin = Vector2(close_size.x, close_size.y + offset) if horizontal \
				else Vector2(close_size.x + offset, close_size.y)
		else:
			if horizontal:
				origin = Vector2(close_size.x, close_size.y + row_index * rowref * 2.0)
			else:
				origin = Vector2(close_size.x + row_index * rowref * 2.0, close_size.y)
		control.position = origin
		control.visible = true
		_draw_row(row, horizontal, areax if horizontal else areay, rowref)


func _draw_row(row: Dictionary, horizontal: bool, size: float, icon_size: float) -> void:
	var spacer := size / 9.0
	for i in BOXES_PER_ROW:
		var box: TextureButton = row["boxes"][i]
		var label: Label = row["labels"][i]
		box.size = Vector2(icon_size, icon_size)
		if horizontal:
			box.position = Vector2(spacer + i * 2.0 * spacer, 0.0)
		else:
			box.position = Vector2(0.0, spacer + i * 2.0 * spacer)
		label.size = Vector2(icon_size, font_size + 6.0)
		label.position = box.position + Vector2(0.0, icon_size + SPRITE_MARGIN)
		label.visible = box.visible and not label.text.is_empty()


func _close_size() -> Vector2:
	if _close_texture == null:
		return Vector2.ZERO
	return _close_texture.get_size()


## --- interaction ------------------------------------------------------------

func _on_close_pressed() -> void:
	close_requested.emit()


func _on_box_pressed(row_index: int, box_index: int) -> void:
	activate_box(row_index, box_index)


## Runs the same logic as a click on an item box. Returns true when the click
## activated an item action (even if the action list itself fails).
func activate_box(row_index: int, box_index: int) -> bool:
	if not visible or narrative == null:
		return false
	if row_index < 0 or row_index >= _rows.size():
		return false
	var row: Dictionary = _rows[row_index]
	var items: Array = row["items"]
	if box_index < 0 or box_index >= items.size():
		return false
	var item_id := String(items[box_index])
	if not narrative.has_item(item_id):
		return false
	var action := narrative.item_action(item_id)
	if action.strip_edges().is_empty():
		return false
	var label: Label = row["labels"][box_index]
	if not label.text.is_empty():
		narrative.consume_item(item_id)
		_refresh()
	if surface != null and not sound_id.is_empty():
		surface.sound_play(sound_id)
	if surface != null and surface.engine != null:
		surface.engine.run_script(action)
	return true


## --- inspection helpers (tests) --------------------------------------------

func box_item(row_index: int, box_index: int) -> String:
	if row_index < 0 or row_index >= _rows.size():
		return ""
	var items: Array = _rows[row_index]["items"]
	if box_index < 0 or box_index >= items.size():
		return ""
	return String(items[box_index])


func box_amount(row_index: int, box_index: int) -> String:
	if row_index < 0 or row_index >= _rows.size():
		return ""
	var labels: Array = _rows[row_index]["labels"]
	if box_index < 0 or box_index >= labels.size():
		return ""
	return (labels[box_index] as Label).text


func box_visible(row_index: int, box_index: int) -> bool:
	if row_index < 0 or row_index >= _rows.size():
		return false
	var boxes: Array = _rows[row_index]["boxes"]
	if box_index < 0 or box_index >= boxes.size():
		return false
	return (boxes[box_index] as TextureButton).visible


func row_position(row_index: int) -> Vector2:
	if row_index < 0 or row_index >= _rows.size():
		return Vector2.ZERO
	return (_rows[row_index]["control"] as Control).position


func background_size() -> Vector2:
	return Vector2.ZERO if _background == null else _background.size


func close_position() -> Vector2:
	return Vector2.ZERO if _close_button == null else _close_button.position


## --- media ------------------------------------------------------------------

func _load_item_texture(item_id: String) -> Texture2D:
	return _load_picture(narrative.item_graphic(item_id))


func _load_picture(file: String) -> Texture2D:
	if movie == null or file.is_empty():
		return null
	var path := TilBuciNarrative.picture_path(movie, file)
	if surface != null and surface.engine != null:
		var resolved = surface.engine.resolve_media_path(path)
		if resolved is String and not String(resolved).is_empty():
			path = String(resolved)
	return TilBuciMediaLoader.load_texture(path)
