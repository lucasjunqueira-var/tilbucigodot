# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciMediaValidator
extends RefCounted
## Checks a movie folder against the media policy of the Godot add-on.
##
## Policy: no transcoding. The author of
## the movie is responsible for exporting media in a format Godot can load, so
## this validator only reports what is refused and why.

const ERROR := 2
const WARNING := 1
const INFO := 0

const MediaLoader := preload("res://addons/tilbuci/media/tb_media_loader.gd")

const PICTURE_OK := ["png", "jpg", "jpeg", "webp", "svg"]
const AUDIO_OK := ["mp3", "ogg", "wav"]
const VIDEO_OK := ["ogv"]
const FONT_OK := ["ttf", "otf", "woff", "woff2"]

const PICTURE_REFUSED := ["gif", "bmp", "tiff", "tif", "ico"]
const AUDIO_REFUSED := ["m4a", "aac", "wma", "flac", "opus", "aiff"]
const VIDEO_REFUSED := ["mp4", "webm", "mov", "mkv", "avi", "wmv"]
const HTML_EXT := ["html", "htm"]

const MEDIA_FOLDERS := [
	"audio", "dialogues", "embed", "font", "html", "picture",
	"snippets", "spritemap", "strings", "video",
]


## Returns: ok, blocked, movie_dir, issues, counts.
## Options: {"gif_severity": int} - defaults to WARNING.
static func validate(movie_dir: String, options: Dictionary = {}) -> Dictionary:
	var report: Dictionary = {
		"ok": false,
		"blocked": false,
		"movie_dir": movie_dir,
		"issues": [],
		"counts": {"error": 0, "warning": 0, "info": 0},
	}
	if movie_dir.is_empty() or not DirAccess.dir_exists_absolute(
			ProjectSettings.globalize_path(movie_dir)):
		_add(report, ERROR, "folder", movie_dir, "movie_folder_missing", "Movie folder not found")
		return report
	if not FileAccess.file_exists(movie_dir.path_join("movie.json")):
		_add(report, ERROR, "folder", movie_dir, "movie_json_missing", "movie.json not found")
		return report

	var media_dir := movie_dir.path_join("media")
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(media_dir)):
		_scan_media(media_dir, media_dir, report, options)
	else:
		_add(report, INFO, "media", media_dir, "media_folder_absent", "Movie has no media folder")

	_check_declared_fonts(movie_dir.path_join("movie.json"), media_dir, report)

	var counts: Dictionary = report["counts"]
	report["blocked"] = int(counts["error"]) > 0
	report["ok"] = not bool(report["blocked"])
	TilBuciLog.info("media", "Media validation finished", {
		"movie_dir": movie_dir,
		"errors": counts["error"],
		"warnings": counts["warning"],
		"infos": counts["info"],
	})
	return report


