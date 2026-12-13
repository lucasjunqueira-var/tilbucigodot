# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciNarrative
extends RefCounted
## Parsed narrative.json plus the runtime inventory state.
##
## Mirrors com.tilbuci.narrative.Narrative: the file declares the item and card
## catalogue (`items`, `cards`) and the dialogues/chars are kept raw for later
## phases. The inventory state (key items and consumables) lives here so the
## inventory.* actions and the inventory contraption read the same data.

const MAX_KEY_ITEMS := 4
const MAX_CONSUMABLES := 8

## item id -> {name: String, type: String, graphic: String, action: String}
var items: Dictionary = {}
## card id -> {name: String, graphic: String, attributes: Array[int]}
var cards: Dictionary = {}
## character id -> {name: String, about: String, collection: String}
var chars: Dictionary = {}
## dialogue folder id -> {id: String, code: String, loaded: bool, diags: Dictionary}
var dialogues: Dictionary = {}
var raw: Dictionary = {}

## Key items (ids, at most MAX_KEY_ITEMS).
var key_items: Array = []
## Consumable item ids and their amounts (parallel arrays, at most MAX_CONSUMABLES).
var cons_names: Array = []
var cons_amounts: Array = []


static func load_from_file(path: String) -> TilBuciNarrative:
	if not FileAccess.file_exists(path):
		return TilBuciNarrative.new()
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		TilBuciLog.warning("narrative", "Invalid narrative.json", {"path": path})
		return TilBuciNarrative.new()
	return from_dict(parsed)


static func from_dict(data) -> TilBuciNarrative:
	var narrative := TilBuciNarrative.new()
	if not (data is Dictionary):
		return narrative
	narrative.raw = data
	narrative._load_chars(data.get("chars", []))
	narrative._load_dialogues(data.get("dialogues", []))
	narrative._load_items(data.get("items", []))
	narrative._load_cards(data.get("cards", []))
	return narrative


func _load_items(list) -> void:
	if not (list is Array):
		return
	for entry in list:
		if not (entry is Dictionary):
			continue
		var item_id := TilBuciUtil.to_string_safe(entry.get("itname", ""), "")
		if item_id.is_empty():
			continue
		var action := TilBuciUtil.to_string_safe(entry.get("itaction", ""), "")
		if action is String and action.strip_edges().is_empty():
			action = ""
		items[item_id] = {
			"name": item_id,
			"type": TilBuciUtil.to_string_safe(entry.get("ittype", ""), ""),
			"graphic": TilBuciUtil.to_string_safe(entry.get("itgraphic", ""), ""),
			"action": action,
		}


func _load_cards(list) -> void:
	if not (list is Array):
		return
	for entry in list:
		if not (entry is Dictionary):
			continue
		var card_id := TilBuciUtil.to_string_safe(entry.get("cardname", ""), "")
		if card_id.is_empty():
			continue
		var attributes: Array = []
		for value in TilBuciUtil.to_array(entry.get("cardattributes", [])):
			attributes.append(TilBuciUtil.to_int(value, 0))
		cards[card_id] = {
			"name": card_id,
			"graphic": TilBuciUtil.to_string_safe(entry.get("cardgraphic", ""), ""),
			"attributes": attributes,
		}


func _load_chars(list) -> void:
	if not (list is Array):
		return
	for entry in list:
		if not (entry is Dictionary):
			continue
		var char_id := TilBuciUtil.to_string_safe(entry.get("id", ""), "")
		if char_id.is_empty():
			continue
		chars[char_id] = {
			"name": TilBuciUtil.to_string_safe(entry.get("chname", ""), ""),
			"about": TilBuciUtil.to_string_safe(entry.get("about", ""), ""),
			"collection": TilBuciUtil.to_string_safe(entry.get("collection", ""), ""),
		}


func _load_dialogues(list) -> void:
	if not (list is Array):
		return
	for entry in list:
		if not (entry is Dictionary):
			continue
		var dialogue_id := TilBuciUtil.to_string_safe(entry.get("id", ""), "")
		if dialogue_id.is_empty():
			continue
		dialogues[dialogue_id] = {
			"id": dialogue_id,
			"code": TilBuciUtil.to_string_safe(entry.get("code", ""), ""),
			"loaded": false,
			"diags": {},
		}


## --- catalogue --------------------------------------------------------------

