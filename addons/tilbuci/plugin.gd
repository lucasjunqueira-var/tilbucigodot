# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

@tool
extends EditorPlugin
## TilBuci Player editor plug-in.
##
## Imports a movie ZIP, validates it against the compatibility profile
## (ProjectSettings "tilbuci/profile", default godot-core) and refuses movies
## blocked by the profile. Movies with warnings ask for confirmation.

const MENU_IMPORT := "TilBuci: import movie (.zip)..."
const MENU_LIST := "TilBuci: list imported movies"
const MENU_VALIDATE := "TilBuci: validate imported movies"
## Maximum number of report lines shown in a dialog. The full report is always
## printed to the Output panel, so a long validation never grows the window past
## the screen limits.
const MAX_DIALOG_LINES := 16
const Importer := preload("res://addons/tilbuci/import/movie_importer.gd")
const ImportFlow := preload("res://addons/tilbuci/import/import_flow.gd")
const ExportPlugin := preload("res://addons/tilbuci/import/export_plugin.gd")

var _dialog: EditorFileDialog
var _report: AcceptDialog
var _confirm: ConfirmationDialog
var _pending: Dictionary = {}
var _export_plugin = null


func _enter_tree() -> void:
	add_tool_menu_item(MENU_IMPORT, _on_import_requested)
	add_tool_menu_item(MENU_LIST, _on_list_requested)
	add_tool_menu_item(MENU_VALIDATE, _on_validate_requested)
	_ensure_dialogs()
	_export_plugin = ExportPlugin.new()
	add_export_plugin(_export_plugin)
	TilBuciLog.info("plugin", "TilBuci addon enabled.", {"version": _plugin_version()})


func _exit_tree() -> void:
	remove_tool_menu_item(MENU_IMPORT)
	remove_tool_menu_item(MENU_LIST)
	remove_tool_menu_item(MENU_VALIDATE)
	if _export_plugin != null:
		remove_export_plugin(_export_plugin)
		_export_plugin = null
	for node in [_dialog, _report, _confirm]:
		if node != null and is_instance_valid(node):
			node.queue_free()
	_dialog = null
	_report = null
	_confirm = null


func _plugin_version() -> String:
	var config := ConfigFile.new()
	if config.load("res://addons/tilbuci/plugin.cfg") == OK:
		return String(config.get_value("plugin", "version", "0"))
	return "0"


## --- dialogs ----------------------------------------------------------------

func _ensure_dialogs() -> void:
	var screen := DisplayServer.screen_get_size()
	var max_dialog := Vector2i(
			maxi(560, int(screen.x * 0.8)),
			maxi(320, int(screen.y * 0.8)))
	if _dialog == null or not is_instance_valid(_dialog):
		_dialog = EditorFileDialog.new()
		_dialog.access = EditorFileDialog.ACCESS_FILESYSTEM
		_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		_dialog.title = "Import TilBuci movie"
		_dialog.add_filter("*.zip", "TilBuci movie (ZIP)")
		_dialog.file_selected.connect(_on_zip_selected)
		add_child(_dialog)
	if _report == null or not is_instance_valid(_report):
		_report = AcceptDialog.new()
		_report.title = "TilBuci"
		_report.dialog_autowrap = true
		_report.min_size = Vector2i(560, 320)
		_report.max_size = max_dialog
		add_child(_report)
	if _confirm == null or not is_instance_valid(_confirm):
		_confirm = ConfirmationDialog.new()
		_confirm.title = "TilBuci: movie with warnings"
		_confirm.dialog_autowrap = true
		_confirm.min_size = Vector2i(560, 320)
		_confirm.max_size = max_dialog
		_confirm.confirmed.connect(_on_warning_accepted)
		_confirm.canceled.connect(_on_warning_rejected)
		add_child(_confirm)


## --- menu handlers ----------------------------------------------------------

func _on_import_requested() -> void:
	_ensure_dialogs()
	_dialog.popup_centered_ratio(0.6)


