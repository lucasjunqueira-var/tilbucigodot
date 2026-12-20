# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciMovieImporter
extends RefCounted
## Imports a TilBuci movie ZIP into the local movie repository.
##
## The importer is intentionally format neutral: it only extracts files and
## locates the movie root (the folder holding movie.json). Media format checks
## belong to TilBuciMediaValidator and action checks to TilBuciMovieValidator.

const MANIFEST_FILE := "tilbuci_import.json"
## Imported movies are project assets: they live inside res:// by default.
const DEFAULT_ROOT := "res://tilbuci/movies"
const ROOT_SETTING := "tilbuci/movies_dir"
const MAX_SCAN_DIRS := 4096


## Root folder for imported movies (ProjectSettings "tilbuci/movies_dir").
static func default_root() -> String:
	var configured = ProjectSettings.get_setting(ROOT_SETTING, DEFAULT_ROOT)
	if configured is String and not String(configured).strip_edges().is_empty():
		return String(configured).strip_edges()
	return DEFAULT_ROOT


## Result keys: ok, error, movie_dir, movie_id, files, digest, manifest, reused.
## The project folder is named after the movie id (digest when the id is missing
## or unsafe). When reimport is false and the movie is already imported, the
## existing files are reused instead of being written again.
static func import_zip(zip_path: String, root: String = "", reimport: bool = false) -> Dictionary:
	var result: Dictionary = {
		"ok": false,
		"error": "",
		"movie_dir": "",
		"movie_id": "",
		"files": 0,
		"digest": "",
		"manifest": {},
		"reused": false,
	}
	if not FileAccess.file_exists(zip_path):
		result["error"] = "zip_not_found"
		return result

	var zip := ZIPReader.new()
	var open_error := zip.open(zip_path)
	if open_error != OK:
		result["error"] = "zip_open_failed:%d" % open_error
		return result

	var entries := zip.get_files()
	if entries.is_empty():
		zip.close()
		result["error"] = "zip_empty"
		return result

	var target_root := root if not root.is_empty() else default_root()
	var digest := sha256_of_file(zip_path)
	var zip_movie_id := _zip_movie_id(zip, entries)
	var destination_root := target_root.path_join(_folder_name(zip_movie_id, digest))
	if not reimport:
		var existing := _existing_manifest(destination_root, zip_movie_id)
		if not existing.is_empty():
			zip.close()
			result["ok"] = true
			result["movie_dir"] = String(existing.get("movie_dir", ""))
			result["movie_id"] = String(existing.get("movie_id", ""))
			result["digest"] = digest
			result["manifest"] = existing
			result["reused"] = true
			TilBuciLog.info("importer", "Movie already imported", {
				"movie_id": result["movie_id"],
				"movie_dir": result["movie_dir"],
			})
			return result
	if not _root_writable(target_root):
		zip.close()
		result["error"] = "root_read_only"
		return result
	if DirAccess.dir_exists_absolute(destination_root):
		remove_recursive(destination_root)
	var written := 0

	for entry in entries:
		if entry.ends_with("/"):
			continue
		var relative := safe_relative_path(entry)
		if relative.is_empty():
			TilBuciLog.warning("importer", "Entry ignored on ZIP", {"entry": entry})
			continue
		var target := destination_root.path_join(relative)
		ensure_dir(target.get_base_dir())
		var data := zip.read_file(entry)
		var file := FileAccess.open(target, FileAccess.WRITE)
		if file == null:
			zip.close()
			result["error"] = "write_failed:" + target
			return result
		file.store_buffer(data)
		file.close()
		written += 1
	zip.close()

	if written == 0:
		result["error"] = "zip_without_files"
		return result

	var movie_dir := find_movie_root(destination_root)
	if movie_dir.is_empty():
		result["error"] = "movie_json_not_found"
		return result

	var movie_id := read_movie_id(movie_dir.path_join("movie.json"))
	var manifest: Dictionary = {
		"source_zip": zip_path,
		"digest": digest,
		"imported_at": Time.get_datetime_string_from_system(true),
		"movie_dir": movie_dir,
		"movie_id": movie_id,
		"files": written,
	}
	write_json(destination_root.path_join(MANIFEST_FILE), manifest)

	result["ok"] = true
	result["movie_dir"] = movie_dir
	result["movie_id"] = movie_id
	result["files"] = written
	result["digest"] = digest
	result["manifest"] = manifest
	TilBuciLog.info("importer", "Movie imported", {
		"movie_id": movie_id,
		"movie_dir": movie_dir,
		"files": written,
	})
	return result


## Lists the manifests of every movie already imported under root.
static func list_imported(root: String = "") -> Array[Dictionary]:
	var target_root := root if not root.is_empty() else default_root()
	var movies: Array[Dictionary] = []
	var dir := DirAccess.open(target_root)
	if dir == null:
		return movies
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if dir.current_is_dir() and not name.begins_with("."):
			var manifest_path := target_root.path_join(name).path_join(MANIFEST_FILE)
			if FileAccess.file_exists(manifest_path):
				var parsed = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
				if parsed is Dictionary:
					movies.append(parsed)
		name = dir.get_next()
	dir.list_dir_end()
	return movies


