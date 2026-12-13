# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciCoverContraption
extends TextureRect
## Cover contraption: a full-screen image above the scene content.
##
## Covers are used for splash/loading screens. When the entry declares
## "click": true the cover also absorbs pointer input, keeping the scene
## beneath from reacting (same behaviour as the Haxe player).

var cover_id: String = ""
var hold_click: bool = false
var landscape_texture: Texture2D
var portrait_texture: Texture2D


func _ready() -> void:
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	# Visibility is controlled by show_for()/clear(); _ready() may run after the
	# cover action has already been executed.
	_apply_mouse_filter()


## Loads the images declared in a covers entry of contraptions.json.
func load_entry(entry: Dictionary, movie: TilBuciMovie, resolver: Callable = Callable()) -> bool:
	clear()
	if movie == null:
		return false
	cover_id = TilBuciUtil.to_string_safe(entry.get("id", ""), "")
	hold_click = TilBuciUtil.to_bool(entry.get("click", false), false)
	landscape_texture = _load_texture(movie,
			TilBuciUtil.to_string_safe(entry.get("landscape", ""), ""), resolver)
	portrait_texture = _load_texture(movie,
			TilBuciUtil.to_string_safe(entry.get("portrait", ""), ""), resolver)
	if landscape_texture == null and portrait_texture == null:
		TilBuciLog.warning("contraptions", "Cover has no valid images", {"id": cover_id})
		return false
	_apply_mouse_filter()
	return true


## Shows the cover suited to the orientation, filling the movie screen.
func show_for(orientation: String, big: int, small: int) -> bool:
	var chosen: Texture2D = null
	var target := Vector2.ZERO
	if orientation == "vertical":
		chosen = portrait_texture if portrait_texture != null else landscape_texture
		target = Vector2(small, big)
	else:
		chosen = landscape_texture if landscape_texture != null else portrait_texture
		target = Vector2(big, small)
	if chosen == null:
		return false
	texture = chosen
	position = Vector2.ZERO
	size = target
	visible = true
	return true


func clear() -> void:
	cover_id = ""
	hold_click = false
	landscape_texture = null
	portrait_texture = null
	texture = null
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _apply_mouse_filter() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP if hold_click else Control.MOUSE_FILTER_IGNORE


func _load_texture(movie: TilBuciMovie, file: String, resolver: Callable) -> Texture2D:
	if file.is_empty():
		return null
	var path := movie.media_dir().path_join("picture").path_join(file)
	if resolver.is_valid():
		var resolved = resolver.call(path)
		if resolved is String and not String(resolved).is_empty():
			path = String(resolved)
	return TilBuciMediaLoader.load_texture(path)
