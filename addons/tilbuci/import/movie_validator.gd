# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciMovieValidator
extends RefCounted
## Checks a movie against the compatibility profile and the media policy.
##
## Static scan covers movie.json, every scene (including each keyframe and its
## instances), every collection asset, contraptions.json, narrative.json and
## every file inside media/snippets. Content loaded later (snippets.load, "sn",
## replace.setfile) is revalidated by the script engine at runtime.

const EVENT_KEYS := [
	"then", "else", "ok", "cancel", "tick", "end", "success", "error",
	"select", "case", "complete", "win", "loose",
]

const ERROR := 2
const WARNING := 1
const INFO := 0


## Returns: ok, blocked, status, profile, issues, counts, scanned.
static func validate(movie_dir: String,
		profile_name: String = TilBuciProfile.DEFAULT_PROFILE) -> Dictionary:
	var report: Dictionary = {
		"ok": false,
		"blocked": false,
		"status": "blocked",
		"profile": profile_name,
		"movie_dir": movie_dir,
		"issues": [],
		"counts": {"error": 0, "warning": 0, "info": 0},
		"scanned": {"actions": 0, "scenes": 0, "collections": 0, "snippets": 0},
	}
	TilBuciProfile.load_profile()

	var movie := TilBuciMovie.load_from_dir(movie_dir)
	if movie == null or not movie.error.is_empty():
		_add(report, ERROR, "movie", movie_dir, "movie_load_failed", "Failed to load the movie model")
		return _finish(report)

	_scan_movie(report, movie, profile_name)

	var scene_ids := movie.scene_ids()
	report["scanned"]["scenes"] = scene_ids.size()
	for scene_id in scene_ids:
		_scan_scene(report, movie, scene_id, profile_name)

	var collection_ids := movie.collection_ids()
	report["scanned"]["collections"] = collection_ids.size()
	for collection_id in collection_ids:
		_scan_collection(report, movie, collection_id, profile_name)

	_scan_json_file(report, movie_dir.path_join("contraptions.json"), "contraptions", profile_name)
	_scan_json_file(report, movie_dir.path_join("narrative.json"), "narrative", profile_name)
	_scan_snippets(report, movie, profile_name)

	var media_report := TilBuciMediaValidator.validate(movie_dir)
	for issue in media_report.get("issues", []):
		var media_issue: Dictionary = issue
		if int(media_issue.get("severity", INFO)) == TilBuciMediaValidator.ERROR:
			_add(report, ERROR, "media", String(media_issue.get("path", "")),
					String(media_issue.get("code", "media")),
					String(media_issue.get("message", "")))
		elif int(media_issue.get("severity", INFO)) == TilBuciMediaValidator.WARNING:
			_add(report, WARNING, "media", String(media_issue.get("path", "")),
					String(media_issue.get("code", "media")),
					String(media_issue.get("message", "")))

	return _finish(report)


