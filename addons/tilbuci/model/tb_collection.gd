# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciCollection
extends RefCounted
## Media collection (collection/[ID].json).

var id: String = ""
var movie: String = ""
var name: String = ""
var transition: String = "alpha"
var time: float = 0.0
var assets: Dictionary = {}


static func from_dict(data) -> TilBuciCollection:
	var collection := TilBuciCollection.new()
	if not (data is Dictionary):
		return collection
	collection.id = TilBuciUtil.to_string_safe(data.get("id", ""), "")
	collection.movie = TilBuciUtil.to_string_safe(data.get("movie", ""), "")
	collection.name = TilBuciUtil.to_string_safe(data.get("name", ""), "")
	collection.transition = TilBuciUtil.to_string_safe(data.get("transition", "alpha"), "alpha")
	collection.time = TilBuciUtil.to_float(data.get("time", 0.0), 0.0)
	var raw_assets = data.get("assets", {})
	if raw_assets is Dictionary:
		for asset_id in raw_assets.keys():
			collection.assets[String(asset_id)] = TilBuciAsset.from_dict(
					String(asset_id), raw_assets[asset_id])
	return collection


func asset(asset_id: String) -> TilBuciAsset:
	if assets.has(asset_id):
		return assets[asset_id]
	return null


func asset_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for key in assets.keys():
		ids.append(String(key))
	return ids


## Asset ids sorted by their "order" field, the order used by instance.next/previous.
func sorted_asset_ids() -> PackedStringArray:
	var sorted: Array = []
	for key in assets.keys():
		sorted.append(assets[key])
	sorted.sort_custom(func(a: TilBuciAsset, b: TilBuciAsset) -> bool:
		return a.order < b.order
		)
	var ids := PackedStringArray()
	for item in sorted:
		ids.append(item.id)
	return ids
