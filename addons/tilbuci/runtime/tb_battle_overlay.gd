# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciBattleOverlay
extends Control
## Card battle contraption (contraptions.json group "bs").
##
## Mirrors com.tilbuci.contraptions.BattleContraption: the player picks one of
## the card attributes, the opponent value is revealed, both roll the random
## modifier and the round winner advances the other side's card list. When a
## side runs out of cards the battle closes and runs the win/loose events
## declared by battle.show.

signal close_requested
signal finished(won: bool)

const MAX_ATTRIBUTES := 5
const MAX_VISIBLE_CARDS := 5

var surface
var movie: TilBuciMovie
var narrative: TilBuciNarrative

var definition: Dictionary = {}
var font_family: String = "sans"
var font_size: int = 20
var font_color: Color = Color.WHITE
var attributes: Array = []
## Delay between picking an attribute, revealing the opponent value and the
## round result (Haxe uses two 500 ms timers).
var resolve_delay: float = 0.5

var _background: TextureRect
var _close_button: TextureButton
var _player: Dictionary = {}
var _opponent: Dictionary = {}
var _player_strip: Control
var _opponent_strip: Control
var _player_strip_slots: Array = []
var _opponent_strip_slots: Array = []

var _horizontal_texture: Texture2D
var _vertical_texture: Texture2D
var _close_texture: Texture2D
var _card_texture: Texture2D
var _attr_texture: Texture2D
var _font: Font
var _background_texture: Texture2D

var _player_cards: Array = []
var _opponent_cards: Array = []
var _player_data: Dictionary = {}
var _opponent_data: Dictionary = {}
var _win_events: Array = []
var _loose_events: Array = []
var _comparing: bool = false
var _won: bool = false
var _last_won: bool = false
var _active: bool = false
var _timer: Timer
## Running card effects (SpriteStatic.shake/quickJump in the Haxe player):
## shake entries hold the original position, jump tweens are kept for cleanup.
var _shake_entries: Dictionary = {}
var _card_tweens: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	# Only the shake effect needs per-frame work; it is enabled on demand.
	set_process(false)


## Keeps the movie/narrative references current without rebuilding the nodes;
## the overlay is created by the surface before any movie is loaded.
func setup(surface_ref, movie_ref: TilBuciMovie, narrative_ref: TilBuciNarrative) -> void:
	surface = surface_ref
	movie = movie_ref
	narrative = narrative_ref
	if _background == null:
		_build()


func is_open() -> bool:
	return visible and _active


func won() -> bool:
	return _last_won


## Opens the battle. `player_cards`/`opponent_cards` are the ids declared by
## battle.show; the events arrays hold the parsed "win"/"loose" action lists.
func open(entry: Dictionary, player_cards: Array, opponent_cards: Array,
		win_events: Array = [], loose_events: Array = []) -> bool:
	# Do not call reset(): it would erase the attributes configured by
	# battle.setattribute/setopponent before battle.show (Haxe keeps them).
	_cancel_timer()
	_cancel_card_effects()
	_active = false
	_comparing = false
	if surface == null or movie == null or narrative == null:
		return false
	if not (entry is Dictionary) or entry.is_empty():
		TilBuciLog.warning("narrative", "Battle without a configured contraption")
		return false
	if player_cards.is_empty() or opponent_cards.is_empty():
		TilBuciLog.warning("narrative", "Battle.show without cards", {
			"player": player_cards.size(), "opponent": opponent_cards.size(),
		})
		return false
	definition = entry
	font_family = TilBuciUtil.to_string_safe(entry.get("font", "sans"), "sans")
	font_size = maxi(1, TilBuciUtil.to_int(entry.get("fontsize", 20), 20))
	font_color = TilBuciUtil.parse_color(entry.get("fontcolor", "0xFFFFFF"), Color.WHITE)
	attributes = TilBuciUtil.to_array(entry.get("attributes", []))
	_font = TilBuciFonts.resolve(movie, font_family)
	_horizontal_texture = _load_picture(TilBuciUtil.to_string_safe(entry.get("horizontal", ""), ""))
	_vertical_texture = _load_picture(TilBuciUtil.to_string_safe(entry.get("vertical", ""), ""))
	_close_texture = _load_picture(TilBuciUtil.to_string_safe(entry.get("close", ""), ""))
	_card_texture = _load_picture(TilBuciUtil.to_string_safe(entry.get("card", ""), ""))
	_attr_texture = _load_picture(TilBuciUtil.to_string_safe(entry.get("attrbg", ""), ""))
	_player_cards = player_cards.duplicate()
	_opponent_cards = opponent_cards.duplicate()
	_win_events = win_events.duplicate()
	_loose_events = loose_events.duplicate()
	# Attributes configured by battle.setattribute/setopponent before the battle
	# was shown are kept (Haxe keeps BattleData alive between show calls).
	_ensure_data()
	_won = false
	_last_won = false
	_comparing = false
	_active = true
	visible = true
	_close_button.texture_normal = _close_texture
	_close_button.visible = _close_texture != null
	_load_card(_player_data, String(_player_cards[0]), 0)
	_load_card(_opponent_data, String(_opponent_cards[0]), 0)
	_draw_card(_player, String(_player_cards[0]), _player_data)
	_draw_card(_opponent, String(_opponent_cards[0]), _opponent_data)
	_draw_strip(_player_strip, _player_strip_slots, _player_cards, 0)
	_draw_strip(_opponent_strip, _opponent_strip_slots, _opponent_cards, 0)
	_layout()
	return true


