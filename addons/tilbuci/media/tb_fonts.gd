# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciFonts
extends RefCounted
## Font resolution for TilBuci text instances.
##
## TilBuci stores the font family in each instance layout as "textFont". Four
## families ship with the editor and are embedded here as OTF resources, so
## exported games never depend on system-installed fonts:
##
##   Liberation Serif  -> fonts/liberationserif.otf
##   Libra Sans        -> fonts/librasans.otf
##   Roboto Sans       -> fonts/roboto.otf
##   Averia Serif GWF  -> fonts/averiaserifgwf.otf
##
## A movie can override a name or add new families through movie.json "fonts"
## ({"name": "...", "file": "media/font/..."}), exactly as documented. The
## movie entry always wins; if its file cannot be loaded, the embedded family
## with the same name is used (when it exists) and a warning is logged.

const FONT_DIR := "res://addons/tilbuci/fonts/"
const BUILTIN_FILES := {
	"liberation serif": "liberationserif.otf",
	"libra sans": "librasans.otf",
	"roboto sans": "roboto.otf",
	"averia serif gwf": "averiaserifgwf.otf",
}

static var _builtin_cache: Dictionary = {}
## Key: movie dir + normalized name. Null entries mean "movie has no such font".
static var _movie_cache: Dictionary = {}
## Names already reported as unknown, to avoid one warning per text instance.
static var _warned: Dictionary = {}


## Normalizes a family name: trimmed, lower case and single spaces.
static func normalize(font_name: String) -> String:
	var normalized := font_name.strip_edges().to_lower()
	while normalized.contains("  "):
		normalized = normalized.replace("  ", " ")
	return normalized


## Family names of the embedded fonts, in a stable order.
static func builtin_names() -> PackedStringArray:
	return PackedStringArray([
		"Liberation Serif", "Libra Sans", "Roboto Sans", "Averia Serif GWF",
	])


## True when the family is one of the four embedded TilBuci fonts.
static func is_builtin(font_name: String) -> bool:
	return BUILTIN_FILES.has(normalize(font_name))


## Resolves the family named by a layout "textFont".
##
## Returns null when neither the movie nor the embedded set has the family;
## the caller then keeps Godot's default font. "sans"/"_sans" are the editor's
## neutral defaults and intentionally resolve to null (Godot default), matching
## the current text rendering for movies that do not pick a family.
static func resolve(movie: TilBuciMovie, font_name: String) -> Font:
	var key := normalize(font_name)
	if key.is_empty():
		return null
	var custom := _resolve_movie_font(movie, key)
	if custom != null:
		return custom
	var builtin := _resolve_builtin(key)
	if builtin == null and key != "sans" and key != "_sans":
		_warn_unknown(font_name)
	return builtin


static func _resolve_builtin(key: String) -> Font:
	if not BUILTIN_FILES.has(key):
		return null
	if _builtin_cache.has(key):
		return _builtin_cache[key]
	var path := FONT_DIR + String(BUILTIN_FILES[key])
	var font := load(path) as Font
	if font == null:
		TilBuciLog.error("fonts", "Built-in font failed to load", {"name": key, "path": path})
		return null
	_builtin_cache[key] = font
	return font


static func _resolve_movie_font(movie: TilBuciMovie, key: String) -> Font:
	if movie == null:
		return null
	var cache_key := movie.dir + "|" + key
	if _movie_cache.has(cache_key):
		return _movie_cache[cache_key]
	for entry in movie.fonts:
		if not (entry is Dictionary):
			continue
		var entry_name := normalize(TilBuciUtil.to_string_safe(entry.get("name", ""), ""))
		var file := TilBuciUtil.to_string_safe(entry.get("file", ""), "")
		var file_key := normalize(file.get_file().get_basename())
		if entry_name != key and file_key != key:
			continue
		if not file.is_empty():
			var path := movie.media_dir().path_join("font").path_join(file)
			var font := TilBuciMediaLoader.load_font(path)
			if font != null:
				_movie_cache[cache_key] = font
				return font
			TilBuciLog.warning("fonts", "Movie font unavailable; using the default one", {
				"name": entry.get("name", ""),
				"file": path,
			})
		break
	_movie_cache[cache_key] = null
	return null


static func _warn_unknown(font_name: String) -> void:
	var key := normalize(font_name)
	if _warned.has(key):
		return
	_warned[key] = true
	TilBuciLog.warning("fonts", "Font not found; Godot uses the default font", {
		"font": font_name,
	})