## Removes an imported movie folder (identified by its manifest movie_dir).
static func remove_imported(movie_dir: String, root: String = "") -> bool:
	var target_root := root if not root.is_empty() else default_root()
	if movie_dir.is_empty() or not movie_dir.begins_with(target_root):
		TilBuciLog.error("importer",
				"Refusing to remove a folder outside the repository",
				{"movie_dir": movie_dir})
		return false
	var stored := movie_dir
	while stored.length() > target_root.length() and stored != target_root:
		var parent := stored.get_base_dir()
		remove_recursive(stored)
		if parent.path_join(MANIFEST_FILE) != "" and FileAccess.file_exists(
				parent.path_join(MANIFEST_FILE)):
			var manifest = JSON.parse_string(FileAccess.get_file_as_string(parent.path_join(MANIFEST_FILE)))
			if manifest is Dictionary and String(manifest.get("movie_dir", "")) == movie_dir:
				remove_recursive(parent)
				return true
		stored = parent
	return true


## Returns the manifest of a finished import for the given movie id, or {} when
## the movie is missing or incomplete.
static func _existing_manifest(destination_root: String, movie_id: String) -> Dictionary:
	if movie_id.is_empty():
		return {}
	var manifest_path := destination_root.path_join(MANIFEST_FILE)
	if not FileAccess.file_exists(manifest_path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if not (parsed is Dictionary):
		return {}
	var manifest: Dictionary = parsed
	if String(manifest.get("movie_id", "")) != movie_id:
		return {}
	var movie_dir := String(manifest.get("movie_dir", ""))
	if movie_dir.is_empty():
		return {}
	if not FileAccess.file_exists(movie_dir.path_join("movie.json")):
		return {}
	return manifest


## Folder name for an imported movie: the movie id when it is a safe single
## path component, otherwise the ZIP digest prefix.
static func _folder_name(movie_id: String, digest: String) -> String:
	var safe := safe_relative_path(movie_id)
	if safe.is_empty() or safe.contains("/") or safe.begins_with("."):
		return digest.substr(0, 16)
	return safe


## Reads the movie id from the shallowest movie.json entry inside the ZIP.
static func _zip_movie_id(zip: ZIPReader, entries: PackedStringArray) -> String:
	var best_entry := ""
	var best_depth := MAX_SCAN_DIRS
	for entry in entries:
		if entry.ends_with("/"):
			continue
		var relative := safe_relative_path(entry)
		if relative != "movie.json" and not relative.ends_with("/movie.json"):
			continue
		var depth := relative.count("/")
		if depth < best_depth:
			best_depth = depth
			best_entry = entry
	if best_entry.is_empty():
		return ""
	var parsed = JSON.parse_string(zip.read_file(best_entry).get_string_from_utf8())
	if parsed is Dictionary:
		return String(parsed.get("id", ""))
	return ""


## Exported games cannot write inside res:// (the PCK is read-only).
static func _root_writable(root: String) -> bool:
	if root.begins_with("res://") and OS.has_feature("template"):
		return false
	return true


## Normalizes a ZIP entry path, refusing traversal attempts. Returns "" when
## the entry must be skipped.
static func safe_relative_path(entry: String) -> String:
	var normalized := entry.replace("\\", "/")
	while normalized.begins_with("./"):
		normalized = normalized.substr(2)
	normalized = normalized.trim_prefix("/")
	var parts := normalized.split("/", false)
	var safe: Array[String] = []
	for part in parts:
		if part.is_empty() or part == "." or part == "..":
			return ""
		safe.append(part)
	return "/".join(safe)


## Walks the extracted tree looking for the shallowest folder with movie.json.
static func find_movie_root(root: String) -> String:
	var queue: Array[String] = [root]
	var visited := 0
	while not queue.is_empty() and visited < MAX_SCAN_DIRS:
		var current: String = queue.pop_front()
		visited += 1
		if FileAccess.file_exists(current.path_join("movie.json")):
			return current
		var dir := DirAccess.open(current)
		if dir == null:
			continue
		dir.list_dir_begin()
		var name := dir.get_next()
		while name != "":
			if name != "." and name != ".." and dir.current_is_dir():
				queue.append(current.path_join(name))
			name = dir.get_next()
		dir.list_dir_end()
	return ""


static func read_movie_id(movie_json_path: String) -> String:
	if not FileAccess.file_exists(movie_json_path):
		return ""
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(movie_json_path))
	if parsed is Dictionary:
		return String(parsed.get("id", ""))
	return ""


static func sha256_of_file(path: String) -> String:
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK:
		return ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var length := file.get_length()
	while file.get_position() < length:
		var chunk := file.get_buffer(65536)
		if chunk.is_empty():
			break
		context.update(chunk)
	file.close()
	return context.finish().hex_encode()


static func ensure_dir(dir_path: String) -> void:
	if dir_path.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))


static func write_json(path: String, data: Dictionary) -> void:
	ensure_dir(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		TilBuciLog.error("importer", "Failed to write the manifest", {"path": path})
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.close()


static func remove_recursive(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name == "." or name == "..":
			name = dir.get_next()
			continue
		var full := dir_path.path_join(name)
		if dir.current_is_dir():
			remove_recursive(full)
		else:
			dir.remove(name)
		name = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir_path))