## Closes the battle and runs the win/loose events (Haxe bsClose()).
func close() -> bool:
	if not _active:
		return false
	_cancel_timer()
	_cancel_card_effects()
	_active = false
	visible = false
	_comparing = false
	var player_won := _won
	_last_won = player_won
	var events: Array = _win_events if player_won else _loose_events
	_win_events = []
	_loose_events = []
	finished.emit(player_won)
	if surface != null and surface.engine != null and not events.is_empty():
		surface.engine.run(events, true)
	return true


func reset() -> void:
	_cancel_timer()
	_cancel_card_effects()
	_active = false
	visible = false
	_comparing = false
	definition = {}
	_player_cards = []
	_opponent_cards = []
	_player_data = {}
	_opponent_data = {}
	_win_events = []
	_loose_events = []
	_horizontal_texture = null
	_vertical_texture = null
	_close_texture = null
	_card_texture = null
	_attr_texture = null


## --- attributes -------------------------------------------------------------

## battle.setattribute / battle.setopponent (attr is already 0-based).
func set_attributes(is_player: bool, attr: int, gain: int, add: int, rem: int) -> bool:
	if attr < 0 or attr >= MAX_ATTRIBUTES:
		return false
	_ensure_data()
	var data: Dictionary = _player_data if is_player else _opponent_data
	var gains: Array = data["gain"]
	var adds: Array = data["add"]
	var rems: Array = data["rem"]
	gains[attr] = gain
	adds[attr] = add
	rems[attr] = rem
	return true


func attribute_count() -> int:
	return mini(MAX_ATTRIBUTES, attributes.size())


func attribute_name(index: int) -> String:
	if index < 0 or index >= attributes.size():
		return ""
	return String(attributes[index])


## Base value shown to the player (including the gain), as Haxe draw() does.
func attribute_value(index: int, is_player: bool = true) -> int:
	var data := _player_data if is_player else _opponent_data
	if data.is_empty():
		return 0
	return _base_value(data, index)


func player_index() -> int:
	return int(_player_data.get("current", 0))


func opponent_index() -> int:
	return int(_opponent_data.get("current", 0))


## --- round logic ------------------------------------------------------------

func pick_attribute(index: int) -> bool:
	if not is_open() or _comparing:
		return false
	if index < 0 or index >= attribute_count():
		return false
	_comparing = true
	_reveal_value(_opponent, _opponent_data, index)
	_play_sound("soundpick")
	_pulse(_player, index)
	_pulse(_opponent, index)
	_start_timer(resolve_delay, _evaluate_compare.bind(index))
	return true


