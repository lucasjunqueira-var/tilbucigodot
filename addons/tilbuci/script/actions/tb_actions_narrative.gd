# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciActionsNarrative
extends RefCounted
## Narrative actions: inventory and card battle.
##
## Mirrors the narrative block of com.tilbuci.script.ScriptParser: inventory
## state lives in TilBuciNarrative and the panels are the "inv"/"bs" entries of
## contraptions.json. Dialogue actions remain part of the extended profile.

var engine


func _init(engine_ref) -> void:
	engine = engine_ref


func register() -> void:
	var map := {
		"inventory.show": "action_inventory_show",
		"inventory.close": "action_inventory_close",
		"inventory.addkeyitem": "action_inventory_add_key",
		"inventory.removekeyitem": "action_inventory_remove_key",
		"inventory.clearkeyitems": "action_inventory_clear_key",
		"inventory.haskeyitem": "action_inventory_has_key",
		"inventory.addconsumable": "action_inventory_add_consumable",
		"inventory.removeconsumable": "action_inventory_remove_consumable",
		"inventory.consumeitem": "action_inventory_consume",
		"inventory.clearconsumables": "action_inventory_clear_consumables",
		"inventory.tostring": "action_inventory_to_string",
		"inventory.fromstring": "action_inventory_from_string",
		"inventory.keytostring": "action_inventory_key_to_string",
		"inventory.keyfromstring": "action_inventory_key_from_string",
		"inventory.constostring": "action_inventory_cons_to_string",
		"inventory.consfromstring": "action_inventory_cons_from_string",
		"battle.show": "action_battle_show",
		"battle.close": "action_battle_close",
		"battle.setattribute": "action_battle_set_attribute",
		"battle.setopponent": "action_battle_set_opponent",
		"dialogue.loadgroup": "action_dialogue_loadgroup",
		"dialogue.start": "action_dialogue_start",
		"dialogue.next": "action_dialogue_next",
		"dialogue.previous": "action_dialogue_previous",
		"dialogue.first": "action_dialogue_first",
		"dialogue.last": "action_dialogue_last",
		"dialogue.close": "action_dialogue_close",
	}
	for action_name in map:
		engine.handlers[action_name] = Callable(self, String(map[action_name]))


## --- helpers ----------------------------------------------------------------

func _narrative():
	if engine.surface == null:
		return null
	return engine.surface.narrative


func _needs_narrative(action_name: String):
	var narrative = _narrative()
	if narrative == null:
		TilBuciLog.warning("narrative", "Action without narrative.json loaded", {"ac": action_name})
		return null
	return narrative


## Splits a battle.show list ("a,b,c") and resolves each id, capped at 5 cards.
func _card_list(value) -> Array:
	var result: Array = []
	for part in engine.resolve_string(value).split(","):
		if result.size() >= 5:
			break
		var card_id := String(part).strip_edges()
		if not card_id.is_empty():
			result.append(card_id)
	return result


func _event_list(events: Dictionary, key: String) -> Array:
	if events == null or not events.has(key):
		return []
	var value = events[key]
	if value is Array:
		return value
	if value is String:
		return TilBuciActionList.parse(value)
	return []


## --- inventory --------------------------------------------------------------

func action_inventory_show(_params: Array, events: Dictionary) -> bool:
	if engine.surface == null:
		return false
	return engine.surface.show_inventory(events)


func action_inventory_close(_params: Array, _events: Dictionary) -> bool:
	if engine.surface == null:
		return false
	engine.surface.hide_inventory()
	return true


