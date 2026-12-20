# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciMediaLoader
extends RefCounted
## Loads movie media from the imported movie folder at runtime.
##
## Imported movies live inside the project (res://) by default: pictures, audio
## and fonts use the Godot resource pipeline when available (so exports work);
## raw files (video, or a user:// custom root) are decoded directly. Only formats
## accepted by the media policy are handled; anything else returns null and is
## logged.

## Ogg page capture pattern ("OggS") and the Theora identification packet
## marker (0x80 "theora"). They are compared as bytes: the page header has
## zero bytes right after the capture pattern.
const OGGS_BYTES := [0x4F, 0x67, 0x67, 0x53]
const THEORA_BYTES := [0x74, 0x68, 0x65, 0x6F, 0x72, 0x61]
## Bytes read to find the codec header (the first Ogg page is a few KB).
const PROBE_BYTES := 8192
## Default texture cache budget (512 MB). Override with set_texture_budget()
## or the "tilbuci/texture_cache_mb" project setting; 0 disables eviction.
const DEFAULT_TEXTURE_BUDGET_BYTES := 512 * 1024 * 1024
const BUDGET_SETTING := "tilbuci/texture_cache_mb"

static var _textures: Dictionary = {}
static var _audio: Dictionary = {}
static var _fonts: Dictionary = {}
## path -> bool, result of the Ogg Theora signature probe.
static var _theora_probe: Dictionary = {}
## Hit/miss counters per cache, used by the benchmarks.
static var _stats: Dictionary = {
	"texture_hits": 0, "texture_misses": 0,
	"audio_hits": 0, "audio_misses": 0,
	"font_hits": 0, "font_misses": 0,
	"probe_hits": 0, "probe_misses": 0,
}
## Estimated bytes per texture path and the LRU tick of the last use.
static var _texture_bytes: Dictionary = {}
static var _texture_used: Dictionary = {}
static var _use_tick: int = 0
static var _texture_budget: int = DEFAULT_TEXTURE_BUDGET_BYTES
static var _audio_bytes: int = 0
static var _font_bytes: int = 0
static var _budget_configured: bool = false


## True when a movie file exists as a raw file or as an imported res:// resource.
static func path_exists(path: String) -> bool:
	if path.is_empty():
		return false
	return FileAccess.file_exists(path) or ResourceLoader.exists(path)


## Loads a res:// asset through Godot's resource pipeline (imported pictures,
## audio and fonts, including exported games). Other paths return null.
static func _load_resource(path: String) -> Resource:
	if path.begins_with("res://") and ResourceLoader.exists(path):
		return ResourceLoader.load(path)
	return null


static func load_texture(path: String) -> Texture2D:
	configure_budget()
	if path.is_empty():
		return null
	if _textures.has(path):
		_bump("texture_hits")
		_touch_texture(path)
		return _textures[path]
	_bump("texture_misses")
	var resource := _load_resource(path)
	if resource is Texture2D:
		_store_texture(path, resource as Texture2D)
		return resource
	if not FileAccess.file_exists(path):
		TilBuciLog.error("media", "Image not found", {"path": path})
		return null
	var image := Image.load_from_file(path)
	if image == null:
		TilBuciLog.error("media", "Failed to read image", {"path": path})
		return null
	var texture := ImageTexture.create_from_image(image)
	_store_texture(path, texture)
	return texture


static func _store_texture(path: String, texture: Texture2D) -> void:
	_textures[path] = texture
	_texture_bytes[path] = texture.get_width() * texture.get_height() * 4
	_touch_texture(path)
	trim_texture_cache(path)


## Resolves a picture file under media/picture, applying the movie's
## replace.setfile resolver when provided.
static func resolve_picture_path(movie, file: String,
		resolver: Callable = Callable()) -> String:
	if movie == null or file.is_empty():
		return ""
	var path: String = movie.media_dir().path_join("picture").path_join(file)
	if resolver.is_valid():
		var resolved = resolver.call(path)
		if resolved is String and not String(resolved).is_empty():
			path = String(resolved)
	return path


