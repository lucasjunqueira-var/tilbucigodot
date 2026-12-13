# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciScene
extends RefCounted
## Movie scene (scene/[ID].json).

var id: String = ""
var title: String = ""
var movie: String = ""
var about: String = ""
var image: String = ""
var static_scene: bool = false
var navigation: Dictionary = {}
var dflow: Array = []
var collections: PackedStringArray = PackedStringArray()
var loop: int = 0
var acstart: Array = []
var ackeyframes: Array = []
var keyframes: Array = []


static func from_dict(data) -> TilBuciScene:
	var scene := TilBuciScene.new()
	if not (data is Dictionary):
		return scene
	scene.id = TilBuciUtil.to_string_safe(data.get("id", ""), "")
	scene.title = TilBuciUtil.to_string_safe(data.get("title", ""), "")
	scene.movie = TilBuciUtil.to_string_safe(data.get("movie", ""), "")
	scene.about = TilBuciUtil.to_string_safe(data.get("about", ""), "")
	scene.image = TilBuciUtil.to_string_safe(data.get("image", ""), "")
	scene.static_scene = TilBuciUtil.to_bool(data.get("staticsc", false), false)
	scene.navigation = TilBuciUtil.to_dictionary(data.get("navigation", {}))
	scene.dflow = TilBuciUtil.to_array(data.get("dflow", []))
	scene.loop = TilBuciUtil.to_int(data.get("loop", 0), 0)

	var raw_collections = data.get("collections", [])
	if raw_collections is Array:
		for collection_id in raw_collections:
			scene.collections.append(TilBuciUtil.to_string_safe(collection_id, ""))

	scene.acstart = TilBuciActionList.parse(data.get("acstart", ""))

	var raw_ackeyframes = data.get("ackeyframes", [])
	if raw_ackeyframes is Array:
		for entry in raw_ackeyframes:
			scene.ackeyframes.append(TilBuciActionList.parse(entry))

	var raw_keyframes = data.get("keyframes", [])
	if raw_keyframes is Array:
		for entry in raw_keyframes:
			if entry is Dictionary:
				scene.keyframes.append(entry)
			else:
				scene.keyframes.append({})
	return scene


func keyframe_count() -> int:
	return keyframes.size()


## Returns the keyframe dictionary (instance name -> definition) at index.
func keyframe(index: int) -> Dictionary:
	if index < 0 or index >= keyframes.size():
		return {}
	var entry = keyframes[index]
	if entry is Dictionary:
		return entry
	return {}


func instance_names(index: int) -> PackedStringArray:
	var names := PackedStringArray()
	for key in keyframe(index).keys():
		names.append(String(key))
	return names


func instance_definition(instance_name: String, index: int) -> TilBuciInstanceDef:
	var frame := keyframe(index)
	if not frame.has(instance_name):
		return null
	return TilBuciInstanceDef.from_dict(instance_name, frame[instance_name])


func keyframe_actions(index: int) -> Array:
	if index < 0 or index >= ackeyframes.size():
		return []
	return ackeyframes[index]


## True when at least one decision-flow choice has a label and a target.
func has_dflow() -> bool:
	for option in dflow:
		if not (option is Array) or option.size() < 2:
			continue
		if not String(option[0]).is_empty() and not String(option[1]).is_empty():
			return true
	return false


func navigation_target(direction: String) -> String:
	return TilBuciUtil.to_string_safe(navigation.get(direction, ""), "")


func has_navigation(direction: String) -> bool:
	return not navigation_target(direction).is_empty()
