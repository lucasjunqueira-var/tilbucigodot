# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciContraptions
extends RefCounted
## Parsed contraptions.json.
##
## Only the groups used by the godot-core profile are typed; the others are
## kept as raw arrays so later phases can add them without breaking parsing.

var backgrounds: Dictionary = {}
var covers: Dictionary = {}
var musics: Dictionary = {}
var sounds: Dictionary = {}
var interfaces: Dictionary = {}
var menus: Dictionary = {}
var messages: Dictionary = {}
var targets: Dictionary = {}
## Narrative decision flow (contraptions.json "dflow", one entry with id
## "dflow" in the fixtures).
var dflows: Dictionary = {}
## Narrative contraptions: "inv" (inventory) and "bs" (card battle).
var inventories: Dictionary = {}
var battles: Dictionary = {}
## Form contraptions (contraptions.json "forms"), keyed by id. Each entry has
## "id" and "elem" (the native form controls).
var forms: Dictionary = {}
var raw: Dictionary = {}


static func from_dict(data) -> TilBuciContraptions:
	var contraptions := TilBuciContraptions.new()
	if not (data is Dictionary):
		return contraptions
	contraptions.raw = data
	contraptions.backgrounds = _index_by_id(data.get("backgrounds", []))
	contraptions.covers = _index_by_id(data.get("covers", []))
	contraptions.musics = _index_media(data.get("musics", []))
	contraptions.sounds = _index_media(data.get("sounds", []))
	contraptions.menus = _index_by_id(data.get("menus", []))
	contraptions.dflows = _index_by_id(data.get("dflow", []))
	contraptions.messages = _index_by_id(data.get("messages", []))
	contraptions.interfaces = _index_interfaces(data.get("interf", []))
	contraptions.targets = _index_by_id(data.get("targets", []))
	contraptions.inventories = _index_by_id(data.get("inv", []))
	contraptions.battles = _index_by_id(data.get("bs", []))
	contraptions.forms = _index_forms(data.get("forms", []))
	return contraptions


static func load_from_file(path: String) -> TilBuciContraptions:
	if not FileAccess.file_exists(path):
		return TilBuciContraptions.new()
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		TilBuciLog.warning("contraptions", "Invalid contraptions.json", {"path": path})
		return TilBuciContraptions.new()
	return from_dict(parsed)


static func _index_by_id(list) -> Dictionary:
	var result: Dictionary = {}
	if not (list is Array):
		return result
	for entry in list:
		if not (entry is Dictionary):
			continue
		var entry_id := TilBuciUtil.to_string_safe(entry.get("id", ""), "")
		if entry_id.is_empty():
			continue
		result[entry_id] = entry
	return result


static func _index_media(list) -> Dictionary:
	var result: Dictionary = {}
	if not (list is Array):
		return result
	for entry in list:
		if not (entry is Dictionary):
			continue
		var entry_id := TilBuciUtil.to_string_safe(entry.get("id", ""), "")
		if entry_id.is_empty():
			continue
		result[entry_id] = TilBuciUtil.to_string_safe(entry.get("media", ""), "")
	return result


static func _index_interfaces(list) -> Dictionary:
	var result: Dictionary = {}
	if not (list is Array):
		return result
	for entry in list:
		if not (entry is Dictionary):
			continue
		var entry_id := TilBuciUtil.to_string_safe(entry.get("id", ""), "")
		if entry_id.is_empty():
			continue
		result[entry_id] = TilBuciUtil.to_array(entry.get("elem", []))
	return result


## FormContraption.load() only accepts entries with both "id" and "elem".
static func _index_forms(list) -> Dictionary:
	var result: Dictionary = {}
	if not (list is Array):
		return result
	for entry in list:
		if not (entry is Dictionary):
			continue
		var entry_id := TilBuciUtil.to_string_safe(entry.get("id", ""), "")
		if entry_id.is_empty() or not entry.has("elem"):
			continue
		result[entry_id] = entry
	return result


func has_background(background_id: String) -> bool:
	return backgrounds.has(background_id)


func background(background_id: String) -> Dictionary:
	var entry = backgrounds.get(background_id, {})
	return entry if entry is Dictionary else {}


func has_cover(cover_id: String) -> bool:
	return covers.has(cover_id)


func cover(cover_id: String) -> Dictionary:
	var entry = covers.get(cover_id, {})
	return entry if entry is Dictionary else {}


func has_menu(menu_id: String) -> bool:
	return menus.has(menu_id)


func menu(menu_id: String) -> Dictionary:
	var entry = menus.get(menu_id, {})
	return entry if entry is Dictionary else {}


func has_interface(interface_id: String) -> bool:
	return interfaces.has(interface_id)


func interface_elements(interface_id: String) -> Array:
	return TilBuciUtil.to_array(interfaces.get(interface_id, []))


func has_target(target_id: String) -> bool:
	return targets.has(target_id)


func target(target_id: String) -> Dictionary:
	var entry = targets.get(target_id, {})
	return entry if entry is Dictionary else {}


func has_form(form_id: String) -> bool:
	return forms.has(form_id)


func form(form_id: String) -> Dictionary:
	var entry = forms.get(form_id, {})
	return entry if entry is Dictionary else {}


func form_elements(form_id: String) -> Array:
	return TilBuciUtil.to_array(form(form_id).get("elem", []))


func music(media_id: String) -> String:
	return TilBuciUtil.to_string_safe(musics.get(media_id, ""), "")


func sound(media_id: String) -> String:
	return TilBuciUtil.to_string_safe(sounds.get(media_id, ""), "")


func has_dflow(dflow_id: String) -> bool:
	return dflows.has(dflow_id)


## Configuration dictionary for a decision flow id (empty when absent).
func dflow(dflow_id: String) -> Dictionary:
	var entry = dflows.get(dflow_id, {})
	return entry if entry is Dictionary else {}


## Inventory contraption by id; falls back to the first declared entry (the
## Haxe player addresses it as inv["inv"]).
func has_inventory(inventory_id: String = "inv") -> bool:
	return not inventory(inventory_id).is_empty()


func inventory(inventory_id: String = "inv") -> Dictionary:
	return _first_entry(inventories, inventory_id)


func has_battle(battle_id: String = "bs") -> bool:
	return not battle(battle_id).is_empty()


func battle(battle_id: String = "bs") -> Dictionary:
	return _first_entry(battles, battle_id)


static func _first_entry(entries: Dictionary, entry_id: String) -> Dictionary:
	if entries.has(entry_id):
		var direct = entries[entry_id]
		if direct is Dictionary:
			return direct
	if entries.is_empty():
		return {}
	var first = entries.values()[0]
	return first if first is Dictionary else {}


func summary() -> Dictionary:
	return {
		"backgrounds": backgrounds.size(),
		"covers": covers.size(),
		"musics": musics.size(),
		"sounds": sounds.size(),
		"interfaces": interfaces.size(),
		"menus": menus.size(),
		"messages": messages.size(),
		"targets": targets.size(),
		"dflows": dflows.size(),
		"inventories": inventories.size(),
		"battles": battles.size(),
		"forms": forms.size(),
	}