func _on_zip_selected(path: String) -> void:
	# The menu is the explicit reimport path: it replaces an existing import.
	var result := ImportFlow.run(path, ImportFlow.resolve_profile(), false, false, true)
	if bool(result.get("ok", false)):
		_refresh_filesystem()
		_show_report(result, "Movie imported")
		return
	var status := String(result.get("status", ""))
	if status == ImportFlow.STATUS_WARNINGS:
		_pending = result
		_confirm.dialog_text = (
				"The movie '%s' runs with warnings on profile %s:\n\n%s\n\n"
				+ "Import anyway?"
		) % [
			String(result.get("movie_id", "?")),
			String(result.get("profile", "?")),
			_lines_text(result),
		]
		_confirm.popup_centered_ratio(0.6)
		return
	if not String(result.get("movie_dir", "")).is_empty():
		ImportFlow.remove(result)
	_refresh_filesystem()
	_show_report(result, "Import refused by the profile")


func _on_list_requested() -> void:
	var movies := Importer.list_imported()
	var lines := PackedStringArray()
	if movies.is_empty():
		lines.append("No imported movies.")
	for movie in movies:
		lines.append("%s -> %s" % [movie.get("movie_id", "?"), movie.get("movie_dir", "?")])
	_ensure_dialogs()
	_report.title = "TilBuci: imported movies"
	_report.dialog_text = _capped_text(lines)
	_report.popup_centered_ratio(0.5)


func _on_validate_requested() -> void:
	var movies := Importer.list_imported()
	var lines := PackedStringArray()
	if movies.is_empty():
		lines.append("No imported movies.")
	var profile := ImportFlow.resolve_profile()
	for movie in movies:
		var result := ImportFlow.validate_imported(String(movie.get("movie_dir", "")), profile)
		lines.append("=== %s (%s) ===" % [movie.get("movie_id", "?"), result.get("profile", "?")])
		for line in result.get("lines", PackedStringArray()):
			lines.append("  " + String(line))
	_ensure_dialogs()
	_report.title = "TilBuci: profile validation"
	_report.dialog_text = _capped_text(lines)
	_report.popup_centered_ratio(0.6)


## --- warnings confirmation --------------------------------------------------

func _on_warning_accepted() -> void:
	if _pending.is_empty():
		return
	var result := _pending
	_pending = {}
	_refresh_filesystem()
	_show_report(result, "Imported with warnings")


func _on_warning_rejected() -> void:
	if _pending.is_empty():
		return
	ImportFlow.remove(_pending)
	_pending = {}
	_refresh_filesystem()
	print("TilBuci: import cancelled; the movie was removed from the repository.")


## --- helpers ----------------------------------------------------------------

## Imported movies are project files; refresh the editor filesystem so their
## media are imported and listed without reopening the project.
func _refresh_filesystem() -> void:
	if not Engine.is_editor_hint():
		return
	var filesystem := EditorInterface.get_resource_filesystem()
	if filesystem != null:
		filesystem.scan()


func _show_report(result: Dictionary, title: String) -> void:
	_ensure_dialogs()
	var text := "status=%s profile=%s" % [
		String(result.get("status", "?")),
		String(result.get("profile", "?")),
	]
	if not String(result.get("movie_id", "")).is_empty():
		text += "\nmovie=%s" % result.get("movie_id")
	var error := String(result.get("error", ""))
	if not error.is_empty():
		text += "\nreason=%s" % error
	if bool(result.get("removed", false)):
		text += "\n(the movie was removed from the repository)"
	text += "\n\n" + _lines_text(result)
	_report.title = title
	_report.dialog_text = text
	_report.popup_centered_ratio(0.6)


func _lines_text(result: Dictionary) -> String:
	var lines: PackedStringArray = result.get("lines", PackedStringArray())
	if lines.is_empty():
		return "(no occurrences)"
	return _capped_text(lines)


## Prints every line to the Output panel and returns a short version for the
## dialog, so a movie with hundreds of occurrences cannot grow the window past
## the screen limits.
func _capped_text(lines: PackedStringArray) -> String:
	for line in lines:
		print("TilBuci: ", line)
	if lines.size() <= MAX_DIALOG_LINES:
		return "\n".join(lines)
	var shown := lines.slice(0, MAX_DIALOG_LINES)
	var suffix := "\n... and %d more lines. The full report is in the Output panel."
	return "\n".join(shown) + suffix % (lines.size() - MAX_DIALOG_LINES)
