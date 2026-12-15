# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciMovieRepository
extends RefCounted
## Locates imported movies and keeps parsed movies in memory.
##
## Implements the "movie.load" requirement: a movie is identified only by its
## id, so the host registers available movies and the repository resolves them.

const Importer := preload("res://addons/tilbuci/import/movie_importer.gd")
const DEFAULT_ROOT := "user://tilbuci/movies"

var root: String = DEFAULT_ROOT
var _dirs: Dictionary = {}
var _movies: Dictionary = {}
var _scanned: bool = false


func _init(root_path: String = DEFAULT_ROOT) -> void:
	root = root_path


## Scans the repository and indexes movie id -> folder. When the same movie id
## was imported more than once, the newest import (by imported_at) wins.
func scan() -> int:
	_dirs.clear()
	var manifests := Importer.list_imported(root)
	manifests.sort_custom(func(a, b) -> bool:
		return String(a.get("imported_at", "")) < String(b.get("imported_at", "")))
	for manifest in manifests:
		var movie_id := String(manifest.get("movie_id", ""))
		var movie_dir := String(manifest.get("movie_dir", ""))
		if movie_id.is_empty() or movie_dir.is_empty():
			continue
		if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(movie_dir)):
			TilBuciLog.warning("repository", "Imported movie folder does not exist",
					{"movie_dir": movie_dir})
			continue
		_dirs[movie_id] = movie_dir
	_scanned = true
	TilBuciLog.info("repository", "Repository indexed", {"movies": _dirs.size()})
	return _dirs.size()


func register(movie_id: String, movie_dir: String) -> void:
	if movie_id.is_empty() or movie_dir.is_empty():
		return
	_dirs[movie_id] = movie_dir


func ids() -> PackedStringArray:
	_ensure_scan()
	var result := PackedStringArray()
	for movie_id in _dirs.keys():
		result.append(String(movie_id))
	result.sort()
	return result


func find_dir(movie_id: String) -> String:
	_ensure_scan()
	if _dirs.has(movie_id):
		return String(_dirs[movie_id])
	TilBuciLog.error("repository", "Movie not registered in the host", {"movie_id": movie_id})
	return ""


func open(movie_id: String) -> TilBuciMovie:
	if _movies.has(movie_id):
		return _movies[movie_id]
	var movie_dir := find_dir(movie_id)
	if movie_dir.is_empty():
		return null
	var movie := TilBuciMovie.load_from_dir(movie_dir)
	if movie == null or not movie.error.is_empty():
		return null
	if movie.id != movie_id:
		TilBuciLog.warning("repository", "Movie id differs from the index", {
			"indexed": movie_id,
			"movie_json": movie.id,
		})
	_movies[movie.id] = movie
	_movies[movie_id] = movie
	return movie


func open_dir(movie_dir: String) -> TilBuciMovie:
	var movie := TilBuciMovie.load_from_dir(movie_dir)
	if movie == null or not movie.error.is_empty():
		return null
	_movies[movie.id] = movie
	_dirs[movie.id] = movie_dir
	return movie


func unload(movie_id: String) -> void:
	if _movies.has(movie_id):
		var movie: TilBuciMovie = _movies[movie_id]
		movie.clear_cache()
		_movies.erase(movie_id)
		if _movies.has(movie.id):
			_movies.erase(movie.id)


func clear_cache() -> void:
	for movie in _movies.values():
		if movie is TilBuciMovie:
			movie.clear_cache()
	_movies.clear()


func _ensure_scan() -> void:
	if not _scanned:
		scan()
