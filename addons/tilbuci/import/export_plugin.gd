# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

@tool
extends EditorExportPlugin
## Packs raw imported movie files into exports.
##
## Pictures, audio, fonts and JSON files are exported by Godot's resource
## pipeline. Raw files such as Ogg Theora videos (including misnamed .mp4
## files) are not imported, so this plugin adds them to the PCK from the
## nearest resource root.

const Importer := preload("res://addons/tilbuci/import/movie_importer.gd")


func _get_name() -> String:
	return "TilBuciRawMovies"


func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String,
		_flags: int) -> void:
	var root := Importer.default_root()
	if not root.begins_with("res://"):
		return
	for path in collect_raw_files(root):
		add_file(path, FileAccess.get_file_as_bytes(path), false)


## Lists files under root that Godot does not import (raw videos and other
## non-resource files), skipping .import and .uid sidecars.
static func collect_raw_files(root: String) -> PackedStringArray:
	var result := PackedStringArray()
	_collect_raw_files(root, result)
	return result


static func _collect_raw_files(dir_path: String, result: PackedStringArray) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var full := dir_path.path_join(entry)
			if dir.current_is_dir():
				_collect_raw_files(full, result)
			elif not entry.ends_with(".import") and not entry.ends_with(".uid") \
					and not ResourceLoader.exists(full):
				result.append(full)
		entry = dir.get_next()
	dir.list_dir_end()
