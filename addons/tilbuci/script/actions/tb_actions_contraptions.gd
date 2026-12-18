# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciActionsContraptions
extends RefCounted
## Contraption actions supported by the godot-core profile.
##
## Background, cover, menus, forms, interface (including the playback widget),
## music and sound.

var engine


func _init(engine_ref) -> void:
	engine = engine_ref


func register() -> void:
	var map := {
		"contraption.background": "action_background",
		"contraption.backgroundhide": "action_background_hide",
		"contraption.cover": "action_cover",
		"contraption.coverhide": "action_cover_hide",
		"contraption.menu": "action_menu",
		"contraption.menuhide": "action_menu_hide",
		"contraption.message": "action_message",
		"contraption.messagehide": "action_message_hide",
		"contraption.interface": "action_interface",
		"contraption.interfacehide": "action_interface_hide",
		"contraption.interfacehideall": "action_interface_hide_all",
		"contraption.interfacetext": "action_interface_text",
		"contraption.interfaceanimframe": "action_interface_frame",
		"contraption.interfaceanimplay": "action_interface_play",
		"contraption.interfaceanimpause": "action_interface_pause",
		"contraption.form": "action_form",
		"contraption.formvalue": "action_form_value",
		"contraption.formhide": "action_form_hide",
		"contraption.formsetstepper": "action_form_set_stepper",
		"contraption.musicplay": "action_music_play",
		"contraption.musicpause": "action_music_pause",
		"contraption.musicstop": "action_music_stop",
		"contraption.musicvolume": "action_music_volume",
		"contraption.soundplay": "action_sound_play",
		"contraption.soundpause": "action_sound_pause",
		"contraption.soundstop": "action_sound_stop",
		"contraption.soundvolume": "action_sound_volume",
		"contraption.interfacepbinstance": "action_interface_pbinstance",
		"contraption.interfacepbscene": "action_interface_pbscene",
		"contraption.showloading": "action_loading_ignored",
		"contraption.hideloading": "action_loading_ignored",
	}
	for action_name in map:
		engine.handlers[action_name] = Callable(self, String(map[action_name]))


## --- background -------------------------------------------------------------

