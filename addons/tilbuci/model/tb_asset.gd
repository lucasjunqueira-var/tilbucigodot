# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciAsset
extends RefCounted
## One asset inside a media collection (collection/[ID].json "assets" object).

const VARIANTS := [1, 2, 3, 4, 5]

var id: String = ""
var order: int = 0
var name: String = ""
var type: String = ""
var time: float = 0.0
var action: String = ""
var frames: int = 1
var frame_time: int = 100
var file: Dictionary = {}


static func from_dict(asset_id: String, data) -> TilBuciAsset:
	var asset := TilBuciAsset.new()
	asset.id = asset_id
	if not (data is Dictionary):
		return asset
	asset.order = TilBuciUtil.to_int(data.get("order", 0), 0)
	asset.name = TilBuciUtil.to_string_safe(data.get("name", ""), "")
	asset.type = TilBuciUtil.to_string_safe(data.get("type", ""), "")
	asset.time = TilBuciUtil.to_float(data.get("time", 0.0), 0.0)
	asset.action = TilBuciUtil.to_string_safe(data.get("action", ""), "")
	asset.frames = maxi(1, TilBuciUtil.to_int(data.get("frames", 1), 1))
	asset.frame_time = TilBuciUtil.to_int(data.get("frtime", 100), 100)
	var raw_file = data.get("file", {})
	if raw_file is Dictionary:
		asset.file = raw_file
	elif raw_file is String:
		asset.file = {"@1": raw_file}
	return asset


## Returns the raw content for an "@1".."@5" variant, falling back to "@1".
func content_for(variant: int = 1) -> String:
	var key := "@%d" % variant
	if file.has(key):
		return TilBuciUtil.to_string_safe(file[key], "")
	if file.has("@1"):
		return TilBuciUtil.to_string_safe(file["@1"], "")
	for candidate in file.keys():
		return TilBuciUtil.to_string_safe(file[candidate], "")
	return ""


## Media path relative to its type folder (media/<type>/<path>).
func media_path(variant: int = 1) -> String:
	return content_for(variant)


## Shape description parsed from the inline JSON payload.
func shape_data(variant: int = 1) -> Dictionary:
	return TilBuciUtil.to_dictionary(content_for(variant))


func is_shape() -> bool:
	return type == "shape"


func is_paragraph() -> bool:
	return type == "paragraph"


func has_file() -> bool:
	return not file.is_empty()