static func summary_lines(report: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	var counts: Dictionary = report.get("counts", {})
	lines.append("status=%s profile=%s | errors=%d warnings=%d info=%d" % [
		report.get("status", "?"), report.get("profile", "?"),
		int(counts.get("error", 0)), int(counts.get("warning", 0)), int(counts.get("info", 0)),
	])
	var scanned: Dictionary = report.get("scanned", {})
	lines.append("actions=%d scenes=%d collections=%d snippets=%d" % [
		int(scanned.get("actions", 0)), int(scanned.get("scenes", 0)),
		int(scanned.get("collections", 0)), int(scanned.get("snippets", 0)),
	])
	for issue in report.get("issues", []):
		var entry: Dictionary = issue
		if int(entry.get("severity", INFO)) == INFO:
			continue
		lines.append("%s [%s] %s -> %s (%s)" % [
			"error" if int(entry.get("severity", INFO)) == ERROR else "warning",
			entry.get("action", ""),
			entry.get("origin", ""),
			entry.get("reason", ""),
			entry.get("code", ""),
		])
	return lines


## --- collectors -------------------------------------------------------------

static func _scan_movie(report: Dictionary, movie: TilBuciMovie, profile_name: String) -> void:
	_scan_actions(report, movie.acstart, "movie.acstart", profile_name)
	_scan_actions(report, movie.scstart, "movie.scstart", profile_name)
	for action_name in movie.actions.keys():
		_scan_value(report, movie.actions[action_name], "movie.actions[%s]" % action_name, profile_name)


static func _scan_scene(report: Dictionary, movie: TilBuciMovie, scene_id: String,
		profile_name: String) -> void:
	var scene := movie.scene(scene_id)
	if scene == null:
		return
	_scan_actions(report, scene.acstart, "scene:%s:acstart" % scene_id, profile_name)
	for index in scene.ackeyframes.size():
		_scan_actions(report, scene.ackeyframes[index],
				"scene:%s:ackeyframes[%d]" % [scene_id, index], profile_name)
	for frame_index in scene.keyframe_count():
		var frame := scene.keyframe(frame_index)
		for instance_name in frame.keys():
			var definition := TilBuciInstanceDef.from_dict(String(instance_name), frame[instance_name])
			var origin := "scene:%s:keyframe:%d:%s" % [scene_id, frame_index, instance_name]
			_scan_actions(report, TilBuciActionList.parse(definition.action),
					origin + ".action", profile_name)
			_scan_actions(report, TilBuciActionList.parse(definition.action_over),
					origin + ".actionover", profile_name)
			_scan_actions(report, TilBuciActionList.parse(definition.timed_action),
					origin + ".timedac", profile_name)


static func _scan_collection(report: Dictionary, movie: TilBuciMovie,
		collection_id: String, profile_name: String) -> void:
	var collection := movie.collection(collection_id)
	if collection == null:
		return
	for asset_id in collection.assets.keys():
		var asset: TilBuciAsset = collection.assets[asset_id]
		_scan_value(report, asset.action, "collection:%s:%s.action" % [collection_id, asset_id],
				profile_name)


static func _scan_json_file(report: Dictionary, path: String, label: String,
		profile_name: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed == null:
		return
	_scan_value(report, parsed, label, profile_name)


static func _scan_snippets(report: Dictionary, movie: TilBuciMovie, profile_name: String) -> void:
	var folder := movie.media_dir().path_join("snippets")
	var dir := DirAccess.open(folder)
	if dir == null:
		return
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.to_lower().ends_with(".json"):
			report["scanned"]["snippets"] = int(report["scanned"]["snippets"]) + 1
			var path := folder.path_join(file_name)
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
			if parsed is Dictionary:
				for snippet_name in parsed.keys():
					_scan_value(report, parsed[snippet_name],
							"snippets:%s:%s" % [file_name, snippet_name], profile_name)
		file_name = dir.get_next()
	dir.list_dir_end()


## --- action scanning --------------------------------------------------------

static func _scan_value(report: Dictionary, value, origin: String, profile_name: String) -> void:
	if value == null:
		return
	if value is Array:
		for item in value:
			_scan_value(report, item, origin, profile_name)
		return
	if value is Dictionary:
		_scan_action(report, value, origin, profile_name)
		for event_key in EVENT_KEYS:
			if value.has(event_key):
				_scan_value(report, value[event_key], "%s.%s" % [origin, event_key], profile_name)
		return
	if value is String:
		var text := String(value).strip_edges()
		if text.begins_with("[") or text.begins_with("{"):
			var parsed = JSON.parse_string(text)
			if parsed is Array or parsed is Dictionary:
				_scan_value(report, parsed, origin, profile_name)


static func _scan_actions(report: Dictionary, actions: Array, origin: String,
		profile_name: String) -> void:
	for action in actions:
		_scan_value(report, action, origin, profile_name)


static func _scan_action(report: Dictionary, action: Dictionary, origin: String,
		profile_name: String) -> void:
	var action_name := TilBuciUtil.to_string_safe(action.get("ac", ""), "")
	if action_name.is_empty():
		return
	report["scanned"]["actions"] = int(report["scanned"]["actions"]) + 1
	var code := "ok"
	var severity := INFO
	var reason := ""
	if TilBuciProfile.is_blocked(action_name, profile_name):
		severity = ERROR
		code = "blocked"
		reason = TilBuciProfile.reason(action_name)
	elif TilBuciProfile.is_ignored(action_name, profile_name):
		severity = WARNING
		code = "ignored"
		reason = TilBuciProfile.reason(action_name)
	elif TilBuciProfile.is_noop(action_name, profile_name):
		code = "noop"
		reason = "no effect on the Godot host"
	elif not TilBuciActionCatalog.has(action_name):
		severity = WARNING
		code = "unknown_action"
		reason = "action is not in the catalog generated from Haxe"
	if code == "ok":
		return
	_add(report, severity, "action", origin, code, "%s: %s" % [action_name, reason], action_name)


## --- report helpers ---------------------------------------------------------

static func _add(report: Dictionary, severity: int, kind: String, origin: String,
		code: String, message: String, action_name: String = "") -> void:
	var issues: Array = report["issues"]
	issues.append({
		"severity": severity,
		"kind": kind,
		"origin": origin,
		"code": code,
		"action": action_name,
		"reason": message,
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


static func _finish(report: Dictionary) -> Dictionary:
	var counts: Dictionary = report["counts"]
	report["blocked"] = int(counts["error"]) > 0
	report["ok"] = not bool(report["blocked"])
	if bool(report["blocked"]):
		report["status"] = "blocked"
	elif int(counts["warning"]) > 0:
		report["status"] = "runs_with_warnings"
	else:
		report["status"] = "runs"
	TilBuciLog.info("validator", "Movie validation finished", {
		"status": report["status"],
		"errors": counts["error"],
		"warnings": counts["warning"],
		"actions": report["scanned"]["actions"],
	})
	return report