func has_item(item_id: String) -> bool:
	return items.has(item_id)


func item(item_id: String) -> Dictionary:
	var entry = items.get(item_id, {})
	return entry if entry is Dictionary else {}


func item_graphic(item_id: String) -> String:
	return TilBuciUtil.to_string_safe(item(item_id).get("graphic", ""), "")


func item_action(item_id: String) -> String:
	return TilBuciUtil.to_string_safe(item(item_id).get("action", ""), "")


func has_card(card_id: String) -> bool:
	return cards.has(card_id)


func card(card_id: String) -> Dictionary:
	var entry = cards.get(card_id, {})
	return entry if entry is Dictionary else {}


func card_graphic(card_id: String) -> String:
	return TilBuciUtil.to_string_safe(card(card_id).get("graphic", ""), "")


func card_attributes(card_id: String) -> Array:
	var entry := card(card_id)
	var attributes = entry.get("attributes", [])
	return attributes if attributes is Array else []


## Resolves the media/picture path for an item/card graphic (relative names in
## narrative.json are stored under media/picture).
static func picture_path(movie, graphic: String) -> String:
	if movie == null or graphic.is_empty():
		return ""
	return movie.media_dir().path_join("picture").path_join(graphic)


## --- dialogues --------------------------------------------------------------

func has_dialogue_group(group_id: String) -> bool:
	return dialogues.has(group_id)


func dialogue_group(group_id: String) -> Dictionary:
	var entry = dialogues.get(group_id, {})
	return entry if entry is Dictionary else {}


func dialogue(group_id: String, diag_id: String) -> Dictionary:
	var folder := dialogue_group(group_id)
	var diags = folder.get("diags", {})
	if not (diags is Dictionary):
		return {}
	var entry = diags.get(diag_id, {})
	return entry if entry is Dictionary else {}


func char_name(char_id: String) -> String:
	var entry = chars.get(char_id, {})
	if entry is Dictionary:
		return TilBuciUtil.to_string_safe(entry.get("name", ""), "")
	return ""


func char_collection(char_id: String) -> String:
	var entry = chars.get(char_id, {})
	if entry is Dictionary:
		return TilBuciUtil.to_string_safe(entry.get("collection", ""), "")
	return ""


## Haxe Narrative.clearDialogues(): forgets the loaded content of every folder.
func clear_dialogue_contents() -> void:
	for folder in dialogues.values():
		if folder is Dictionary:
			folder["diags"] = {}
			folder["loaded"] = false


## Loads media/dialogues/<code>.json (Haxe DialogueFolderNarrative.loadContents).
func load_dialogue_contents(group_id: String, path: String) -> bool:
	if not dialogues.has(group_id):
		return false
	if not FileAccess.file_exists(path):
		TilBuciLog.error("narrative", "Dialogue file not found", {"path": path})
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		TilBuciLog.error("narrative", "Invalid dialogue file", {"path": path})
		return false
	var folder: Dictionary = dialogues[group_id]
	var diags: Dictionary = {}
	for entry in TilBuciUtil.to_array(parsed.get("diags", [])):
		if not (entry is Dictionary):
			continue
		var diag_id := TilBuciUtil.to_string_safe(entry.get("id", ""), "")
		if diag_id.is_empty():
			continue
		var lines: Array = []
		for line in TilBuciUtil.to_array(entry.get("lines", [])):
			if not (line is Dictionary):
				continue
			lines.append({
				"text": TilBuciUtil.to_string_safe(line.get("text", ""), ""),
				"audio": TilBuciUtil.to_string_safe(line.get("audio", ""), ""),
				"character": TilBuciUtil.to_string_safe(line.get("character", ""), ""),
				"asset": TilBuciUtil.to_string_safe(line.get("asset", ""), ""),
			})
		diags[diag_id] = {
			"id": diag_id,
			"lines": lines,
			"current": 0,
			"navprev": TilBuciUtil.to_string_safe(entry.get("navprev", ""), ""),
			"navnext": TilBuciUtil.to_string_safe(entry.get("navnext", ""), ""),
			"navend": TilBuciUtil.to_string_safe(entry.get("navend", ""), ""),
			"insttext": TilBuciUtil.to_string_safe(entry.get("insttext", ""), ""),
			"instname": TilBuciUtil.to_string_safe(entry.get("instname", ""), ""),
			"instexpr": TilBuciUtil.to_string_safe(entry.get("instexpr", ""), ""),
		}
	folder["diags"] = diags
	folder["loaded"] = true
	TilBuciLog.info("narrative", "Dialogues loaded", {
		"group": group_id, "diags": diags.size(),
	})
	return true