func action_inventory_add_key(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var narrative = _needs_narrative("inventory.addkeyitem")
	if narrative == null:
		return false
	narrative.add_key_item(engine.resolve_string(params[0]))
	return true


func action_inventory_remove_key(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var narrative = _needs_narrative("inventory.removekeyitem")
	if narrative == null:
		return false
	narrative.remove_key_item(engine.resolve_string(params[0]))
	return true


func action_inventory_clear_key(_params: Array, _events: Dictionary) -> bool:
	var narrative = _needs_narrative("inventory.clearkeyitems")
	if narrative == null:
		return false
	narrative.clear_key_items()
	return true


func action_inventory_has_key(params: Array, events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var narrative = _needs_narrative("inventory.haskeyitem")
	if narrative == null:
		return false
	var key := "then" if narrative.has_key_item(engine.resolve_string(params[0])) else "else"
	return engine.run_event(events, key)


func action_inventory_add_consumable(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var narrative = _needs_narrative("inventory.addconsumable")
	if narrative == null:
		return false
	narrative.add_consumable(engine.resolve_string(params[0]), engine.resolve_int(params[1]))
	return true


func action_inventory_remove_consumable(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var narrative = _needs_narrative("inventory.removeconsumable")
	if narrative == null:
		return false
	narrative.remove_consumable(engine.resolve_string(params[0]))
	return true


func action_inventory_consume(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var narrative = _needs_narrative("inventory.consumeitem")
	if narrative == null:
		return false
	narrative.consume_item(engine.resolve_string(params[0]))
	return true


func action_inventory_clear_consumables(_params: Array, _events: Dictionary) -> bool:
	var narrative = _needs_narrative("inventory.clearconsumables")
	if narrative == null:
		return false
	narrative.clear_consumables()
	return true


func action_inventory_to_string(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var narrative = _needs_narrative("inventory.tostring")
	if narrative == null:
		return false
	engine.vars.set_string(engine.resolve_string(params[0]), narrative.current_items())
	return true


func action_inventory_from_string(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var narrative = _needs_narrative("inventory.fromstring")
	if narrative == null:
		return false
	var text: String = engine.vars.get_string(engine.resolve_string(params[0]))
	return narrative.load_items(text)


func action_inventory_key_to_string(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var narrative = _needs_narrative("inventory.keytostring")
	if narrative == null:
		return false
	engine.vars.set_string(engine.resolve_string(params[0]), narrative.current_key_items())
	return true


func action_inventory_key_from_string(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var narrative = _needs_narrative("inventory.keyfromstring")
	if narrative == null:
		return false
	var text: String = engine.vars.get_string(engine.resolve_string(params[0]))
	return narrative.load_key_items(text)


func action_inventory_cons_to_string(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var narrative = _needs_narrative("inventory.constostring")
	if narrative == null:
		return false
	engine.vars.set_string(engine.resolve_string(params[0]), narrative.current_cons_items())
	return true


func action_inventory_cons_from_string(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var narrative = _needs_narrative("inventory.consfromstring")
	if narrative == null:
		return false
	var text: String = engine.vars.get_string(engine.resolve_string(params[0]))
	return narrative.load_cons_items(text)


## --- battle -----------------------------------------------------------------

func action_battle_show(params: Array, events: Dictionary) -> bool:
	if params.size() < 2 or engine.surface == null:
		return false
	var player_cards := _card_list(params[0])
	var opponent_cards := _card_list(params[1])
	return engine.surface.show_battle(
		player_cards,
		opponent_cards,
		_event_list(events, "win"),
		_event_list(events, "loose")
	)


func action_battle_close(_params: Array, _events: Dictionary) -> bool:
	if engine.surface == null:
		return false
	engine.surface.hide_battle()
	return true


func action_battle_set_attribute(params: Array, _events: Dictionary) -> bool:
	if params.size() < 4 or engine.surface == null:
		return false
	# Haxe receives a 1-based attribute index and subtracts 1.
	var attr: int = engine.resolve_int(params[0]) - 1
	return engine.surface.battle_set_attributes(true, attr,
		engine.resolve_int(params[1]), engine.resolve_int(params[2]), engine.resolve_int(params[3]))


func action_battle_set_opponent(params: Array, _events: Dictionary) -> bool:
	if params.size() < 4 or engine.surface == null:
		return false
	var attr: int = engine.resolve_int(params[0]) - 1
	return engine.surface.battle_set_attributes(false, attr,
		engine.resolve_int(params[1]), engine.resolve_int(params[2]), engine.resolve_int(params[3]))


## --- dialogues --------------------------------------------------------------

func action_dialogue_loadgroup(params: Array, events: Dictionary) -> bool:
	if params.is_empty() or engine.surface == null:
		engine.run_event(events, "error")
		return false
	var loaded: bool = engine.surface.load_dialogue_group(engine.resolve_string(params[0]))
	if loaded:
		engine.run_event(events, "success")
	else:
		engine.run_event(events, "error")
	return loaded


func action_dialogue_start(params: Array, _events: Dictionary) -> bool:
	if params.is_empty() or engine.surface == null:
		return false
	return engine.surface.dialogue_start(engine.resolve_string(params[0]))


func action_dialogue_next(_params: Array, _events: Dictionary) -> bool:
	if engine.surface == null:
		return false
	return engine.surface.dialogue_next()


func action_dialogue_previous(_params: Array, _events: Dictionary) -> bool:
	if engine.surface == null:
		return false
	return engine.surface.dialogue_previous()


func action_dialogue_first(_params: Array, _events: Dictionary) -> bool:
	if engine.surface == null:
		return false
	return engine.surface.dialogue_first()


func action_dialogue_last(_params: Array, _events: Dictionary) -> bool:
	if engine.surface == null:
		return false
	return engine.surface.dialogue_last()


func action_dialogue_close(_params: Array, _events: Dictionary) -> bool:
	if engine.surface == null:
		return false
	return engine.surface.dialogue_close()
