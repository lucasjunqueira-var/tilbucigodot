# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciMovie
extends RefCounted
## Parsed TilBuci movie (the folder holding movie.json).

var dir: String = ""
var error: String = ""
var raw: Dictionary = {}

var version: int = 0
var id: String = ""
var author: String = ""
var copyright: String = ""
var copyleft: String = ""
var title: String = ""
var description: String = ""
var tags: Array = []
var favicon: String = ""
var image: String = ""
var key: String = ""
var fallback: String = ""
var identify: bool = false
var start_scene: String = ""
var acstart: Array = []
var scstart: Array = []
var screen: TilBuciScreen = TilBuciScreen.new()
var time: float = 1.0
var origin: String = "center"
var animation: String = "linear"
var highlight: String = ""
## Parsed movie.json "highlight" colour (transparent = disabled).
var highlight_color: Color = Color(0.0, 0.0, 0.0, 0.0)
var loading_icon: String = ""
var encrypted: bool = false
var fonts: Array = []
var style: String = ""
var actions: Dictionary = {}
var theme: String = ""
var inputs: Dictionary = {}
var texts: Array = []
var numbers: Array = []
var flags: Array = []
var plugins: Dictionary = {}
var strings: Dictionary = {}

var _scenes: Dictionary = {}
var _collections: Dictionary = {}


static func load_from_dir(movie_dir: String) -> TilBuciMovie:
	var movie := TilBuciMovie.new()
	movie.dir = movie_dir
	var movie_json := movie_dir.path_join("movie.json")
	if not FileAccess.file_exists(movie_json):
		movie.error = "movie_json_missing"
		TilBuciLog.error("model", "movie.json not found", {"dir": movie_dir})
		return movie
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(movie_json))
	if not (parsed is Dictionary):
		movie.error = "movie_json_invalid"
		TilBuciLog.error("model", "Invalid movie.json", {"path": movie_json})
		return movie

	movie.raw = TilBuciVersionAdapter.normalize(parsed)
	var data: Dictionary = movie.raw

	movie.version = TilBuciUtil.to_int(data.get("version", 0), 0)
	movie.id = TilBuciUtil.to_string_safe(data.get("id", ""), "")
	movie.author = TilBuciUtil.to_string_safe(data.get("author", ""), "")
	movie.copyright = TilBuciUtil.to_string_safe(data.get("copyright", ""), "")
	movie.copyleft = TilBuciUtil.to_string_safe(data.get("copyleft", ""), "")
	movie.title = TilBuciUtil.to_string_safe(data.get("title", ""), "")
	movie.description = TilBuciUtil.to_string_safe(data.get("description", ""), "")
	movie.tags = TilBuciUtil.to_array(data.get("tags", []))
	movie.favicon = TilBuciUtil.to_string_safe(data.get("favicon", ""), "")
	movie.image = TilBuciUtil.to_string_safe(data.get("image", ""), "")
	movie.key = TilBuciUtil.to_string_safe(data.get("key", ""), "")
	movie.fallback = TilBuciUtil.to_string_safe(data.get("fallback", ""), "")
	movie.identify = TilBuciUtil.to_bool(data.get("identify", false), false)
	movie.start_scene = TilBuciUtil.to_string_safe(data.get("start", ""), "")
	movie.acstart = TilBuciActionList.parse(data.get("acstart", ""))
	movie.scstart = TilBuciActionList.parse(data.get("scstart", ""))
	movie.screen = TilBuciScreen.from_dict(data.get("screen", {}))
	movie.time = TilBuciUtil.to_float(data.get("time", 1.0), 1.0)
	movie.origin = TilBuciUtil.to_string_safe(data.get("origin", "center"), "center")
	movie.animation = TilBuciUtil.to_string_safe(data.get("animation", "linear"), "linear")
	movie.highlight = TilBuciUtil.to_string_safe(data.get("highlight", ""), "")
	movie.highlight_color = _parse_highlight_color(data.get("highlight", ""))
	movie.loading_icon = TilBuciUtil.to_string_safe(data.get("loadingic", ""), "")
	movie.encrypted = TilBuciUtil.to_bool(data.get("encrypted", false), false)
	movie.fonts = TilBuciUtil.to_array(data.get("fonts", []))
	movie.style = TilBuciUtil.to_string_safe(data.get("style", ""), "")
	# Haxe MovieData.actions is an array of {name, ac} (loaded into
	# GlobalPlayer.mvActions). Older exports may already use a name -> ac map.
	movie.actions = _parse_named_actions(data.get("actions", []))
	movie.theme = TilBuciUtil.to_string_safe(data.get("theme", ""), "")
	movie.inputs = TilBuciUtil.to_dictionary(data.get("inputs", {}))
	movie.texts = TilBuciUtil.to_array(data.get("texts", []))
	movie.numbers = TilBuciUtil.to_array(data.get("numbers", []))
	movie.flags = TilBuciUtil.to_array(data.get("flags", []))
	movie.plugins = TilBuciUtil.to_dictionary(data.get("plugins", {}))

	if movie.id.is_empty():
		movie.id = movie_dir.get_file()
		TilBuciLog.warning("model", "movie.json without id; using the folder name", {"id": movie.id})

	movie._load_strings()
	if movie.identify or not movie.key.is_empty():
		TilBuciLog.warning("model", "Movie uses unsupported server features", {
			"identify": movie.identify,
			"key": not movie.key.is_empty(),
			"fallback": movie.fallback,
		})
	TilBuciLog.info("model", "Movie loaded", {
		"id": movie.id,
		"version": movie.version,
		"screen": "%dx%d" % [movie.screen.big, movie.screen.small],
	})
	return movie