## Loads a picture from media/picture through the texture cache.
static func load_movie_picture(movie, file: String,
		resolver: Callable = Callable()) -> Texture2D:
	var path := resolve_picture_path(movie, file, resolver)
	if path.is_empty():
		return null
	return load_texture(path)


static func load_audio(path: String) -> AudioStream:
	if path.is_empty():
		return null
	if _audio.has(path):
		_bump("audio_hits")
		return _audio[path]
	_bump("audio_misses")
	var resource := _load_resource(path)
	if resource is AudioStream:
		_audio[path] = resource
		_audio_bytes += _file_size(path)
		return resource
	if not FileAccess.file_exists(path):
		TilBuciLog.error("media", "Audio not found", {"path": path})
		return null
	var buffer := FileAccess.get_file_as_bytes(path)
	if buffer.is_empty():
		TilBuciLog.error("media", "Empty audio", {"path": path})
		return null
	var extension := path.get_extension().to_lower()
	var stream: AudioStream = null
	match extension:
		"mp3":
			stream = AudioStreamMP3.load_from_buffer(buffer)
		"ogg":
			stream = AudioStreamOggVorbis.load_from_buffer(buffer)
		"wav":
			stream = AudioStreamWAV.load_from_buffer(buffer)
		_:
			TilBuciLog.error("media", "Audio format refused", {"path": path, "ext": extension})
			return null
	if stream == null:
		TilBuciLog.error("media", "Failed to decode audio", {"path": path})
		return null
	_audio[path] = stream
	_audio_bytes += buffer.size()
	return stream


static func load_font(path: String) -> Font:
	if path.is_empty():
		return null
	if _fonts.has(path):
		_bump("font_hits")
		return _fonts[path]
	_bump("font_misses")
	var resource := _load_resource(path)
	if resource is Font:
		_fonts[path] = resource
		_font_bytes += _file_size(path)
		return resource
	if not FileAccess.file_exists(path):
		TilBuciLog.warning("media", "Font not found", {"path": path})
		return null
	var font := FontFile.new()
	var error := font.load_dynamic_font(path)
	if error != OK:
		TilBuciLog.warning("media", "Font not supported by Godot", {"path": path, "error": error})
		return null
	_fonts[path] = font
	_font_bytes += _file_size(path)
	return font


## Some TilBuci movies keep ".mp4" on files that are actually Ogg Theora (the
## web player trusts the MIME type from the server). Godot loads the file by
## path, not by extension, so the container signature decides.
static func is_supported_video(path: String) -> bool:
	if path.is_empty():
		return false
	if path.get_extension().to_lower() == "ogv":
		return true
	return is_ogg_theora(path)


## True when the file is an Ogg container whose first packet is a Theora
## identification header (0x80 "theora"), regardless of the file extension.
static func is_ogg_theora(path: String) -> bool:
	if path.is_empty():
		return false
	if _theora_probe.has(path):
		_bump("probe_hits")
		return bool(_theora_probe[path])
	_bump("probe_misses")
	var result := false
	if FileAccess.file_exists(path):
		var file := FileAccess.open(path, FileAccess.READ)
		if file != null:
			if _matches_at(file.get_buffer(4), 0, OGGS_BYTES):
				result = _contains_bytes(file.get_buffer(PROBE_BYTES), THEORA_BYTES)
			file.close()
	_theora_probe[path] = result
	return result


static func _matches_at(bytes: PackedByteArray, start: int, pattern: Array) -> bool:
	if start < 0 or start + pattern.size() > bytes.size():
		return false
	for offset in pattern.size():
		if bytes[start + offset] != int(pattern[offset]):
			return false
	return true


static func _contains_bytes(bytes: PackedByteArray, pattern: Array) -> bool:
	var last := bytes.size() - pattern.size()
	if last < 0:
		return false
	for index in range(0, last + 1):
		if bytes[index] == int(pattern[0]) and _matches_at(bytes, index, pattern):
			return true
	return false