static func summary_lines(report: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	var counts: Dictionary = report.get("counts", {})
	lines.append("Errors: %d | Warnings: %d | Info: %d" % [
		int(counts.get("error", 0)), int(counts.get("warning", 0)), int(counts.get("info", 0))
	])
	for issue in report.get("issues", []):
		lines.append("%s [%s] %s (%s)" % [
			_severity_label(int(issue.get("severity", INFO))),
			issue.get("kind", ""),
			issue.get("path", ""),
			issue.get("message", ""),
		])
	return lines


static func _scan_media(media_root: String, current_dir: String,
		report: Dictionary, options: Dictionary) -> void:
	var dir := DirAccess.open(current_dir)
	if dir == null:
		_add(report, WARNING, "media", current_dir, "media_unreadable", "Could not open the folder")
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name == "." or name == "..":
			name = dir.get_next()
			continue
		var full := current_dir.path_join(name)
		if dir.current_is_dir():
			_scan_media(media_root, full, report, options)
		else:
			_classify_file(media_root, full, report, options)
		name = dir.get_next()
	dir.list_dir_end()


static func _classify_file(media_root: String, path: String,
		report: Dictionary, options: Dictionary) -> void:
	var kind := _kind_of(media_root, path)
	var ext := path.get_extension().to_lower()
	if ext.is_empty():
		_add(report, WARNING, kind, path, "file_without_extension", "File without extension")
		return

	match kind:
		"picture", "spritemap":
			if ext in PICTURE_OK:
				_add(report, INFO, kind, path, "picture_ok", "Format accepted")
			elif ext == "gif":
				var severity := int(options.get("gif_severity", WARNING))
				_add(report, severity, kind, path, "gif_not_animated",
					"GIF is not animated in Godot; only the first frame is displayed")
			elif ext in PICTURE_REFUSED:
				_add(report, ERROR, kind, path, "picture_refused",
					"Unsupported image format; use PNG, JPG, WebP or SVG")
			else:
				_add(report, WARNING, kind, path, "picture_unknown", "Unknown image extension")
		"audio", "dialogues":
			if ext == "json":
				_add(report, INFO, kind, path, "dialogue_ok", "Descriptive file")
			elif ext in AUDIO_OK:
				_add(report, INFO, kind, path, "audio_ok", "Format accepted")
			elif ext in AUDIO_REFUSED:
				_add(report, ERROR, kind, path, "audio_refused",
					"Unsupported audio format; use MP3, OGG or WAV")
			else:
				_add(report, WARNING, kind, path, "audio_unknown", "Unknown audio extension")
		"video":
			if ext in VIDEO_OK:
				_add(report, INFO, kind, path, "video_ok", "Ogg Theora accepted")
			elif ext in VIDEO_REFUSED:
				# Lookup order: sibling ".ogv" companion first, then a file
				# that is actually Ogg Theora under the misleading extension.
				var companion := MediaLoader.resolve_video_path(path)
				if companion != path:
					_add(report, INFO, kind, path, "video_ok",
						"Ogg Theora companion accepted: %s"
						% companion.get_file())
				elif MediaLoader.is_ogg_theora(path):
					_add(report, INFO, kind, path, "video_ok",
						"Ogg Theora accepted despite the .%s extension" % ext)
				else:
					_add(report, ERROR, kind, path, "video_refused",
						"Video not supported by Godot; export it as Ogg Theora (.ogv)")
			else:
				_add(report, WARNING, kind, path, "video_unknown", "Unknown video extension")
		"font":
			if ext in FONT_OK:
				# WOFF/WOFF2/TTF/OTF
				_add(report, INFO, kind, path, "font_ok", "Format accepted")
			else:
				_add(report, ERROR, kind, path, "font_refused",
					"Unsupported font; use TTF, OTF or WOFF/WOFF2")
		"html":
			# HTML is embedded-only content: the Godot host has no webview, so
			# the asset is ignored instead of blocking the whole movie.
			_add(report, WARNING, kind, path, "html_ignored",
				"HTML asset ignored by the Godot profile")
		"embed":
			if ext in HTML_EXT:
				_add(report, WARNING, kind, path, "embed_ignored",
					"HTML5 embed content ignored by the Godot profile")
			else:
				_add(report, WARNING, kind, path, "embed_file", "File inside media/embed will be ignored")
		"snippets", "strings":
			if ext == "json":
				_add(report, INFO, kind, path, "json_ok", "Descriptive file")
			else:
				_add(report, WARNING, kind, path, "json_expected", "A JSON file was expected")
		_:
			if ext in HTML_EXT:
				_add(report, WARNING, kind, path, "html_ignored",
					"HTML file ignored by the Godot profile")
			elif ext in VIDEO_REFUSED:
				var companion := MediaLoader.resolve_video_path(path)
				if companion != path:
					_add(report, INFO, kind, path, "video_ok",
						"Ogg Theora companion accepted: %s"
						% companion.get_file())
				elif MediaLoader.is_ogg_theora(path):
					_add(report, INFO, kind, path, "video_ok",
						"Ogg Theora accepted despite the .%s extension" % ext)
				else:
					_add(report, ERROR, kind, path, "video_refused",
						"Video not supported by Godot; export it as Ogg Theora (.ogv)")
			elif ext in AUDIO_REFUSED:
				_add(report, ERROR, kind, path, "audio_refused",
					"Unsupported audio format; use MP3, OGG or WAV")
			elif ext in PICTURE_REFUSED:
				_add(report, ERROR, kind, path, "picture_refused",
					"Unsupported image format; use PNG, JPG, WebP or SVG")
			else:
				_add(report, INFO, kind, path, "unclassified", "File outside the known folders")


static func _kind_of(media_root: String, path: String) -> String:
	var relative := path.trim_prefix(media_root + "/")
	var parts := relative.split("/", false)
	if parts.size() < 2:
		return "media"
	return String(parts[0])


static func _check_declared_fonts(movie_json_path: String, media_dir: String,
		report: Dictionary) -> void:
	if not FileAccess.file_exists(movie_json_path):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(movie_json_path))
	if not (parsed is Dictionary):
		_add(report, ERROR, "movie", movie_json_path, "movie_json_invalid", "Invalid movie.json")
		return
	var fonts = parsed.get("fonts", [])
	if not (fonts is Array):
		return
	for font in fonts:
		if not (font is Dictionary):
			continue
		var file := String(font.get("file", ""))
		if file.is_empty():
			continue
		var full := media_dir.path_join("font").path_join(file)
		if not FileAccess.file_exists(full):
			_add(report, WARNING, "font", full, "font_declared_missing",
				"Font declared in movie.json not found")


static func _add(report: Dictionary, severity: int, kind: String, path: String,
		code: String, message: String) -> void:
	var issues: Array = report["issues"]
	issues.append({
		"severity": severity,
		"kind": kind,
		"path": path,
		"code": code,
		"message": message,
	})
	report["issues"] = issues
	var counts: Dictionary = report["counts"]
	if severity == ERROR:
		counts["error"] = int(counts["error"]) + 1
	elif severity == WARNING:
		counts["warning"] = int(counts["warning"]) + 1
	else:
		counts["info"] = int(counts["info"]) + 1
	report["counts"] = counts
	if severity == ERROR:
		TilBuciLog.error("media", message, {"path": path, "code": code})
	elif severity == WARNING:
		TilBuciLog.warning("media", message, {"path": path, "code": code})


static func _severity_label(severity: int) -> String:
	match severity:
		ERROR:
			return "error"
		WARNING:
			return "warning"
		_:
			return "info"