func media_dir() -> String:
	return dir.path_join("media")


## True when movie.json defines a usable highlight colour.
func has_highlight() -> bool:
	return highlight_color.a > 0.0


## Haxe parses movie.json.highlight with Std.parseInt() and passes the integer
## to GlowFilter; empty or invalid values disable the highlight.
static func _parse_highlight_color(value) -> Color:
	if value == null:
		return Color(0.0, 0.0, 0.0, 0.0)
	if value is String and String(value).strip_edges().is_empty():
		return Color(0.0, 0.0, 0.0, 0.0)
	var parsed := TilBuciUtil.parse_color(value, Color(0.0, 0.0, 0.0, 0.0))
	if parsed.a <= 0.0:
		return Color(0.0, 0.0, 0.0, 0.0)
	parsed.a = 1.0
	return parsed


func scene_path(scene_id: String) -> String:
	return dir.path_join("scene").path_join(scene_id + ".json")


func collection_path(collection_id: String) -> String:
	return dir.path_join("collection").path_join(collection_id + ".json")


func has_scene(scene_id: String) -> bool:
	return not scene_id.is_empty() and FileAccess.file_exists(scene_path(scene_id))


## Loads (and caches) a scene. Returns null when the scene file is missing.
func scene(scene_id: String) -> TilBuciScene:
	if _scenes.has(scene_id):
		return _scenes[scene_id]
	var path := scene_path(scene_id)
	if not FileAccess.file_exists(path):
		TilBuciLog.error("model", "Scene not found", {"scene": scene_id, "path": path})
		return null
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		TilBuciLog.error("model", "Invalid scene JSON", {"path": path})
		return null
	var loaded := TilBuciScene.from_dict(parsed)
	if loaded.id.is_empty():
		loaded.id = scene_id
	_scenes[scene_id] = loaded
	return loaded


## Loads (and caches) a collection. Returns null when the file is missing.
func collection(collection_id: String) -> TilBuciCollection:
	if _collections.has(collection_id):
		return _collections[collection_id]
	var path := collection_path(collection_id)
	if not FileAccess.file_exists(path):
		TilBuciLog.error("model", "Collection not found", {"collection": collection_id, "path": path})
		return null
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		TilBuciLog.error("model", "Invalid collection JSON", {"path": path})
		return null
	var loaded := TilBuciCollection.from_dict(parsed)
	if loaded.id.is_empty():
		loaded.id = collection_id
	_collections[collection_id] = loaded
	return loaded


func scene_ids() -> PackedStringArray:
	return _json_ids_in("scene")


func collection_ids() -> PackedStringArray:
	return _json_ids_in("collection")


## Named actions declared in movie.json ("actions": [{name, ac}, ...]).
func named_action(action_name: String) -> Array:
	if actions.has(action_name):
		return TilBuciActionList.parse(actions[action_name])
	TilBuciLog.warning("model", "Named action not found", {"name": action_name})
	return []


func named_action_names() -> PackedStringArray:
	var names := PackedStringArray()
	for key_name in actions.keys():
		names.append(String(key_name))
	return names


## Input mapping from movie.json ("keyup": "up", "swiperight": "right").
func input_action(event_name: String) -> String:
	return TilBuciUtil.to_string_safe(inputs.get(event_name, ""), "")


## Reads movie.json "actions": [{ "name": "...", "ac": "..." }, ...] into a
## name -> action dictionary (GlobalPlayer.mvActions in the Haxe player).
static func _parse_named_actions(value) -> Dictionary:
	var result := {}
	if value is Dictionary:
		for key_name in value.keys():
			result[String(key_name)] = value[key_name]
		return result
	for entry in TilBuciUtil.to_array(value):
		if not (entry is Dictionary):
			continue
		var action_name := TilBuciUtil.to_string_safe(entry.get("name", ""), "")
		if action_name.is_empty():
			continue
		result[action_name] = entry.get("ac", "")
	return result


func clear_cache() -> void:
	_scenes.clear()
	_collections.clear()


func _load_strings() -> void:
	var path := dir.path_join("strings.json")
	if not FileAccess.file_exists(path):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		strings = parsed


func _json_ids_in(subfolder: String) -> PackedStringArray:
	var ids := PackedStringArray()
	var path := dir.path_join(subfolder)
	var dir_access := DirAccess.open(path)
	if dir_access == null:
		return ids
	dir_access.list_dir_begin()
	var name := dir_access.get_next()
	while name != "":
		if not dir_access.current_is_dir() and name.to_lower().ends_with(".json"):
			ids.append(name.get_basename())
		name = dir_access.get_next()
	dir_access.list_dir_end()
	ids.sort()
	return ids