func _evaluate_compare(index: int) -> void:
	if not _active:
		return
	var player_value := _rolled_value(_player_data, index)
	var opponent_value := _rolled_value(_opponent_data, index)
	if player_value < opponent_value:
		_play_sound("soundloose")
		_shake_card(_player, 0.5, 10.0)
		_jump_card(_opponent, 0.5, 30.0)
		_start_timer(resolve_delay, _resolve_round.bind(false))
	elif player_value > opponent_value:
		_play_sound("soundwin")
		_jump_card(_player, 0.5, 30.0)
		_shake_card(_opponent, 0.5, 10.0)
		_start_timer(resolve_delay, _resolve_round.bind(true))
	else:
		_play_sound("soundtie")
		_shake_card(_player, 0.5, 5.0)
		_shake_card(_opponent, 0.5, 5.0)
		_comparing = false


func _resolve_round(player_won: bool) -> void:
	if not _active:
		return
	_cancel_card_effects()
	_comparing = false
	if player_won:
		var opponent_index := int(_opponent_data.get("current", 0)) + 1
		_draw_strip(_opponent_strip, _opponent_strip_slots, _opponent_cards, opponent_index)
		if opponent_index >= _opponent_cards.size():
			_won = true
			close()
			return
		_load_card(_opponent_data, String(_opponent_cards[opponent_index]), opponent_index)
		_draw_card(_opponent, String(_opponent_cards[opponent_index]), _opponent_data)
	else:
		var player_index := int(_player_data.get("current", 0)) + 1
		_draw_strip(_player_strip, _player_strip_slots, _player_cards, player_index)
		if player_index >= _player_cards.size():
			_won = false
			close()
			return
		_load_card(_player_data, String(_player_cards[player_index]), player_index)
		_draw_card(_player, String(_player_cards[player_index]), _player_data)
	_layout()


## Creates the player/opponent data bank on first use, so battle.setattribute can
## be applied before battle.show, as in the Haxe contraption.
func _ensure_data() -> void:
	if _player_data.is_empty():
		_player_data = _new_data()
	if _opponent_data.is_empty():
		_opponent_data = _new_data()


func _new_data() -> Dictionary:
	return {
		"attr": [0, 0, 0, 0, 0],
		"gain": [0, 0, 0, 0, 0],
		"add": [0, 0, 0, 0, 0],
		"rem": [0, 0, 0, 0, 0],
		"current": 0,
	}


func _load_card(data: Dictionary, card_id: String, index: int) -> void:
	if narrative == null or not narrative.has_card(card_id):
		TilBuciLog.warning("narrative", "Card not found", {"card": card_id})
		return
	var loaded: Array = narrative.card_attributes(card_id).duplicate()
	while loaded.size() < MAX_ATTRIBUTES:
		loaded.append(0)
	data["attr"] = loaded
	data["current"] = index


func _base_value(data: Dictionary, index: int) -> int:
	var values: Array = data.get("attr", [])
	var gains: Array = data.get("gain", [])
	if index < 0 or index >= values.size():
		return 0
	return int(values[index]) + int(gains[index] if index < gains.size() else 0)


func _rolled_value(data: Dictionary, index: int) -> int:
	var base := _base_value(data, index)
	var adds: Array = data.get("add", [])
	var rems: Array = data.get("rem", [])
	var add := int(adds[index]) if index < adds.size() else 0
	var rem := int(rems[index]) if index < rems.size() else 0
	return base + _random_below(add) - _random_below(rem)


func _random_below(limit: int) -> int:
	if limit <= 0:
		return 0
	return randi() % limit


## Text shown in the value label, matching AttributeButton.draw()/showValue().
func _value_text(data: Dictionary, index: int, base: bool) -> String:
	var value := _base_value(data, index)
	var adds: Array = data.get("add", [])
	var rems: Array = data.get("rem", [])
	var add := int(adds[index]) if index < adds.size() else 0
	var rem := int(rems[index]) if index < rems.size() else 0
	if add == 0 and rem == 0:
		return str(value)
	var start := value - rem if rem != 0 else value
	var end := value + add if add != 0 else value
	return "%d ... %d" % [start, end]