func action_background(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.surface.show_background(engine.resolve_string(params[0]))


func action_background_hide(_params: Array, _events: Dictionary) -> bool:
	engine.surface.hide_background()
	return true


## --- cover ------------------------------------------------------------------

func action_cover(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.surface.show_cover(engine.resolve_string(params[0]))


func action_cover_hide(_params: Array, _events: Dictionary) -> bool:
	engine.surface.hide_cover()
	return true


## --- message ----------------------------------------------------------------

## contraption.message: message id, text, "label;label;..." options and int
## variable; the "select" events run after storing the zero-based option index.
## The message stays open until contraption.messagehide (or a scene change).
func action_message(params: Array, events: Dictionary) -> bool:
	if params.size() < 4:
		return false
	var message_id: String = engine.resolve_string(params[0])
	var message_text: String = engine.resolve_string(params[1])
	# parse_text mirrors the Haxe parseString and avoids warning when the list
	# starts with "$" (each label is parsed again by the overlay).
	var raw_options: String = engine.parse_text(params[2])
	var labels: Array = []
	for part in raw_options.split(";"):
		labels.append(String(part))
	var variable: String = engine.resolve_string(params[3])
	var select_actions = events.get("select", null) if events != null else null
	return engine.surface.show_message(message_id, message_text, labels,
		variable, select_actions)


func action_message_hide(_params: Array, _events: Dictionary) -> bool:
	engine.surface.hide_message()
	return true


## --- menu -------------------------------------------------------------------

## contraption.menu: layout name, "label;label;..." options, integer variable
## that receives the 1-based choice, placement, px and py. The "select" events
## run after the variable is stored; the menu stays open (use menuhide).
func action_menu(params: Array, events: Dictionary) -> bool:
	if params.size() < 6:
		return false
	var menu_id: String = engine.resolve_string(params[0])
	# The option list is not resolved as a whole: "$a;$b" is not a variable.
	# Haxe parses the full string and splits it; resolving each trimmed option
	# afterwards produces the same labels without a spurious warning.
	var raw_options: String = String(params[1])
	var labels: Array = []
	for part in raw_options.split(";"):
		labels.append(engine.resolve_string(String(part).strip_edges()))
	var variable: String = engine.resolve_string(params[2])
	var placement: String = engine.resolve_string(params[3])
	var px: int = engine.resolve_int(params[4])
	var py: int = engine.resolve_int(params[5])
	var select_actions = events.get("select", null) if events != null else null
	return engine.surface.show_menu(menu_id, labels, variable, select_actions,
		placement, px, py)


func action_menu_hide(_params: Array, _events: Dictionary) -> bool:
	engine.surface.hide_menu()
	return true


## --- interface --------------------------------------------------------------

func action_interface(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var interface_id: String = engine.resolve_string(params[0])
	var pos_x: float = 0.0
	var pos_y: float = 0.0
	if params.size() > 1:
		pos_x = float(engine.resolve_int(params[1]))
	if params.size() > 2:
		pos_y = float(engine.resolve_int(params[2]))
	return engine.surface.show_interface(interface_id, pos_x, pos_y)


func action_interface_hide(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	engine.surface.hide_interface(engine.resolve_string(params[0]))
	return true


func action_interface_hide_all(_params: Array, _events: Dictionary) -> bool:
	engine.surface.hide_all_interfaces()
	return true


func action_interface_text(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var interface_id: String = engine.resolve_string(params[0])
	var content: String = engine.resolve_string(params[1])
	return engine.surface.set_interface_text(interface_id, content)


func action_interface_frame(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var interface_id: String = engine.resolve_string(params[0])
	var frame: int = engine.resolve_int(params[1])
	# The Haxe contraption receives the frame as-is (0-based).
	return engine.surface.set_interface_frame(interface_id, frame)


func action_interface_play(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.surface.play_interface_animation(engine.resolve_string(params[0]))


func action_interface_pause(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.surface.pause_interface_animation(engine.resolve_string(params[0]))


func action_interface_pbinstance(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	return engine.surface.connect_interface_instance(
		engine.resolve_string(params[0]),
		engine.resolve_string(params[1]))


func action_interface_pbscene(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.surface.connect_interface_scene(
		engine.resolve_string(params[0]))


## --- forms ------------------------------------------------------------------

## contraption.form: form id, x, y; the "ok"/"cancel" events run when the
## matching graphic buttons are pressed.
func action_form(params: Array, events: Dictionary) -> bool:
	if params.size() < 3:
		return false
	var form_id: String = engine.resolve_string(params[0])
	var px: float = float(engine.resolve_int(params[1]))
	var py: float = float(engine.resolve_int(params[2]))
	var ok_events = events.get("ok", null) if events != null else null
	var cancel_events = events.get("cancel", null) if events != null else null
	return engine.surface.show_form(form_id, px, py, ok_events, cancel_events)


## contraption.formvalue: form field name and raw value. The field type decides
## how the value is parsed (string/int/bool), like FormContraption.setValue.
func action_form_value(params: Array, _events: Dictionary) -> bool:
	if params.size() < 2:
		return false
	var field_name: String = engine.resolve_string(params[0])
	return engine.surface.set_form_value(field_name, String(params[1]))


func action_form_hide(_params: Array, _events: Dictionary) -> bool:
	engine.surface.hide_form()
	return true


func action_form_set_stepper(params: Array, _events: Dictionary) -> bool:
	if params.size() < 4:
		return false
	var field_name: String = engine.resolve_string(params[0])
	var minimum: int = engine.resolve_int(params[1])
	var maximum: int = engine.resolve_int(params[2])
	var step: int = engine.resolve_int(params[3])
	return engine.surface.set_form_stepper(field_name, minimum, maximum, step)


## --- music ------------------------------------------------------------------

func action_music_play(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.surface.music_play(engine.resolve_string(params[0]))


func action_music_pause(_params: Array, _events: Dictionary) -> bool:
	engine.surface.music_pause()
	return true


func action_music_stop(_params: Array, _events: Dictionary) -> bool:
	engine.surface.music_stop()
	return true


func action_music_volume(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	engine.surface.music_volume(float(engine.resolve_int(params[0])))
	return true


## --- sound ------------------------------------------------------------------

func action_sound_play(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	return engine.surface.sound_play(engine.resolve_string(params[0]))


func action_sound_pause(params: Array, _events: Dictionary) -> bool:
	var sound_id: String = engine.resolve_string(params[0]) if not params.is_empty() else ""
	engine.surface.sound_pause(sound_id)
	return true


func action_sound_stop(params: Array, _events: Dictionary) -> bool:
	var sound_id: String = engine.resolve_string(params[0]) if not params.is_empty() else ""
	engine.surface.sound_stop(sound_id)
	return true


func action_sound_volume(params: Array, _events: Dictionary) -> bool:
	if params.is_empty():
		return false
	var volume: float = float(engine.resolve_int(params[0]))
	var sound_id: String = engine.resolve_string(params[1]) if params.size() > 1 else ""
	engine.surface.sound_volume(volume, sound_id)
	return true


## --- ignored profile helpers -------------------------------------------------

func action_loading_ignored(_params: Array, _events: Dictionary) -> bool:
	TilBuciLog.info("script", "Loading icon has no effect on the Godot host")
	return true
