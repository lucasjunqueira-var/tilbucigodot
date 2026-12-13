# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciActionsInstance
extends RefCounted
## Instance property, media and asset actions for the godot-core profile.

var engine

const NUMERIC_SETTERS := {
	"instance.setorder": ["order", true],
	"instance.setx": ["x", false],
	"instance.sety": ["y", false],
	"instance.setwidth": ["width", false],
	"instance.setheight": ["height", false],
	"instance.setalpha": ["alpha", false],
	"instance.setrotation": ["rotation", false],
	"instance.setcoloralpha": ["coloralpha", false],
	"instance.setvolume": ["volume", false],
	"instance.setpan": ["pan", false],
	"instance.setfontsize": ["fontsize", true],
	"instance.setfontleading": ["fontleading", false],
}

const NUMERIC_CLEARS := {
	"instance.clearorder": "order",
	"instance.clearx": "x",
	"instance.cleary": "y",
	"instance.clearwidth": "width",
	"instance.clearheight": "height",
	"instance.clearalpha": "alpha",
	"instance.clearrotation": "rotation",
	"instance.clearcoloralpha": "coloralpha",
	"instance.clearvolume": "volume",
	"instance.clearpan": "pan",
	"instance.clearfontsize": "fontsize",
	"instance.clearfontleading": "fontleading",
}

const BOOL_SETTERS := {
	"instance.setvisible": "visible",
	"instance.setfontbold": "fontbold",
	"instance.setfontitalic": "fontitalic",
}

const BOOL_CLEARS := {
	"instance.clearvisible": "visible",
	"instance.clearfontbold": "fontbold",
	"instance.clearfontitalic": "fontitalic",
}

const STRING_SETTERS := {
	"instance.setcolor": "color",
	"instance.setfont": "font",
	"instance.setfontcolor": "fontcolor",
	"instance.setfontalign": "fontalign",
	"instance.setfontbackground": "fontbackground",
}

const STRING_CLEARS := {
	"instance.clearcolor": "color",
	"instance.clearfont": "font",
	"instance.clearfontcolor": "fontcolor",
	"instance.clearfontalign": "fontalign",
	"instance.clearfontbackground": "fontbackground",
}


func _init(engine_ref) -> void:
	engine = engine_ref


func register() -> void:
	for action_name in NUMERIC_SETTERS:
		var spec: Array = NUMERIC_SETTERS[action_name]
		engine.handlers[action_name] = Callable(self, "_numeric_set").bind(spec[0], bool(spec[1]))
	for action_name in NUMERIC_CLEARS:
		engine.handlers[action_name] = Callable(self, "_numeric_clear").bind(
				String(NUMERIC_CLEARS[action_name]))
	for action_name in BOOL_SETTERS:
		engine.handlers[action_name] = Callable(self, "_bool_set").bind(
				String(BOOL_SETTERS[action_name]))
	for action_name in BOOL_CLEARS:
		engine.handlers[action_name] = Callable(self, "_bool_clear").bind(
				String(BOOL_CLEARS[action_name]))
	for action_name in STRING_SETTERS:
		engine.handlers[action_name] = Callable(self, "_string_set").bind(
				String(STRING_SETTERS[action_name]))
	for action_name in STRING_CLEARS:
		engine.handlers[action_name] = Callable(self, "_string_clear").bind(
				String(STRING_CLEARS[action_name]))

	var simple := {
		"instance.clearall": "action_clear_all",
		"instance.setparagraph": "action_set_paragraph",
		"instance.next": "action_next_asset",
		"instance.previous": "action_previous_asset",
		"instance.loadasset": "action_load_asset",
		"instance.play": "action_play",
		"instance.pause": "action_pause",
		"instance.playpause": "action_play_pause",
		"instance.stop": "action_stop",
		"instance.seek": "action_seek",
		"instance.zoom": "action_zoom",
		"instance.morezoom": "action_more_zoom",
		"instance.lesszoom": "action_less_zoom",
		"instance.clearzoom": "action_clear_zoom",
		"instance.moveup": "action_move_up",
		"instance.movedown": "action_move_down",
		"instance.moveleft": "action_move_left",
		"instance.moveright": "action_move_right",
		"instance.clearmove": "action_clear_move",
		"instance.scrollup": "action_scroll_up",
		"instance.scrolldown": "action_scroll_down",
		"instance.scrolltop": "action_scroll_top",
		"instance.scrollbottom": "action_scroll_bottom",
		"instance.startdrag": "action_start_drag",
		"instance.stopdrag": "action_stop_drag",
		"instance.isoverlapping": "action_is_overlapping",
	}
	for action_name in simple:
		engine.handlers[action_name] = Callable(self, String(simple[action_name]))


## --- generic handlers -------------------------------------------------------

func _numeric_set(params: Array, _events: Dictionary, prop: String, as_int: bool) -> bool:
	if params.size() < 2:
		return false
	var node = engine.surface.instance_node(engine.resolve_string(params[0]))
	if node == null:
		return false
	var value: float = float(engine.resolve_int(params[1])) if as_int \
			else engine.resolve_float(params[1])
	return node.set_prop(prop, value)


func _numeric_clear(params: Array, _events: Dictionary, prop: String) -> bool:
	if params.is_empty():
		return false
	var node = engine.surface.instance_node(engine.resolve_string(params[0]))
	if node == null:
		return false
	return node.clear_prop(prop)


func _bool_set(params: Array, _events: Dictionary, prop: String) -> bool:
	if params.size() < 2:
		return false
	var node = engine.surface.instance_node(engine.resolve_string(params[0]))
	if node == null:
		return false
	return node.set_bool_prop(prop, engine.resolve_bool(params[1]))