## Resolves a video path following the host lookup order:
## 1. a ".ogv" reference plays as-is;
## 2. a ".mp4" (or other non-ogv) reference prefers a sibling ".ogv" with the
##    same base name (for example "somos.mp4" with "somos.ogv");
## 3. without a companion, a refused extension is accepted when the file
##    itself is an Ogg Theora container under the misleading name;
## 4. otherwise the original path is returned and the caller reports the
##    unsupported video.
static func resolve_video_path(path: String) -> String:
	if path.is_empty():
		return path
	if path.get_extension().to_lower() == "ogv":
		return path
	var companion := path.get_basename() + ".ogv"
	if companion != path and path_exists(companion):
		return companion
	return path


static func load_video(path: String) -> VideoStream:
	var resolved := resolve_video_path(path)
	if not path_exists(resolved):
		TilBuciLog.error("media", "Video not found", {"path": resolved})
		return null
	if not is_supported_video(resolved):
		TilBuciLog.error("media", "Video refused; use Ogg Theora", {"path": resolved})
		return null
	if resolved != path:
		TilBuciLog.info("media", "Ogg Theora companion used", {
			"requested": path, "resolved": resolved,
		})
	var resource := _load_resource(resolved)
	if resource is VideoStream:
		return resource
	var stream := VideoStreamTheora.new()
	stream.file = resolved
	return stream


static func clear_cache() -> void:
	_textures.clear()
	_texture_bytes.clear()
	_texture_used.clear()
	_audio.clear()
	_fonts.clear()
	_theora_probe.clear()
	_audio_bytes = 0
	_font_bytes = 0
	reset_cache_stats()


## Cache counters (hits, misses, sizes and estimated bytes) for diagnostics.
static func cache_stats() -> Dictionary:
	var stats := _stats.duplicate()
	stats["textures"] = _textures.size()
	stats["texture_bytes"] = texture_cache_bytes()
	stats["texture_budget"] = _texture_budget
	stats["audio"] = _audio.size()
	stats["audio_bytes"] = _audio_bytes
	stats["fonts"] = _fonts.size()
	stats["font_bytes"] = _font_bytes
	stats["probes"] = _theora_probe.size()
	return stats


## Applies "tilbuci/texture_cache_mb" once (megabytes, 0 disables eviction).
static func configure_budget() -> void:
	if _budget_configured:
		return
	_budget_configured = true
	var megabytes := int(ProjectSettings.get_setting(BUDGET_SETTING, 512))
	_texture_budget = maxi(0, megabytes) * 1024 * 1024


## Texture cache budget in bytes; 0 disables the cache eviction. Returns how
## many entries were evicted to fit the new budget.
static func set_texture_budget(bytes: int) -> int:
	_budget_configured = true
	_texture_budget = maxi(0, bytes)
	return trim_texture_cache()


static func texture_cache_bytes() -> int:
	var total := 0
	for value in _texture_bytes.values():
		total += int(value)
	return total


## Drops least-recently-used texture entries until the budget fits. Evicting a
## cache entry does not free a texture still used by a payload (RefCounted keeps
## it alive); "keep" is never evicted (the texture just loaded). Returns how
## many entries were evicted.
static func trim_texture_cache(keep: String = "") -> int:
	var total := texture_cache_bytes()
	if _texture_budget <= 0 or total <= _texture_budget:
		return 0
	var candidates: Array[String] = []
	for path in _textures.keys():
		candidates.append(String(path))
	candidates.sort_custom(func(a: String, b: String) -> bool:
		return int(_texture_used.get(a, 0)) < int(_texture_used.get(b, 0)))
	var evicted := 0
	for path in candidates:
		if total <= _texture_budget:
			break
		if path == keep:
			continue
		total -= int(_texture_bytes.get(path, 0))
		_textures.erase(path)
		_texture_bytes.erase(path)
		_texture_used.erase(path)
		evicted += 1
	return evicted


static func _touch_texture(path: String) -> void:
	_use_tick += 1
	_texture_used[path] = _use_tick


static func _file_size(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return 0
	var size := int(file.get_length())
	file.close()
	return size


static func reset_cache_stats() -> void:
	for key in _stats.keys():
		_stats[key] = 0


static func _bump(key: String) -> void:
	_stats[key] = int(_stats.get(key, 0)) + 1


static func cache_sizes() -> Dictionary:
	return {"textures": _textures.size(), "audio": _audio.size(), "fonts": _fonts.size()}