## --- timers -----------------------------------------------------------------

func _start_timer(delay: float, callback: Callable) -> void:
	_cancel_timer()
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = maxf(0.001, delay)
	add_child(timer)
	_timer = timer
	timer.timeout.connect(func() -> void:
		if is_instance_valid(timer):
			timer.queue_free()
		if _timer == timer:
			_timer = null
		if _active:
			callback.call()
	)
	timer.start()


func _cancel_timer() -> void:
	if _timer != null and is_instance_valid(_timer):
		_timer.stop()
		_timer.queue_free()
	_timer = null


## --- display ----------------------------------------------------------------

func _build() -> void:
	for child in get_children():
		child.queue_free()
	_background = TextureRect.new()
	_background.name = "BattleBackground"
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(_background)

	_player = _make_card_widget(true)
	_opponent = _make_card_widget(false)
	_player_strip = Control.new()
	_player_strip.name = "PlayerCards"
	_player_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_player_strip)
	_player_strip_slots = _make_strip_slots(_player_strip)
	_opponent_strip = Control.new()
	_opponent_strip.name = "OpponentCards"
	_opponent_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_opponent_strip)
	_opponent_strip_slots = _make_strip_slots(_opponent_strip)

	_close_button = TextureButton.new()
	_close_button.name = "BattleClose"
	_close_button.ignore_texture_size = true
	_close_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_close_button.pressed.connect(func() -> void: close_requested.emit())
	add_child(_close_button)


func _make_card_widget(is_player: bool) -> Dictionary:
	var root := Control.new()
	root.name = "PlayerCard" if is_player else "OpponentCard"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# content holds the card at its natural size (background.oWidth/oHeight in
	# the Haxe BattleCard); the whole group is scaled uniformly to fit cardsize.
	var content := Control.new()
	content.name = "CardContent"
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(content)
	var background := TextureRect.new()
	background.name = "CardBackground"
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_SCALE
	background.position = Vector2.ZERO
	content.add_child(background)
	var holder := Control.new()
	holder.name = "CardHolder"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(holder)
	var graphic := TextureRect.new()
	graphic.name = "CardGraphic"
	graphic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	graphic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	graphic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	holder.add_child(graphic)
	var buttons: Array = []
	for i in MAX_ATTRIBUTES:
		var button := TextureButton.new()
		button.name = "Attribute%d" % i
		button.ignore_texture_size = true
		button.stretch_mode = TextureButton.STRETCH_SCALE
		button.visible = false
		button.mouse_filter = Control.MOUSE_FILTER_STOP if is_player else Control.MOUSE_FILTER_IGNORE
		if is_player:
			button.pressed.connect(_on_attribute_pressed.bind(i))
		holder.add_child(button)
		var name_label := Label.new()
		name_label.name = "AttrName%d" % i
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(name_label)
		var value_label := Label.new()
		value_label.name = "AttrValue%d" % i
		value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(value_label)
		buttons.append({"button": button, "name": name_label, "value": value_label})
	return {
		"root": root, "content": content, "background": background,
		"holder": holder, "graphic": graphic, "attributes": buttons,
		"player": is_player,
	}


func _make_strip_slots(parent: Control) -> Array:
	var slots: Array = []
	for i in MAX_VISIBLE_CARDS:
		var slot := TextureRect.new()
		slot.name = "CurrentCard%d" % i
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		slot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		slot.visible = false
		parent.add_child(slot)
		slots.append(slot)
	return slots


func _attribute_texture_size() -> Vector2:
	if _attr_texture == null:
		return Vector2(100.0, 40.0)
	return _attr_texture.get_size()