## --- inventory state --------------------------------------------------------

func reset_state() -> void:
	key_items.clear()
	cons_names.clear()
	cons_amounts.clear()


func add_key_item(item_id: String) -> bool:
	if key_items.size() >= MAX_KEY_ITEMS:
		return false
	if not items.has(item_id):
		return false
	if key_items.has(item_id):
		return false
	key_items.append(item_id)
	return true


func remove_key_item(item_id: String) -> bool:
	if not items.has(item_id):
		return false
	var position := key_items.find(item_id)
	if position < 0:
		return false
	key_items.remove_at(position)
	return true


func clear_key_items() -> void:
	key_items.clear()


func has_key_item(item_id: String) -> bool:
	return items.has(item_id) and key_items.has(item_id)


func add_consumable(item_id: String, amount: int) -> bool:
	if cons_names.has(item_id):
		var position := cons_names.find(item_id)
		cons_amounts[position] = int(cons_amounts[position]) + amount
		return true
	if cons_names.size() >= MAX_CONSUMABLES:
		return false
	cons_names.append(item_id)
	cons_amounts.append(amount)
	return true


func remove_consumable(item_id: String) -> bool:
	var position := cons_names.find(item_id)
	if position < 0:
		return false
	cons_names.remove_at(position)
	cons_amounts.remove_at(position)
	return true


## Decreases one unit and drops the item when it reaches zero (Haxe behaviour).
func consume_item(item_id: String) -> bool:
	var position := cons_names.find(item_id)
	if position < 0:
		return false
	cons_amounts[position] = int(cons_amounts[position]) - 1
	if int(cons_amounts[position]) <= 0:
		cons_names.remove_at(position)
		cons_amounts.remove_at(position)
	return true


func clear_consumables() -> void:
	cons_names.clear()
	cons_amounts.clear()


func consumable_amount(item_id: String) -> int:
	var position := cons_names.find(item_id)
	if position < 0:
		return 0
	return int(cons_amounts[position])


## --- serialization (matches Narrative.currentItems and friends) -------------

func current_items() -> String:
	return JSON.stringify({"k": key_items, "c": cons_names, "a": cons_amounts})


func load_items(text: String) -> bool:
	var parsed = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return false
	if not (parsed.has("k") and parsed.has("c") and parsed.has("a")):
		return false
	var loaded_keys = parsed.get("k")
	var loaded_names = parsed.get("c")
	var loaded_amounts = parsed.get("a")
	if not (loaded_keys is Array) or not (loaded_names is Array) or not (loaded_amounts is Array):
		return false
	key_items = _string_array(loaded_keys)
	cons_names = _string_array(loaded_names)
	cons_amounts = _int_array(loaded_amounts)
	return true


func current_key_items() -> String:
	return JSON.stringify({"k": key_items})


func load_key_items(text: String) -> bool:
	var parsed = JSON.parse_string(text)
	if not (parsed is Dictionary) or not parsed.has("k"):
		return false
	if not (parsed["k"] is Array):
		return false
	key_items = _string_array(parsed["k"])
	return true


func current_cons_items() -> String:
	return JSON.stringify({"c": cons_names, "a": cons_amounts})


func load_cons_items(text: String) -> bool:
	var parsed = JSON.parse_string(text)
	if not (parsed is Dictionary) or not (parsed.has("c") and parsed.has("a")):
		return false
	if not (parsed["c"] is Array) or not (parsed["a"] is Array):
		return false
	cons_names = _string_array(parsed["c"])
	cons_amounts = _int_array(parsed["a"])
	return true


static func _string_array(list) -> Array:
	var result: Array = []
	for value in list:
		result.append(TilBuciUtil.to_string_safe(value, ""))
	return result


static func _int_array(list) -> Array:
	var result: Array = []
	for value in list:
		result.append(TilBuciUtil.to_int(value, 0))
	return result


func summary() -> Dictionary:
	return {
		"items": items.size(),
		"cards": cards.size(),
		"chars": chars.size(),
		"dialogues": dialogues.size(),
		"key_items": key_items.size(),
		"consumables": cons_names.size(),
	}
