# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciImportFlow
extends RefCounted
## Import + profile validation used by the editor plug-in and by tests.
##
## Importing is only accepted when the movie runs under the selected profile.
## Movies with warnings can be accepted by the caller (the editor asks the
## user); blocked movies are removed from the repository unless the caller
## keeps them for inspection (remove_rejected = false).

const Importer := preload("res://addons/tilbuci/import/movie_importer.gd")

const STATUS_RUNS := "runs"
const STATUS_WARNINGS := "runs_with_warnings"
const STATUS_BLOCKED := "blocked"


## Returns: ok, stage, status, profile, movie_id, movie_dir, report, lines,
## removed, reused, error.
static func run(zip_path: String, profile_name: String = "", accept_warnings: bool = false,
		remove_rejected: bool = true, reimport: bool = false) -> Dictionary:
	var profile := resolve_profile(profile_name)
	var import_report := Importer.import_zip(zip_path, "", reimport)
	if not bool(import_report.get("ok", false)):
		return {
			"ok": false,
			"stage": "import",
			"status": STATUS_BLOCKED,
			"profile": profile,
			"error": String(import_report.get("error", "")),
			"import": import_report,
			"reused": false,
			"lines": PackedStringArray(),
		}

	var movie_id := String(import_report.get("movie_id", ""))
	var movie_dir := String(import_report.get("movie_dir", ""))
	var validation := TilBuciMovieValidator.validate(movie_dir, profile)
	var status := String(validation.get("status", STATUS_BLOCKED))
	var accepted := status == STATUS_RUNS or (status == STATUS_WARNINGS and accept_warnings)
	var removed := false
	if not accepted and remove_rejected:
		removed = Importer.remove_imported(movie_dir)
	return {
		"ok": accepted,
		"stage": "validate",
		"status": status,
		"profile": profile,
		"movie_id": movie_id,
		"movie_dir": movie_dir,
		"report": validation,
		"lines": TilBuciMovieValidator.summary_lines(validation),
		"removed": removed,
		"reused": bool(import_report.get("reused", false)),
		"error": "" if accepted else "profile_" + status,
	}


## Re-validates an already imported movie folder.
static func validate_imported(movie_dir: String, profile_name: String = "") -> Dictionary:
	var profile := resolve_profile(profile_name)
	var validation := TilBuciMovieValidator.validate(movie_dir, profile)
	return {
		"ok": String(validation.get("status", STATUS_BLOCKED)) == STATUS_RUNS,
		"stage": "validate",
		"status": String(validation.get("status", STATUS_BLOCKED)),
		"profile": profile,
		"movie_dir": movie_dir,
		"report": validation,
		"lines": TilBuciMovieValidator.summary_lines(validation),
	}


static func remove(result: Dictionary) -> bool:
	var movie_dir := String(result.get("movie_dir", ""))
	if movie_dir.is_empty():
		return false
	return Importer.remove_imported(movie_dir)


static func resolve_profile(requested: String = "") -> String:
	var profiles := TilBuciProfile.profiles()
	var wanted := requested.strip_edges()
	if wanted.is_empty():
		wanted = String(ProjectSettings.get_setting("tilbuci/profile", TilBuciProfile.DEFAULT_PROFILE))
	if not profiles.has(wanted):
		wanted = TilBuciProfile.DEFAULT_PROFILE
	return wanted