func _draw_card(widget: Dictionary, card_id: String, data: Dictionary) -> void:
	if widget.is_empty():
		return
	var root: Control = widget["root"]
	var background: TextureRect = widget["background"]
	var holder: Control = widget["holder"]
	var graphic: TextureRect = widget["graphic"]
	background.texture = _card_texture
	root.visible = true
	if narrative == null or not narrative.has_card(card_id):
		return
	graphic.texture = _load_picture(narrative.card_graphic(card_id))
	var attr_size := _attribute_texture_size()
	var total := _attribute_count_for_layout()
	graphic.size = Vector2(attr_size.y * 3.0, attr_size.y * 3.0)
	graphic.position = Vector2((attr_size.x - graphic.size.x) / 2.0, 0.0)
	var shown := attribute_count()
	for i in MAX_ATTRIBUTES:
		var entry: Dictionary = widget["attributes"][i]
		var button: TextureButton = entry["button"]
		var name_label: Label = entry["name"]
		var value_label: Label = entry["value"]
		if i >= shown:
			button.visible = false
			name_label.visible = false
			value_label.visible = false
			continue
		button.visible = true
		button.texture_normal = _attr_texture
		button.size = attr_size
		button.position = Vector2(0.0, graphic.size.y + (attr_size.y / 2.0)
			+ (i * attr_size.y / total) + (i * attr_size.y))
		_style_label(name_label)
		_style_label(value_label)
		name_label.visible = true
		value_label.visible = true
		name_label.text = _resolve_text(String(attributes[i]))
		name_label.position = Vector2(attr_size.y / 2.0, button.position.y)
		name_label.size = Vector2(attr_size.x - attr_size.y, attr_size.y)
		value_label.position = Vector2(attr_size.y / 2.0, button.position.y)
		value_label.size = Vector2(attr_size.x - attr_size.y, attr_size.y)
		if widget["player"]:
			value_label.text = _value_text(data, i, true)
		else:
			value_label.text = "?"
	holder.size = _holder_size()


func _holder_size() -> Vector2:
	var attr_size := _attribute_texture_size()
	var total := _attribute_count_for_layout()
	var shown := maxi(1, attribute_count())
	var graphic_size := attr_size.y * 3.0
	var last_y := graphic_size + (attr_size.y / 2.0) \
		+ ((shown - 1) * attr_size.y / total) + ((shown - 1) * attr_size.y)
	return Vector2(maxf(attr_size.x, graphic_size), last_y + attr_size.y)


func _attribute_count_for_layout() -> int:
	var total := 0
	for value in attributes:
		if not TilBuciUtil.to_string_safe(value, "").is_empty():
			total += 1
	return maxi(1, total)


func _reveal_value(widget: Dictionary, data: Dictionary, index: int) -> void:
	var entry: Dictionary = widget["attributes"][index]
	var value_label: Label = entry["value"]
	value_label.text = _value_text(data, index, true)


## SpriteStatic.pulse(): 1 -> 1.5 -> 1 twice, scaling from the button centre
## (Godot scales from the top-left unless pivot_offset is set).
func _pulse(widget: Dictionary, index: int) -> void:
	if widget.is_empty() or index >= MAX_ATTRIBUTES or not is_inside_tree():
		return
	var entry: Dictionary = widget["attributes"][index]
	var button: TextureButton = entry["button"]
	if button.has_meta("tilbuci_pulse"):
		var previous = button.get_meta("tilbuci_pulse")
		if previous is Tween and previous.is_valid():
			previous.kill()
	button.pivot_offset = button.size / 2.0
	var tween := create_tween()
	button.set_meta("tilbuci_pulse", tween)
	for _iteration in 2:
		tween.tween_property(button, "scale", Vector2(1.5, 1.5), 0.125) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(button, "scale", Vector2.ONE, 0.125) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## SpriteStatic.quickJump(): half the duration up, half back, vertical only.
func _jump_card(widget: Dictionary, duration: float, intensity: float) -> void:
	if widget.is_empty() or not is_inside_tree():
		return
	var root: Control = widget["root"]
	_clear_card_effect(root)
	var base_y := root.position.y
	var tween := create_tween()
	_card_tweens[root] = tween
	tween.tween_property(root, "position:y", base_y - intensity, duration / 2.0) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(root, "position:y", base_y, duration / 2.0) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.finished.connect(func() -> void:
		if _card_tweens.get(root) == tween:
			_card_tweens.erase(root)
	)


