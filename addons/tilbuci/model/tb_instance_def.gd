# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciInstanceDef
extends RefCounted
## One instance inside a keyframe (name -> definition in scene/[ID].json).

var name: String = ""
var collection: String = ""
var asset: String = ""
var action: String = ""
var action_over: String = ""
var timed_action: String = ""
var play: bool = true
var focus: bool = false
var alt_text: String = ""
var horizontal: TilBuciLayout
var vertical: TilBuciLayout


static func from_dict(instance_name: String, data) -> TilBuciInstanceDef:
	var definition := TilBuciInstanceDef.new()
	definition.name = instance_name
	if not (data is Dictionary):
		definition.horizontal = TilBuciLayout.new()
		definition.vertical = TilBuciLayout.new()
		return definition
	definition.collection = TilBuciUtil.to_string_safe(data.get("collection", ""), "")
	definition.asset = TilBuciUtil.to_string_safe(data.get("asset", ""), "")
	definition.action = TilBuciUtil.to_string_safe(data.get("action", ""), "")
	definition.action_over = TilBuciUtil.to_string_safe(data.get("actionover", ""), "")
	definition.timed_action = TilBuciUtil.to_string_safe(data.get("timedac", ""), "")
	definition.play = TilBuciUtil.to_bool(data.get("play", true), true)
	definition.focus = TilBuciUtil.to_bool(data.get("focus", false), false)
	definition.alt_text = TilBuciUtil.to_string_safe(data.get("alttext", ""), "")
	definition.horizontal = TilBuciLayout.from_dict(data.get("horizontal", {}))
	definition.vertical = TilBuciLayout.from_dict(data.get("vertical", {}))
	return definition


## orientation is "horizontal" or "vertical".
func layout(orientation: String) -> TilBuciLayout:
	if orientation == "vertical":
		return vertical
	return horizontal


func action_list() -> Array:
	return TilBuciActionList.parse(action)


func action_over_list() -> Array:
	return TilBuciActionList.parse(action_over)


func timed_action_list() -> Array:
	return TilBuciActionList.parse(timed_action)