func _bool_clear(params: Array, _events: Dictionary, prop: String) -> bool:
	if params.is_empty():
		return false
	var node = engine.surface.instance_node(engine.resolve_string(params[0]))
	if node == null:
		return false
	return node.clear_prop(prop)


func _string_set(params: Array, _events: Dictionary, prop: String) -> bool:
	if params.size() < 2:
		return false
	var node = engine.surface.instance_node(engine.resolve_string(params[0]))
	if node == null:
		return false
	return node.set_string_prop(prop, engine.resolve_string(params[1]))


func _string_clear(params: Array, _events: Dictionary, prop: String) -> bool:
	if params.is_empty():
		return false
	var node = engine.surface.instance_node(engine.resolve_string(params[0]))
	if node == null:
		return false
	return node.clear_prop(prop)


## --- specific actions -------------------------------------------------------

func action_clear_all(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var node = engine.surface.instance_node(engine.resolve_string(params[0]))
	if node == null:
		return false
	return node.clear_all_props()


func action_set_paragraph(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var node = engine.surface.instance_node(engine.resolve_string(params[0]))
	if node == null:
		return false
	return node.set_string_prop("paragraph", engine.resolve_string(params[1]))


func action_next_asset(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var node = engine.surface.instance_node(engine.resolve_string(params[0]))
	if node == null:
		return false
	return node.next_asset()


func action_previous_asset(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var node = engine.surface.instance_node(engine.resolve_string(params[0]))
	if node == null:
		return false
	return node.previous_asset()


func action_load_asset(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var node = engine.surface.instance_node(engine.resolve_string(params[0]))
	if node == null:
		return false
	return node.load_asset(engine.resolve_string(params[1]))


func action_play(params: Array, _events: Dictionary) -> bool:
	var node = _node_of(params)
	return node.play_media() if node != null else false


func action_pause(params: Array, _events: Dictionary) -> bool:
	var node = _node_of(params)
	return node.pause_media() if node != null else false


func action_play_pause(params: Array, _events: Dictionary) -> bool:
	var node = _node_of(params)
	if node == null:
		return false
	if node.is_media_playing():
		return node.pause_media()
	return node.play_media()


func action_stop(params: Array, _events: Dictionary) -> bool:
	var node = _node_of(params)
	return node.stop_media() if node != null else false


func action_seek(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var node = _node_of(params)
	if node == null:
		return false
	return node.seek_media(engine.resolve_int(params[1]))


## --- zoom and move ----------------------------------------------------------

func action_zoom(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.surface.instance_zoom(engine.resolve_string(params[0]))


func action_more_zoom(params: Array, _events: Dictionary) -> bool:
	return _zoom_by(params, 1.0)


func action_less_zoom(params: Array, _events: Dictionary) -> bool:
	return _zoom_by(params, -1.0)


func _zoom_by(params: Array, direction: float) -> bool:
	if params.size() < 2:
		return false
	var node = _node_of(params)
	if node == null:
		return false
	var factor: float = 1.0 + direction * engine.resolve_float(params[1]) / 100.0
	if factor <= 0.01:
		return false
	var width: float = node.size.x * factor
	var height: float = node.size.y * factor
	var pos_x: float = node.position.x - (width - node.size.x) * 0.5
	var pos_y: float = node.position.y - (height - node.size.y) * 0.5
	node.set_prop("width", width)
	node.set_prop("height", height)
	node.set_prop("x", pos_x)
	node.set_prop("y", pos_y)
	return true


func action_clear_zoom(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.surface.instance_clear_zoom(engine.resolve_string(params[0]))


func action_move_up(params: Array, _events: Dictionary) -> bool:
	return _move_by(params, 0.0, -1.0)


func action_move_down(params: Array, _events: Dictionary) -> bool:
	return _move_by(params, 0.0, 1.0)


func action_move_left(params: Array, _events: Dictionary) -> bool:
	return _move_by(params, -1.0, 0.0)


func action_move_right(params: Array, _events: Dictionary) -> bool:
	return _move_by(params, 1.0, 0.0)


func _move_by(params: Array, dx: float, dy: float) -> bool:
	if params.size() < 2:
		return false
	var node = _node_of(params)
	if node == null:
		return false
	var amount: float = engine.resolve_float(params[1])
	node.set_prop("x", node.position.x + dx * amount)
	node.set_prop("y", node.position.y + dy * amount)
	return true


func action_clear_move(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var node = _node_of(params)
	if node == null:
		return false
	return node.clear_prop("x") and node.clear_prop("y")


## --- text scroll ------------------------------------------------------------

func action_scroll_up(params: Array, _events: Dictionary) -> bool:
	return _scroll(params, -1)


func action_scroll_down(params: Array, _events: Dictionary) -> bool:
	return _scroll(params, 1)


func action_scroll_top(params: Array, _events: Dictionary) -> bool:
	return _scroll(params, 0)


func action_scroll_bottom(params: Array, _events: Dictionary) -> bool:
	return _scroll(params, 2)


func _scroll(params: Array, mode: int) -> bool:
	var node = _node_of(params)
	if node == null:
		return false
	return node.scroll_text(mode)


## --- drag (godot-extended) --------------------------------------------------

func action_start_drag(params: Array, events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.surface.start_drag(engine.resolve_string(params[0]), events)


func action_stop_drag(_params: Array, _events: Dictionary) -> bool:
	return engine.surface.stop_drag()


func action_is_overlapping(params: Array, events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var overlap: bool = engine.surface.is_overlapping(
		engine.resolve_string(params[0]), engine.resolve_string(params[1]))
	return engine.run_event(events, "then" if overlap else "else")


func _node_of(params: Array):
	if params.is_empty():
		return null
	return engine.surface.instance_node(engine.resolve_string(params[0]))