## SpriteStatic.shake(): random offsets around the original position for a
## short time, restoring it at the end.
func _shake_card(widget: Dictionary, duration: float, intensity: float) -> void:
	if widget.is_empty():
		return
	var root: Control = widget["root"]
	_clear_card_effect(root)
	_shake_entries[root] = {
		"base": root.position,
		"remaining": duration,
		"intensity": intensity,
	}
	set_process(true)


func _clear_card_effect(root: Control) -> void:
	if _shake_entries.has(root):
		var entry: Dictionary = _shake_entries[root]
		root.position = entry["base"]
		_shake_entries.erase(root)
		if _shake_entries.is_empty():
			set_process(false)
	if _card_tweens.has(root):
		var tween = _card_tweens[root]
		if tween is Tween and tween.is_valid():
			tween.kill()
		_card_tweens.erase(root)


func _cancel_card_effects() -> void:
	for root in _shake_entries.keys():
		if is_instance_valid(root):
			root.position = _shake_entries[root]["base"]
	_shake_entries.clear()
	set_process(false)
	for tween in _card_tweens.values():
		if tween is Tween and tween.is_valid():
			tween.kill()
	_card_tweens.clear()


func _process(delta: float) -> void:
	if _shake_entries.is_empty():
		set_process(false)
		return
	for root in _shake_entries.keys():
		if not is_instance_valid(root):
			_shake_entries.erase(root)
			continue
		var entry: Dictionary = _shake_entries[root]
		entry["remaining"] = float(entry["remaining"]) - delta
		if float(entry["remaining"]) <= 0.0:
			root.position = entry["base"]
			_shake_entries.erase(root)
			continue
		var intensity := float(entry["intensity"])
		root.position = entry["base"] + Vector2(
			randf_range(-intensity, intensity),
			randf_range(-intensity, intensity)
		)
	if _shake_entries.is_empty():
		set_process(false)


func _draw_strip(parent: Control, slots: Array, cards: Array, current: int) -> void:
	var attr_size := _attribute_texture_size()
	var icon := attr_size.y / 2.0
	var step := icon + (0.5 * attr_size.y / 3.0)
	var used := 0.0
	for i in slots.size():
		var slot: TextureRect = slots[i]
		slot.texture = null
		slot.visible = false
		if i < cards.size() and narrative != null and narrative.has_card(String(cards[i])):
			slot.texture = _load_picture(narrative.card_graphic(String(cards[i])))
			if slot.texture != null:
				slot.size = Vector2(icon, icon)
				slot.position = Vector2(i * step, 0.0)
				slot.modulate.a = 1.0 if i >= current else 0.25
				slot.visible = true
				used = i * step + icon
	parent.size = Vector2(used, icon)


func _style_label(label: Label) -> void:
	if _font != null:
		label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", font_color)


func _resolve_text(text: String) -> String:
	if surface != null and surface.engine != null:
		return surface.engine.resolve_string(text)
	return text


func _play_sound(key: String) -> void:
	if surface == null or not (definition is Dictionary):
		return
	var sound_id := TilBuciUtil.to_string_safe(definition.get(key, ""), "")
	if sound_id.is_empty():
		return
	surface.sound_play(_resolve_text(sound_id))


## --- layout -----------------------------------------------------------------

func _layout() -> void:
	if surface == null:
		return
	var orientation: String = surface.orientation()
	var logical: Vector2i = surface.logical_size()
	var horizontal: bool = orientation != "vertical"
	_background_texture = _horizontal_texture if horizontal else _vertical_texture
	if _background_texture == null:
		_background_texture = _vertical_texture if horizontal else _horizontal_texture
	_background.texture = _background_texture
	_background.position = Vector2.ZERO
	_background.size = Vector2(logical)
	_background.visible = _background_texture != null
	var close_size := _close_size()
	_close_button.position = Vector2(logical.x - close_size.x, 0.0)
	_close_button.size = close_size
	var attr_size := _attribute_texture_size()
	var card_size: Vector2
	if horizontal:
		card_size = Vector2(
			(logical.x / 2.0) - (1.5 * close_size.x),
			logical.y - close_size.y - (attr_size.y * 2.0)
		)
		_place_card(_player, Vector2(close_size.x, close_size.y), card_size)
		_place_card(_opponent,
				Vector2((logical.x / 2.0) + (close_size.x / 2.0), close_size.y),
				card_size)
		_place_strip(_player_strip, _player, logical.y - (attr_size.y * 1.5))
		_place_strip(_opponent_strip, _opponent, logical.y - (attr_size.y * 1.5))
	else:
		card_size = Vector2(
			logical.x - (2.0 * close_size.x),
			(logical.y / 2.0) - (close_size.y / 2.0) - (attr_size.y * 2.0)
		)
		_place_card(_player, Vector2(close_size.x, close_size.y), card_size)
		_place_card(_opponent,
				Vector2(close_size.x, (logical.y / 2.0) + (close_size.y / 2.0)),
				card_size)
		_place_strip(_player_strip, _player, (logical.y / 2.0) - (attr_size.y * 0.5))
		_place_strip(_opponent_strip, _opponent, logical.y - (attr_size.y * 1.5))


## Mirrors BattleCard.place()/draw(): the background keeps its original aspect
## ratio, the holder is scaled to the background width/height minus one
## attribute edge, and the whole card is scaled uniformly to fit cardsize and
## centred inside it (Haxe sets Sprite.width and copies scaleY = scaleX).
func _place_card(widget: Dictionary, position: Vector2, card_size: Vector2) -> void:
	if widget.is_empty():
		return
	var root: Control = widget["root"]
	var content: Control = widget["content"]
	var background: TextureRect = widget["background"]
	var holder: Control = widget["holder"]
	background.position = Vector2.ZERO
	var natural_bg := card_size
	if background.texture != null:
		natural_bg = background.texture.get_size()
	if natural_bg.x <= 0.0 or natural_bg.y <= 0.0:
		natural_bg = card_size
	background.size = natural_bg

	var attr_size := _attribute_texture_size()
	var total := _attribute_count_for_layout()
	var natural_holder := _holder_size()
	var holder_scale := 1.0
	if natural_holder.x > 0.0 and natural_holder.y > 0.0:
		var target_width := maxf(1.0, natural_bg.x - (2.0 * attr_size.y / total))
		var target_height := maxf(1.0, natural_bg.y - (2.0 * attr_size.y / total))
		holder_scale = minf(target_width / natural_holder.x, target_height / natural_holder.y)
		holder_scale = maxf(holder_scale, 0.01)
	holder.scale = Vector2(holder_scale, holder_scale)
	holder.size = natural_holder
	holder.position = Vector2(
		(natural_bg.x - natural_holder.x * holder_scale) / 2.0,
		(natural_bg.y - natural_holder.y * holder_scale) / 2.0
	)

	var outer := card_size.x / natural_bg.x
	if natural_bg.y * outer > card_size.y:
		outer = card_size.y / natural_bg.y
	outer = maxf(outer, 0.001)
	content.scale = Vector2(outer, outer)
	content.position = Vector2.ZERO
	root.size = natural_bg * outer
	root.position = position + ((card_size - root.size) / 2.0)


func _place_strip(strip: Control, card: Dictionary, y: float) -> void:
	if card.is_empty():
		return
	var root: Control = card["root"]
	strip.position = Vector2(root.position.x + ((root.size.x - strip.size.x) / 2.0), y)


func _close_size() -> Vector2:
	if _close_texture == null:
		return Vector2.ZERO
	return _close_texture.get_size()


func _on_attribute_pressed(index: int) -> void:
	pick_attribute(index)


## --- media ------------------------------------------------------------------

func _load_picture(file: String) -> Texture2D:
	if movie == null or file.is_empty():
		return null
	var path := TilBuciNarrative.picture_path(movie, file)
	if surface != null and surface.engine != null:
		var resolved = surface.engine.resolve_media_path(path)
		if resolved is String and not String(resolved).is_empty():
			path = String(resolved)
	return TilBuciMediaLoader.load_texture(path)
