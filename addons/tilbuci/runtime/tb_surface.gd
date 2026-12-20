# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciSurface
extends Control
## Interactive surface that plays one TilBuci movie.
##
## A SubViewport is kept at the movie logical resolution, so every instance
## coordinate maps 1:1 to the movie data. The container is resized to fit the
## surface while preserving the aspect ratio, producing the letterbox.

signal movie_loaded(movie_id: String)
signal scene_changed(scene_id: String)
signal keyframe_changed(index: int)
signal instance_activated(instance_name: String)
signal hover_changed(instance_name: String, hovered: bool)
signal background_changed(background_id: String)
signal interface_changed(interface_id: String, visible: bool)
signal interface_activated(action_name: String)
signal load_failed(reason: String)
## Emitted when an action from run() is refused by the Godot profile.
signal action_failed(action_name: String, reason: String)
## Emitted for every system.calljs the movie sends, even without a callback.
signal external_called(callback_name: String, args: Array)

const Importer := preload("res://addons/tilbuci/import/movie_importer.gd")
const AltTextOverlay := preload("res://addons/tilbuci/runtime/tb_alt_text_overlay.gd")

const ORIENTATION_AUTO := "auto"
const ORIENTATION_HORIZONTAL := "horizontal"
const ORIENTATION_VERTICAL := "vertical"
const ORIENTATION_MODES := [ORIENTATION_AUTO, ORIENTATION_HORIZONTAL, ORIENTATION_VERTICAL]
## Keyboard/gamepad capture modes for the input_capture_mode property.
const INPUT_CAPTURE_NORMAL := "normal"
const INPUT_CAPTURE_BLOCK := "capture"
const INPUT_CAPTURE_PASS := "capture_pass"
const INPUT_CAPTURE_MODES := [INPUT_CAPTURE_NORMAL, INPUT_CAPTURE_BLOCK,
	INPUT_CAPTURE_PASS]
## Analog stick dead zone used to turn axes into directional inputs.
const GAMEPAD_AXIS_THRESHOLD := 0.5
## Layer order, top to bottom: target > input/forms > inventory/battle >
## interface > menu > messages > cover > scene content > background. Instances
## add their layout order to the stage, so each layer gets a 500-wide band
## (instance orders are clamped below that). Godot limits z_index to
## -4096..4096, so the bands stay well inside it.
const LAYER_BACKGROUND := 0
const LAYER_CONTENT := 500
const LAYER_COVER := 1000
const LAYER_MESSAGES := 1500
const LAYER_MENU := 2000
const LAYER_INTERFACE := 2500
## Decision-flow buttons (contraptions.json "dflow") sit above interfaces.
const LAYER_DFLOW := 2600
## Narrative panels sit above interfaces but below the target/notices.
const LAYER_INVENTORY := 2700
const LAYER_BATTLE := 2800
## instance.zoom curtain (Haxe "contraptions-zoom" overlay) sits right above
## the narrative panels and below the target.
const LAYER_ZOOM := 2900
## Native input dialogs, inline inputs and form contraptions share this band
## below the target, so the target can be drawn and pass over them.
const LAYER_INPUT := 2950
const LAYER_TARGET := 3000
## Alt text popup sits above the target and below the profile notices.
const LAYER_ALTTEXT := 3200
const LAYER_NOTICES := 3500
const LAYER_ACCESSIBILITY := 4000
## Held-input repeat for the target: initial delay and the time one step takes.
## The same time gives the glide speed for single steps and continuous movement.
const TARGET_REPEAT_DELAY := 0.35
const TARGET_REPEAT_INTERVAL := 0.07

@export var autoload_movie_zip: String = ""
@export var autoload_movie_id: String = ""
## Chooses the layout orientation. "auto" follows the surface aspect ratio;
## movies whose screen type is "both" ship one layout per orientation, so a
## change here (or a resize that flips the aspect) re-applies the layouts.
@export_enum("auto", "horizontal", "vertical") var orientation_mode: String = "auto":
	set(value):
		var normalized := value if value in ORIENTATION_MODES else ORIENTATION_AUTO
		if orientation_mode == normalized:
			return
		orientation_mode = normalized
		if _viewport != null:
			_layout_viewport()
## Shows on-screen notices for refused media and blocked actions.
@export var show_profile_notices: bool = true
## Joypad buttons/sticks map to the movie keyboard inputs; hosts may disable it.
@export var accept_gamepad: bool = true
## Multiplier for the target's held movement (repeat delay/interval). 1.0 keeps
## the Haxe timing; 2.0 makes the target move twice as fast while a key is held.
@export_range(0.25, 8.0, 0.25) var target_speed: float = 2.0
## Keyboard/gamepad input priority:
## "normal" keeps Godot's default routing;
## "capture" handles the event before the scene and blocks it;
## "capture_pass" handles it before the scene but lets the scene receive it too.
@export_enum("normal", "capture", "capture_pass")
var input_capture_mode: String = INPUT_CAPTURE_NORMAL:
	set(value):
		var normalized := value if value in INPUT_CAPTURE_MODES else INPUT_CAPTURE_NORMAL
		if input_capture_mode == normalized:
			return
		input_capture_mode = normalized
## Lets the movie reach host callbacks registered with register_host_call().
@export var allow_host_calls: bool = true
## When true (default) movie.screen.bgcolor fills the surface. When false the
## surface stays transparent, showing whatever the host drew behind it (the
## SubViewport is always transparent; the backdrop ColorRect is what paints).
@export var draw_movie_background: bool = true:
	set(value):
		draw_movie_background = value
		_refresh_movie_background()
## When true, clicks over non-interactive areas pass through to Godot controls
## behind the surface. Only interactive instances (with an action), interfaces
## with actions, open panels and the target keep the click. Default false keeps
## the whole surface rectangle capturing the mouse.
@export var click_through: bool = false:
	set(value):
		click_through = value
		_apply_click_through()

var repository: TilBuciMovieRepository
var movie: TilBuciMovie
var scene: TilBuciScene
## Scene ids loaded before the current one (Haxe GlobalPlayer.history).
## goto_scene() records the scene being left; scene.historyback pops the last
## entry. clear() (called by load_movie) resets the list.
var scene_history: Array[String] = []
var current_keyframe: int = 0
var playing: bool = true
var launch_params: Dictionary = {}
var engine: TilBuciScriptEngine
## Easing used by every instance tween. Loaded from movie.animation and changed
## at runtime by the "animation.method" action, mirroring the global
## Actuate.defaultEase the Haxe player keeps for the current movie.
var animation_mode: String = "linear":
	set(value):
		animation_mode = value
		for node in _instances.values():
			if node is TilBuciInstanceNode:
				node.easing_name = value
var accessibility_display: TilBuciAccessibilityDisplay
## Prefixed with a11y: Control already defines accessibility_description.
var a11y_description: String = ""
## Named focus_mode_enabled to avoid clashing with Control.focus_mode.
var focus_mode_enabled: bool = false
## Live surfaces in the process (newest last). Only one of them receives
## keyboard/joystick input at a time (see set_focus).
static var _live_surfaces: Array = []
var _input_focused: bool = false

var contraptions: TilBuciContraptions
## narrative.json catalogue (items/cards/dialogues) plus the running inventory.
var narrative: TilBuciNarrative
## Inventory and card battle panels (contraptions.json "inv"/"bs" groups).
var _inventory_overlay: TilBuciInventoryOverlay
var _battle_overlay: TilBuciBattleOverlay
## Decision flow options (contraptions.json "dflow").
var _dflow_overlay: TilBuciDflowOverlay
## instance.zoom curtain with the enlarged media.
var _zoom_overlay: TilBuciZoomOverlay
## Menu contraption (contraptions.json "menus").
var _menu_overlay: TilBuciMenuOverlay
## Integer variable and "select" actions of the open menu (an action list or a
## single action object, like parser.run in the Haxe player).
var _menu_variable: String = ""
var _menu_actions = null
## Message contraption (contraptions.json "messages").
var _message_overlay: TilBuciMessageOverlay
## Integer variable and "select" actions of the open message.
var _message_variable: String = ""
var _message_actions = null
## Dialogue runtime state (dialogue.loadgroup/start/next/... actions).
var _dialogue_folder: String = ""
var _dialogue: Dictionary = {}
var _diag_last_col: String = ""
var _diag_last_asset: String = ""
## Scene/keyframe where the dialogue was last applied. A periodic keyframe
## reload reapplies it only there, so it never leaks into other scenes that
## reuse the same instance names (the Haxe player keeps the payload when the
## asset path is unchanged).
var _diag_scene: String = ""
var _diag_keyframe: int = -1
var _diag_speech: AudioStreamPlayer
var notices: TilBuciNoticeOverlay
var _notice_keys: Dictionary = {}
## Alt text popup shown when the mouse or target hovers an instance.
var alt_text_overlay
var _alt_text_active: Array = []
## Native input dialogs and inline inputs used by the input.* actions.
var input_overlay: TilBuciInputOverlay
## axis -> last direction (-1, 0, 1) to fire analog inputs only on edges.
var _joy_axis_state: Dictionary = {}

var _backdrop: ColorRect
var _container: SubViewportContainer
var _viewport: SubViewport
var _stage: Control
var _instances: Dictionary = {}
var _sort_pending: bool = false
## Orientation the live instance layouts were applied for; drives the relayout
## when a "both" movie is resized into the other orientation.
var _applied_orientation: String = ""
var _moving: bool = false
var _background: TilBuciBackgroundContraption
var _background_id: String = ""
var _cover: TilBuciCoverContraption
var _cover_id: String = ""
var _interface_layer: Control
var _interfaces: Dictionary = {}
var _music_players: Dictionary = {}
var _sound_players: Dictionary = {}
var _music_volume: float = 1.0
var _sound_volume: float = 1.0
## Scene world receives the zoom/pan transform; the stage only clips it.
var _world: Control
var _scene_tween: Tween
## Advances the scene keyframes automatically (Haxe Actuate tween + nextKeyframe).
var _keyframe_timer: Timer
var _drag_node: TilBuciInstanceNode
var _drag_offset: Vector2 = Vector2.ZERO
var _drag_events: Dictionary = {}
var _drag_start: Vector2 = Vector2.ZERO
var _dragging: bool = false
var _clickthrough_press: bool = false
var _clickthrough_hover: TilBuciInstanceNode
var _zoomed_node: TilBuciInstanceNode

## Target navigation (target.* actions).
var _target: TilBuciTarget
var _target_visible: bool = false
var _target_step: int = 8
## Logical position the smooth target movement is heading to.
var _target_goal: Vector2 = Vector2.ZERO
var _target_timer: Timer
var _target_over: String = ""
var _target_definition: Dictionary = {}
var _target_graphic_id: String = ""
## Offset used when an instance is activated and starts dragging via target.
var _target_click_offset: Vector2 = Vector2.ZERO
var _target_click_pending: bool = false
## Held direction and timer used to repeat target movement while a key is held.
var _target_repeat_direction: String = ""
var _target_repeat_elapsed: float = 0.0
var _target_repeat_ready: bool = false


func _enter_tree() -> void:
	# Registering here (instead of _ready) also covers surfaces reparented by
	# the host: every entry takes the input focus from the previous ones.
	if not TilBuciSurface._live_surfaces.has(self):
		TilBuciSurface._live_surfaces.append(self)
	set_focus()


func _ready() -> void:
	set_process(false)
	_ensure_initialized()
	_layout_viewport()
	if not autoload_movie_id.is_empty():
		load_movie_id(autoload_movie_id)
	elif not autoload_movie_zip.is_empty():
		load_zip(autoload_movie_zip)


## Builds the internal nodes on first use, so the surface also works when it is
## driven before _ready (for example by tools or tests).
func _ensure_initialized() -> void:
	if repository == null:
		repository = TilBuciMovieRepository.new()
	if _viewport == null:
		_build_nodes()
	if engine == null:
		engine = TilBuciScriptEngine.new(self)
		engine.action_failed.connect(_on_action_failed)
		engine.external_called.connect(_on_external_call)


func _exit_tree() -> void:
	var was_focused := _input_focused
	TilBuciSurface._live_surfaces.erase(self)
	if not was_focused:
		return
	# Focus the newest remaining surface of the same tree.
	var next: TilBuciSurface = null
	for candidate in TilBuciSurface._live_surfaces:
		if not (candidate is TilBuciSurface) or not is_instance_valid(candidate):
			continue
		if candidate.get_tree() == get_tree():
			next = candidate
	if next != null:
		next._apply_input_focus(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_viewport()


## --- input focus ------------------------------------------------------------

## Makes this surface the one receiving keyboard/joystick input and disables the
## others displayed in the same tree. A newly created surface takes the focus
## automatically, so a host showing several movies can switch with set_focus().
func set_focus() -> void:
	_apply_input_focus(true)
	for candidate in TilBuciSurface._live_surfaces:
		if candidate == self or not (candidate is TilBuciSurface):
			continue
		if not is_instance_valid(candidate):
			continue
		if candidate.get_tree() == get_tree():
			candidate._apply_input_focus(false)


func is_input_focused() -> bool:
	return _input_focused


func _apply_input_focus(focused: bool) -> void:
	_input_focused = focused
	set_process_unhandled_input(focused)


## --- public API -------------------------------------------------------------

func register_movie(movie_id: String, movie_dir: String) -> void:
	_ensure_initialized()
	repository.register(movie_id, movie_dir)


func set_launch_params(params: Dictionary) -> void:
	_ensure_initialized()
	launch_params = params.duplicate(true)
	# "sn" injects an extra snippet group into the running movie.
	if not launch_params.has("sn"):
		return
	var injected = launch_params["sn"]
	if injected is String:
		var parsed = JSON.parse_string(String(injected))
		if parsed is Dictionary:
			engine.snippets.register_group_group("sn", parsed)
		elif parsed is Array:
			engine.snippets.register_group_group("sn", {"sn": parsed})
		else:
			TilBuciLog.warning("surface", "Invalid sn parameter", {"sn": String(injected).substr(0, 80)})
	elif injected is Dictionary:
		engine.snippets.register_group_group("sn", injected)


## Runs a TilBuci action list on the movie currently displayed.
##
## This is the host entry point, equivalent to
## com.tilbuci.script.ScriptParser.run(scr, false) from the Haxe player: the
## argument is the same JSON the editor exports, with "ac", "param" and the
## event lists (then, else, ok, cancel, tick, end, success, error).
## A single object runs one action; an array runs every entry in order and
## nested arrays are accepted.
##
## Array and Dictionary values are also accepted, so GDScript code does not
## need to stringify the script.
##
## Returns false when no movie is loaded, when the text is not valid JSON or
## when an action could not be executed. Actions refused by the profile are
## reported through the action_failed signal and do not abort the list, so the
## movie keeps running.
##
## Variables keep the TilBuci syntax: "$name" (string), "?name" (bool),
## "#name" (number) and the "_CONTENT*"/"_HADINTERACTION" aliases.
func run(script_value) -> bool:
	_ensure_initialized()
	if movie == null:
		TilBuciLog.warning("surface", "run() called without a loaded movie", {
			"script": str(script_value).substr(0, 120),
		})
		return false
	if script_value is String:
		return engine.run_script(String(script_value))
	return engine.run_parsed(script_value)


## Registers the callable a movie reaches through system.calljs. The action's
## first parameter is the name registered here; up to seven string arguments
## are forwarded in order.
func register_host_call(callback_name: String, callback: Callable) -> bool:
	_ensure_initialized()
	return engine.register_host_call(callback_name, callback)


func unregister_host_call(callback_name: String) -> void:
	if engine != null:
		engine.unregister_host_call(callback_name)


func has_host_call(callback_name: String) -> bool:
	return engine != null and engine.has_host_call(callback_name)


## Current location of the player, for hosts that display or log it.
##
## Returns five strings, in this order:
## [movie title, movie id, scene title, scene id, current keyframe].
## Titles fall back to the identifier when the movie/scene has no title, and
## empty strings are returned while nothing is loaded. The keyframe is the
## zero-based index currently displayed, as text (same shape as the Haxe API).
func tilbuci_getinfo() -> PackedStringArray:
	_ensure_initialized()
	var info := PackedStringArray()
	var movie_title := ""
	var movie_id := ""
	if movie != null:
		movie_id = movie.id
		movie_title = movie.title if not movie.title.is_empty() else movie.id
	var scene_title := ""
	var scene_id := ""
	if scene != null:
		scene_id = scene.id
		scene_title = scene.title if not scene.title.is_empty() else scene.id
	info.append(movie_title)
	info.append(movie_id)
	info.append(scene_title)
	info.append(scene_id)
	info.append(str(current_keyframe))
	return info


## Loads the movie with the given id when the repository knows it.
##
## Returns false when the id is unknown to the repository (or when the movie
## has no usable start scene) and reports the reason through load_failed, as
## load_movie_id() does. The current movie stays loaded on failure, except when
## the new movie fails after replacing the current state (start scene missing).
func tilbuci_setmovie(movie_id: String) -> bool:
	_ensure_initialized()
	return load_movie_id(movie_id)


## Loads a scene of the movie currently open, when the id exists in it.
##
## Returns false when no movie is loaded or the scene id is unknown, reporting
## the reason through load_failed; the rendered scene is preserved on failure.
func tilbuci_setscene(scene_id: String) -> bool:
	_ensure_initialized()
	if movie == null:
		_fail("no_movie")
		return false
	return goto_scene(scene_id)


## --- movie variables (ScriptParser.hx @:expose parity) ----------------------
##
## The Haxe player exposes these functions to the page hosting the movie.
## Here they are the GDScript equivalent: read/write the same variables the
## movie script uses. Getters return the stored value or the type default
## ("" / 0 / 0.0 / false) when the variable does not exist; setters resolve the
## same prefixes as the script ($ string, # number, ? bool), so a host can read
## a movie variable and write it back.

func tilbuci_getstring(variable_name: String) -> String:
	_ensure_initialized()
	return engine.vars.get_string(variable_name)


func tilbuci_getfloat(variable_name: String) -> float:
	_ensure_initialized()
	return engine.vars.get_float(variable_name)


func tilbuci_getint(variable_name: String) -> int:
	_ensure_initialized()
	return engine.vars.get_int(variable_name)


func tilbuci_getbool(variable_name: String) -> bool:
	_ensure_initialized()
	return engine.vars.get_bool(variable_name)


## Sets a string variable; both name and value accept the "$var" syntax.
func tilbuci_setstring(variable_name: String, value: String) -> void:
	_ensure_initialized()
	var name := engine.resolve_string(variable_name)
	if name.is_empty():
		return
	engine.vars.set_string(name, engine.resolve_string(value))


func tilbuci_setfloat(variable_name: String, value) -> void:
	_ensure_initialized()
	var name := engine.resolve_string(variable_name)
	if name.is_empty():
		return
	engine.vars.set_float(name, engine.resolve_float(value))


func tilbuci_setint(variable_name: String, value) -> void:
	_ensure_initialized()
	var name := engine.resolve_string(variable_name)
	if name.is_empty():
		return
	# Haxe rounds float values when setting an int (Math.round).
	var number: int
	if value is float:
		number = roundi(value)
	elif value is int:
		number = value
	else:
		number = engine.resolve_int(value)
	engine.vars.set_int(name, number)


func tilbuci_setbool(variable_name: String, value) -> void:
	_ensure_initialized()
	var name := engine.resolve_string(variable_name)
	if name.is_empty():
		return
	engine.vars.set_bool(name, engine.resolve_bool(value))


func load_zip(zip_path: String) -> bool:
	_ensure_initialized()
	var report := Importer.import_zip(zip_path)
	if not bool(report.get("ok", false)):
		_fail("import_failed:" + String(report.get("error", "")))
		return false
	var imported_id := String(report.get("movie_id", ""))
	# The repository scans once; register the fresh import so load_movie_id works
	# even when the surface already tried to open a movie before importing.
	repository.register(imported_id, String(report.get("movie_dir", "")))
	return load_movie_id(imported_id)


func load_movie_id(movie_id: String) -> bool:
	_ensure_initialized()
	var loaded := repository.open(movie_id)
	if loaded == null:
		_fail("movie_not_found:" + movie_id)
		return false
	return load_movie(loaded)


func load_movie(loaded: TilBuciMovie) -> bool:
	_ensure_initialized()
	if loaded == null:
		_fail("movie_null")
		return false
	clear()
	movie = loaded
	if input_overlay != null:
		input_overlay.set_theme_json(movie.theme)
	if alt_text_overlay != null:
		alt_text_overlay.set_theme_json(movie.theme)
	animation_mode = movie.animation
	_refresh_movie_background()
	contraptions = TilBuciContraptions.load_from_file(loaded.dir.path_join("contraptions.json"))
	TilBuciLog.info("surface", "Contraptions loaded", contraptions.summary())
	narrative = TilBuciNarrative.load_from_file(loaded.dir.path_join("narrative.json"))
	TilBuciLog.info("surface", "Narrative loaded", narrative.summary())
	engine.clear_all_timers()
	engine.vars.clear_all()
	engine.snippets.clear()
	# Haxe loadMovie calls parser.clearStringFile() and starts from the new
	# movie data (text globals), so both dictionaries belong to the old movie.
	engine.loaded_strings.clear()
	engine.text_globals.clear()
	_layout_viewport()
	movie_loaded.emit(movie.id)
	if movie.start_scene.is_empty() or not movie.has_scene(movie.start_scene):
		_fail("start_scene_missing:" + movie.start_scene)
		return false
	if not goto_scene(movie.start_scene):
		return false
	# movie.scstart runs inside goto_scene (every scene load, like the Haxe
	# Player); movie.acstart only when the movie starts.
	engine.run(movie.acstart, true)
	return true


func goto_scene(scene_id: String, record_history: bool = true) -> bool:
	if _moving:
		TilBuciLog.warning("surface", "Reentrant scene change ignored", {"scene": scene_id})
		return false
	if movie == null:
		_fail("no_movie")
		return false
	var loaded := movie.scene(scene_id)
	if loaded == null:
		_fail("scene_not_found:" + scene_id)
		return false
	_moving = true
	if record_history and scene != null:
		scene_history.append(scene.id)
	_stop_keyframe_timer()
	# Haxe SceneData.load calls contraptions.removeContraptions(), which hides
	# the decision flow, the menus, forms and any instance zoom on scene load.
	_zoomed_node = null
	_hide_zoom_overlay()
	_hide_dflow()
	hide_menu()
	hide_form()
	hide_message()
	# Haxe always displays a scene through loadKeyframe(), which animates the
	# first keyframe: instances shared with the previous scene glide from their
	# old layout, new ones enter from the centre and unused ones exit. Only the
	# very first load (no previous scene, cleared by load_movie) is instant.
	var animate := scene != null
	scene = loaded
	_layout_viewport()
	_build_keyframe(0, animate)
	scene_changed.emit(scene.id)
	_moving = false
	# Loading a keyframe resumes playback, as MovieArea.loadKeyframe does.
	playing = true
	var target_scene := scene.id
	engine.run(movie.scstart, true)
	if scene == null or scene.id != target_scene:
		return true
	engine.run(loaded.acstart, true)
	if scene == null or scene.id != target_scene:
		return true
	_restart_keyframe_timer()
	return true


func load_keyframe(index: int, animate: bool = true) -> bool:
	if scene == null:
		return false
	if _moving:
		TilBuciLog.warning("surface", "Reentrant keyframe change ignored", {"keyframe": index})
		return false
	if index < 0 or index >= scene.keyframe_count():
		_fail("keyframe_out_of_range:%d" % index)
		return false
	_moving = true
	_build_keyframe(index, animate)
	keyframe_changed.emit(index)
	_moving = false
	# Haxe loadKeyframe resumes a paused scene and restarts the timing.
	if not playing:
		play()
	_restart_keyframe_timer()
	return true


## Haxe runs scene.ackeyframes[currentKeyframe] when the keyframe animation
## finishes, then chooses the next keyframe (or keeps the current one when the
## scene is static). Scenes play automatically unless static or paused.
func _on_keyframe_end() -> void:
	if not playing or _moving or scene == null or movie == null:
		return
	var scene_before := scene.id
	var keyframe_before := current_keyframe
	var events := scene.keyframe_actions(current_keyframe)
	if not events.is_empty():
		engine.run(events, true)
	if scene == null or _moving:
		return
	# The actions may have loaded another scene/keyframe; that load already
	# restarted the timer, like loadKeyframe() in the Haxe player.
	if scene.id != scene_before or current_keyframe != keyframe_before:
		return
	if not playing:
		return
	if scene.static_scene:
		load_keyframe(current_keyframe)
		return
	var next := current_keyframe + 1
	if next >= scene.keyframe_count():
		next = clampi(scene.loop, 0, maxi(0, scene.keyframe_count() - 1))
	load_keyframe(next)


## The keyframe timer is created once and reused: keyframes change every
## movie.time (0.5-1 s in the fixtures) and creating/freeing a node per change
## would add allocation churn to the steady state.
func _ensure_keyframe_timer() -> Timer:
	if _keyframe_timer == null or not is_instance_valid(_keyframe_timer):
		_keyframe_timer = Timer.new()
		_keyframe_timer.name = "TilBuciKeyframeTimer"
		_keyframe_timer.one_shot = true
		_keyframe_timer.timeout.connect(_on_keyframe_end)
		add_child(_keyframe_timer)
	return _keyframe_timer


## Mirrors system.setkftime: movie.time is stored in seconds and values below
## 250 ms are refused without changing the current time.
func set_keyframe_time_ms(milliseconds: int) -> bool:
	if milliseconds < 250 or movie == null:
		return false
	movie.time = float(milliseconds) / 1000.0
	return true


func _restart_keyframe_timer() -> void:
	var timer := _ensure_keyframe_timer()
	timer.stop()
	if not playing or scene == null or not is_inside_tree():
		return
	timer.wait_time = _layout_duration(
		1.0 if movie == null else maxf(0.05, movie.time))
	timer.start()


func _stop_keyframe_timer() -> void:
	if _keyframe_timer != null and is_instance_valid(_keyframe_timer):
		_keyframe_timer.stop()


func next_keyframe() -> bool:
	if scene == null:
		return false
	if current_keyframe + 1 >= scene.keyframe_count():
		return false
	return load_keyframe(current_keyframe + 1)


func previous_keyframe() -> bool:
	if scene == null or current_keyframe - 1 < 0:
		return false
	return load_keyframe(current_keyframe - 1)


func play() -> void:
	playing = true
	for node in _instances.values():
		if node is TilBuciInstanceNode:
			node.play_media()
	if scene != null:
		for instance_name in scene.instance_names(current_keyframe):
			var definition := scene.instance_definition(instance_name, current_keyframe)
			if definition != null and not definition.play:
				_instance_node(instance_name).pause_media()
	if _keyframe_timer != null and is_instance_valid(_keyframe_timer):
		if _keyframe_timer.is_stopped():
			_restart_keyframe_timer()
		else:
			_keyframe_timer.paused = false
	elif scene != null:
		_restart_keyframe_timer()


func pause() -> void:
	playing = false
	for node in _instances.values():
		if node is TilBuciInstanceNode:
			node.pause_media()
	if _keyframe_timer != null and is_instance_valid(_keyframe_timer):
		_keyframe_timer.paused = true


func instance_node(instance_name: String) -> TilBuciInstanceNode:
	return _instance_node(instance_name)


func instance_names() -> PackedStringArray:
	var names := PackedStringArray()
	for key in _instances.keys():
		names.append(String(key))
	names.sort()
	return names


func instance_count() -> int:
	return _instances.size()


func orientation() -> String:
	return _current_orientation()


func logical_size() -> Vector2i:
	if movie == null:
		return Vector2i(1920, 1080)
	return movie.screen.logical_size(_current_orientation())


## Rect really used by the movie inside the surface (letterboxed area).
func display_rect() -> Rect2:
	if _container == null:
		return Rect2()
	return Rect2(_container.position, _container.size * _container.scale)


## Maps a point from surface coordinates into movie logical coordinates,
## undoing the letterbox and the scene pan/zoom.
func logical_position(surface_point: Vector2) -> Vector2:
	return _world_pointer(surface_point)


func clear() -> void:
	if engine != null:
		engine.clear_all_timers()
	_reset_contraptions()
	clear_notices()
	_hide_alt_text_popup()
	if alt_text_overlay != null:
		alt_text_overlay.set_theme_json("")
	if input_overlay != null:
		input_overlay.clear()
		input_overlay.set_theme_json("")
	for node in _instances.values():
		if node is Node and is_instance_valid(node):
			node.queue_free()
	_instances.clear()
	contraptions = null
	narrative = null
	_reset_dialogue()
	scene = null
	movie = null
	scene_history.clear()
	current_keyframe = 0
	_moving = false
	playing = true
	_stop_keyframe_timer()
	_drag_node = null
	_drag_events = {}
	_zoomed_node = null
	_hide_zoom_overlay()
	hide_menu()
	hide_message()
	hide_target()
	clear_target_graphic()
	_joy_axis_state.clear()
	_kill_scene_tween()
	if _world != null and is_instance_valid(_world):
		_world.position = Vector2.ZERO
		_world.scale = Vector2.ONE


## --- contraptions (godot-core) ----------------------------------------------

func show_background(background_id: String) -> bool:
	if contraptions == null:
		TilBuciLog.warning("contraptions", "Movie without contraptions.json", {"id": background_id})
		return false
	if _background == null:
		_build_nodes()
	var entry := contraptions.background(background_id)
	if entry.is_empty():
		TilBuciLog.warning("contraptions", "Background not found", {"id": background_id})
		return false
	if not _background.load_entry(entry, movie, _media_resolver()):
		return false
	_background_id = background_id
	if not _refresh_background():
		return false
	background_changed.emit(background_id)
	return true


func hide_background() -> void:
	var had := not _background_id.is_empty()
	_background_id = ""
	if _background != null and is_instance_valid(_background):
		_background.clear()
	if had:
		background_changed.emit("")


func background_visible() -> bool:
	return _background != null and is_instance_valid(_background) and _background.visible


func background_id() -> String:
	return _background_id


func show_cover(cover_id: String) -> bool:
	if contraptions == null:
		TilBuciLog.warning("contraptions", "Movie without contraptions.json", {"id": cover_id})
		return false
	if _cover == null:
		_build_nodes()
	var entry := contraptions.cover(cover_id)
	if entry.is_empty():
		TilBuciLog.warning("contraptions", "Cover not found", {"id": cover_id})
		return false
	if not _cover.load_entry(entry, movie, _media_resolver()):
		return false
	_cover_id = cover_id
	return _refresh_cover()


func hide_cover() -> void:
	_cover_id = ""
	if _cover != null and is_instance_valid(_cover):
		_cover.clear()


func cover_visible() -> bool:
	return _cover != null and is_instance_valid(_cover) and _cover.visible


func cover_id() -> String:
	return _cover_id


## --- message contraption (contraptions.json "messages") ---------------------

## Shows a message layout (contraption.message): dims the movie with the Haxe
## 50% curtain and centers the configured panel with the text and options.
## Any previous message is hidden first; the message stays open until
## contraption.messagehide or a scene change.
func show_message(message_id: String, message_text: String, labels: Array,
		variable: String, select_actions = null) -> bool:
	_ensure_initialized()
	hide_message()
	if movie == null or contraptions == null or _message_overlay == null:
		return false
	if not contraptions.has_message(message_id):
		TilBuciLog.warning("contraptions", "Message not found", {"id": message_id})
		return false
	if _message_overlay.movie != movie \
			or _message_overlay.layout_id != message_id:
		var parser := Callable(engine, "parse_text") if engine != null else Callable()
		var entry := contraptions.message(message_id)
		if not _message_overlay.setup(movie, entry, _media_resolver(), parser):
			TilBuciLog.warning("contraptions", "Message media unavailable",
				{"id": message_id})
			return false
	if not _message_overlay.show_message(message_text, labels,
			Vector2(logical_size())):
		return false
	_message_variable = variable
	if select_actions is Array or select_actions is Dictionary:
		_message_actions = select_actions
	else:
		_message_actions = null
	_apply_click_through()
	return true


func hide_message() -> void:
	if _message_overlay != null and is_instance_valid(_message_overlay):
		_message_overlay.hide_message()
	_message_variable = ""
	_message_actions = null
	_apply_click_through()


func message_open() -> bool:
	return _message_overlay != null and is_instance_valid(_message_overlay) \
		and _message_overlay.is_open()


## Overlay used by contraption.message (null before the surface is initialised).
func message_overlay() -> TilBuciMessageOverlay:
	return _message_overlay


## Index of the message option under a movie logical point (-1 when closed or
## the point misses every button).
func message_option_at(point: Vector2) -> int:
	if not message_open():
		return -1
	return _message_overlay.option_at(point)


## Stores the zero-based choice in the integer variable and runs "select"; the
## message stays on screen unless the actions call contraption.messagehide.
func _on_message_selected(index: int) -> void:
	if engine == null:
		return
	if not _message_variable.is_empty():
		engine.vars.set_int(_message_variable, index)
	if _message_actions != null:
		engine.run(_message_actions, true)
	_apply_click_through()


## --- menu contraption (contraptions.json "menus") ---------------------------

## Shows a menu layout (contraption.menu). Any previous menu is hidden first,
## like Contraptions.menuShow, and the menu stays open after a selection (the
## movie must run contraption.menuhide to remove it).
func show_menu(menu_id: String, labels: Array, variable: String,
		select_actions, placement: String, px: int, py: int) -> bool:
	_ensure_initialized()
	hide_menu()
	if movie == null or contraptions == null or _menu_overlay == null:
		return false
	if not contraptions.has_menu(menu_id):
		TilBuciLog.warning("contraptions", "Menu not found", {"id": menu_id})
		return false
	if _menu_overlay.movie != movie or _menu_overlay.layout_id != menu_id:
		var parser := Callable(engine, "parse_text") if engine != null else Callable()
		var entry := contraptions.menu(menu_id)
		if not _menu_overlay.setup(movie, entry, _media_resolver(), parser):
			TilBuciLog.warning("contraptions", "Menu media unavailable", {"id": menu_id})
			return false
	var texts: Array = []
	for label in labels:
		texts.append(String(label))
	if not _menu_overlay.show_menu(texts, Vector2(logical_size()), placement, px, py):
		return false
	_menu_variable = variable
	if select_actions is Array or select_actions is Dictionary:
		_menu_actions = select_actions
	else:
		_menu_actions = null
	_apply_click_through()
	return true


func hide_menu() -> void:
	if _menu_overlay != null and is_instance_valid(_menu_overlay):
		_menu_overlay.hide_menu()
	_menu_variable = ""
	_menu_actions = null
	_apply_click_through()


func menu_open() -> bool:
	return _menu_overlay != null and is_instance_valid(_menu_overlay) \
		and _menu_overlay.is_open()


## Overlay used by contraption.menu (null before the surface is initialised).
func menu_overlay() -> TilBuciMenuOverlay:
	return _menu_overlay


## --- forms contraption (contraptions.json "forms") --------------------------

## Shows a form layout (contraption.form). Any previous form is hidden first
## and the new one is positioned at (px, py) in movie logical coordinates.
## The ok/cancel events run when the matching graphic buttons are pressed.
func show_form(form_id: String, px: float = 0.0, py: float = 0.0,
		ok_events = null, cancel_events = null) -> bool:
	_ensure_initialized()
	hide_form()
	if movie == null or contraptions == null or input_overlay == null:
		return false
	if not contraptions.has_form(form_id):
		TilBuciLog.warning("contraptions", "Form not found", {"id": form_id})
		return false
	var on_ok := Callable()
	if ok_events != null:
		on_ok = Callable(self, "_run_form_events").bind(ok_events)
	var on_cancel := Callable()
	if cancel_events != null:
		on_cancel = Callable(self, "_run_form_events").bind(cancel_events)
	var shown := input_overlay.show_form(form_id,
		contraptions.form_elements(form_id), px, py, movie,
		_media_resolver(), Callable(self, "_parse_form_value"),
		on_ok, on_cancel)
	if shown:
		TilBuciLog.info("contraptions", "Form shown", {
			"id": form_id,
			"elements": contraptions.form_elements(form_id).size(),
			"position": Vector2(px, py),
		})
	_apply_click_through()
	return shown


func hide_form() -> void:
	if input_overlay != null and is_instance_valid(input_overlay):
		input_overlay.hide_form()
	_apply_click_through()


func form_visible() -> bool:
	return input_overlay != null and is_instance_valid(input_overlay) \
		and input_overlay.form_visible()


func current_form() -> String:
	if input_overlay == null or not is_instance_valid(input_overlay):
		return ""
	return input_overlay.current_form()


func set_form_value(input_name: String, value: String) -> bool:
	if input_overlay == null or not is_instance_valid(input_overlay):
		return false
	return input_overlay.set_form_value(input_name, value)


func set_form_stepper(input_name: String, minimum: int, maximum: int,
		step: int) -> bool:
	if input_overlay == null or not is_instance_valid(input_overlay):
		return false
	return input_overlay.set_form_stepper(input_name, minimum, maximum, step)


func get_form_value(input_name: String) -> String:
	if input_overlay == null or not is_instance_valid(input_overlay):
		return ""
	return input_overlay.get_form_value(input_name)


func _run_form_events(events) -> void:
	if engine != null and events != null:
		engine.run(events, true)


func _parse_form_value(value: String, kind: String) -> Variant:
	if engine == null:
		return value
	match kind:
		"numeric":
			return engine.resolve_int(value)
		"toggle":
			return engine.resolve_bool(value)
		_:
			return engine.resolve_string(value)


## Index of the menu option under a stage point (-1 when the menu is closed or
## the point misses every button).
func menu_option_at(point: Vector2) -> int:
	if not menu_open():
		return -1
	return _menu_overlay.option_at(point)


## Stores the 1-based choice in the integer variable and runs the "select"
## actions (Contraptions.onMenuSelect keeps the menu on screen).
func _on_menu_selected(value: int) -> void:
	if engine == null:
		return
	if not _menu_variable.is_empty():
		engine.vars.set_int(_menu_variable, value)
	if _menu_actions != null:
		engine.run(_menu_actions, true)


func show_interface(interface_id: String, pos_x: float = 0.0, pos_y: float = 0.0) -> bool:
	if contraptions == null or not contraptions.has_interface(interface_id):
		TilBuciLog.warning("contraptions", "Interface not found", {"id": interface_id})
		return false
	hide_interface(interface_id)
	if _interface_layer == null:
		_build_nodes()
	var node := TilBuciInterfaceContraption.new()
	node.name = "Interface_" + interface_id
	node.position = Vector2(pos_x, pos_y)
	node.size = Vector2(logical_size())
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.element_activated.connect(_on_interface_activated)
	_interface_layer.add_child(node)
	if not node.setup(interface_id, contraptions.interface_elements(interface_id),
			movie, _media_resolver(), self):
		node.queue_free()
		return false
	_interfaces[interface_id] = node
	interface_changed.emit(interface_id, true)
	TilBuciLog.info("contraptions", "Interface shown", {
		"id": interface_id,
		"elements": node.element_count(),
		"position": Vector2(pos_x, pos_y),
	})
	return true


func hide_interface(interface_id: String) -> void:
	if not _interfaces.has(interface_id):
		return
	var node = _interfaces[interface_id]
	_interfaces.erase(interface_id)
	if node is Node and is_instance_valid(node):
		if node is TilBuciInterfaceContraption:
			(node as TilBuciInterfaceContraption).stop_playback()
		node.queue_free()
	interface_changed.emit(interface_id, false)


func hide_all_interfaces() -> void:
	for interface_key in _interfaces.keys():
		var node = _interfaces[interface_key]
		if node is Node and is_instance_valid(node):
			if node is TilBuciInterfaceContraption:
				(node as TilBuciInterfaceContraption).stop_playback()
			node.queue_free()
		interface_changed.emit(String(interface_key), false)
	_interfaces.clear()


func interface_node(interface_id: String) -> TilBuciInterfaceContraption:
	var node = _interfaces.get(interface_id, null)
	if node is TilBuciInterfaceContraption:
		return node
	return null


func interface_count() -> int:
	return _interfaces.size()


func interface_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for interface_key in _interfaces.keys():
		ids.append(String(interface_key))
	ids.sort()
	return ids


func set_interface_text(interface_id: String, content: String) -> bool:
	var node := interface_node(interface_id)
	if node == null:
		return false
	return node.set_text(content)


func set_interface_frame(interface_id: String, frame: int) -> bool:
	var node := interface_node(interface_id)
	if node == null:
		return false
	return node.set_frame(maxi(0, frame))


func play_interface_animation(interface_id: String) -> bool:
	var node := interface_node(interface_id)
	if node == null:
		return false
	return node.play_map()


func pause_interface_animation(interface_id: String) -> bool:
	var node := interface_node(interface_id)
	if node == null:
		return false
	return node.pause_map()


## contraption.interfacepbinstance: connects the interface playback controls to
## an instance (video/audio/timed asset).
func connect_interface_instance(interface_id: String,
		instance_name: String) -> bool:
	var node := interface_node(interface_id)
	if node == null:
		return false
	return node.connect_instance(instance_name)


## contraption.interfacepbscene: connects the interface playback controls to the
## scene playback (surface play/pause and keyframe progress).
func connect_interface_scene(interface_id: String) -> bool:
	var node := interface_node(interface_id)
	if node == null:
		return false
	return node.connect_scene()


## --- narrative (inventory and card battle) ----------------------------------

## inventory.show: opens the "inv" contraption. The events object is kept so its
## "complete" list runs when the panel closes, like the Haxe inventoryShow().
func show_inventory(events: Dictionary = {}) -> bool:
	_ensure_initialized()
	if contraptions == null or not contraptions.has_inventory("inv"):
		TilBuciLog.warning("narrative", "Movie has no inventory contraption")
		return false
	if _inventory_overlay == null:
		_build_nodes()
	_inventory_overlay.setup(self, movie, narrative)
	var opened := _inventory_overlay.open(contraptions.inventory("inv"), events)
	_apply_click_through()
	return opened


## inventory.close and the panel close button.
func hide_inventory() -> bool:
	if _inventory_overlay == null:
		return false
	var closed := _inventory_overlay.close()
	_apply_click_through()
	return closed


func inventory_open() -> bool:
	return _inventory_overlay != null and _inventory_overlay.is_open()


func inventory_overlay() -> TilBuciInventoryOverlay:
	return _inventory_overlay


## battle.show: opens the "bs" contraption with the given card lists.
func show_battle(player_cards: Array, opponent_cards: Array,
		win_events: Array = [], loose_events: Array = []) -> bool:
	_ensure_initialized()
	if contraptions == null or not contraptions.has_battle("bs"):
		TilBuciLog.warning("narrative", "Movie has no battle contraption")
		return false
	if _battle_overlay == null:
		_build_nodes()
	_battle_overlay.setup(self, movie, narrative)
	var opened := _battle_overlay.open(contraptions.battle("bs"), player_cards,
		opponent_cards, win_events, loose_events)
	_apply_click_through()
	return opened


## battle.close and the panel close button.
func hide_battle() -> bool:
	if _battle_overlay == null:
		return false
	var closed := _battle_overlay.close()
	_apply_click_through()
	return closed


func battle_open() -> bool:
	return _battle_overlay != null and _battle_overlay.is_open()


func battle_overlay() -> TilBuciBattleOverlay:
	return _battle_overlay


func dflow_open() -> bool:
	return _dflow_overlay != null and _dflow_overlay.is_open()


func dflow_overlay() -> TilBuciDflowOverlay:
	return _dflow_overlay


## Activates a decision-flow option as if its button was clicked.
func activate_dflow_option(index: int) -> bool:
	if _dflow_overlay == null:
		return false
	return _dflow_overlay.activate(index)


## battle.setattribute / battle.setopponent (attr is 0-based here).
func battle_set_attributes(is_player: bool, attr: int, gain: int, add: int, rem: int) -> bool:
	if _battle_overlay == null:
		return false
	return _battle_overlay.set_attributes(is_player, attr, gain, add, rem)


## --- dialogues (dialogue.*) --------------------------------------------------

## dialogue.loadgroup: loads media/dialogues/<code>.json into the narrative and
## remembers the active folder (Haxe ScriptParser._currDiag/DialogueFolder).
func load_dialogue_group(group_id: String) -> bool:
	_ensure_initialized()
	if narrative == null or not narrative.has_dialogue_group(group_id):
		TilBuciLog.warning("narrative", "Dialogue group not found", {"group": group_id})
		return false
	var folder := narrative.dialogue_group(group_id)
	var code := TilBuciUtil.to_string_safe(folder.get("code", ""), "")
	var path := movie.media_dir().path_join("dialogues").path_join(code + ".json")
	if engine != null:
		var resolved = engine.resolve_media_path(path)
		if resolved is String and not String(resolved).is_empty():
			path = String(resolved)
	narrative.clear_dialogue_contents()
	if not narrative.load_dialogue_contents(group_id, path):
		return false
	_dialogue_folder = group_id
	return true


## dialogue.start: shows the first line of a dialogue declared by the group.
func dialogue_start(diag_id: String) -> bool:
	if narrative == null or _dialogue_folder.is_empty():
		return false
	var diag := narrative.dialogue(_dialogue_folder, diag_id)
	if diag.is_empty():
		TilBuciLog.warning("narrative", "Dialogue not found", {"diag": diag_id})
		return false
	_dialogue = diag
	_dialogue["current"] = 0
	_show_dialogue()
	return true


func dialogue_next() -> bool:
	if _dialogue.is_empty():
		return false
	var lines: Array = _dialogue.get("lines", [])
	if lines.is_empty():
		return false
	_dialogue["current"] = mini(int(_dialogue.get("current", 0)) + 1, lines.size() - 1)
	_show_dialogue()
	return true


func dialogue_previous() -> bool:
	if _dialogue.is_empty():
		return false
	var lines: Array = _dialogue.get("lines", [])
	if lines.is_empty():
		return false
	_dialogue["current"] = maxi(int(_dialogue.get("current", 0)) - 1, 0)
	_show_dialogue()
	return true


func dialogue_first() -> bool:
	if _dialogue.is_empty():
		return false
	_dialogue["current"] = 0
	_show_dialogue()
	return true


func dialogue_last() -> bool:
	if _dialogue.is_empty():
		return false
	var lines: Array = _dialogue.get("lines", [])
	if lines.is_empty():
		return false
	_dialogue["current"] = lines.size() - 1
	_show_dialogue()
	return true


## dialogue.close: releases the visibilities fixed by the dialogue and stops the
## speech playback (Haxe DialogueNarrative.close()).
func dialogue_close() -> bool:
	if _dialogue.is_empty():
		return false
	for prop in ["navprev", "navnext", "navend", "instexpr"]:
		var instance_name := TilBuciUtil.to_string_safe(_dialogue.get(prop, ""), "")
		if instance_name.is_empty():
			continue
		var node := _instance_node(instance_name)
		if node != null:
			node.clear_prop("visible")
	_stop_dialogue_speech()
	_dialogue = {}
	_diag_last_col = ""
	_diag_last_asset = ""
	return true


func dialogue_active() -> bool:
	return not _dialogue.is_empty()


func dialogue_line_index() -> int:
	return int(_dialogue.get("current", 0)) if not _dialogue.is_empty() else -1


func dialogue_line_count() -> int:
	if _dialogue.is_empty():
		return 0
	return TilBuciUtil.to_array(_dialogue.get("lines", [])).size()


func dialogue_text() -> String:
	var lines: Array = _dialogue.get("lines", [])
	var index := int(_dialogue.get("current", 0))
	if index < 0 or index >= lines.size():
		return ""
	var line = lines[index]
	return TilBuciUtil.to_string_safe(line.get("text", ""), "") if line is Dictionary else ""


func dialogue_folder() -> String:
	return _dialogue_folder


func _show_dialogue(start_speech: bool = true) -> void:
	if _dialogue.is_empty():
		return
	var lines: Array = _dialogue.get("lines", [])
	if lines.is_empty():
		return
	var index := clampi(int(_dialogue.get("current", 0)), 0, lines.size() - 1)
	_dialogue["current"] = index
	var line = lines[index]
	if not (line is Dictionary):
		return
	# Remember where the dialogue is applied: only a rebuild of this exact
	# scene/keyframe should reapply it.
	_diag_scene = scene.id if scene != null else ""
	_diag_keyframe = current_keyframe
	# Text (InstanceImage.setText -> ParagraphImage.parseString).
	var text_instance := TilBuciUtil.to_string_safe(_dialogue.get("insttext", ""), "")
	if not text_instance.is_empty():
		var text_node := _instance_node(text_instance)
		if text_node != null:
			text_node.set_text_content(TilBuciUtil.to_string_safe(line.get("text", ""), ""))
	# Navigation visibility (fixed, like area.setVisible).
	_apply_dialogue_nav("navprev", index > 0)
	_apply_dialogue_nav("navnext", index < lines.size() - 1)
	_apply_dialogue_nav("navend", index >= lines.size() - 1)
	# Character name.
	var name_instance := TilBuciUtil.to_string_safe(_dialogue.get("instname", ""), "")
	if not name_instance.is_empty():
		var name_node := _instance_node(name_instance)
		if name_node != null:
			name_node.set_text_content(narrative.char_name(
				TilBuciUtil.to_string_safe(line.get("character", ""), "")))
	_apply_dialogue_expression(
		TilBuciUtil.to_string_safe(line.get("character", ""), ""),
		TilBuciUtil.to_string_safe(line.get("asset", ""), ""))
	if start_speech:
		_play_dialogue_speech(TilBuciUtil.to_string_safe(line.get("audio", ""), ""))


func _apply_dialogue_nav(prop: String, visible: bool) -> void:
	var instance_name := TilBuciUtil.to_string_safe(_dialogue.get(prop, ""), "")
	if instance_name.is_empty():
		return
	var node := _instance_node(instance_name)
	if node != null:
		node.set_bool_prop("visible", visible)


func _apply_dialogue_expression(character_id: String, asset_id: String) -> void:
	var instance_name := TilBuciUtil.to_string_safe(_dialogue.get("instexpr", ""), "")
	if instance_name.is_empty():
		return
	var node := _instance_node(instance_name)
	if node == null:
		return
	if asset_id.is_empty() or character_id.is_empty() or narrative == null or movie == null:
		node.set_bool_prop("visible", false)
		return
	var collection_id := narrative.char_collection(character_id)
	if collection_id.is_empty():
		node.set_bool_prop("visible", false)
		return
	var collection := movie.collection(collection_id)
	if collection == null:
		node.set_bool_prop("visible", false)
		return
	var expression := collection.asset(asset_id)
	if expression == null:
		node.set_bool_prop("visible", false)
		return
	node.collection = collection
	node.set_asset(expression)
	node.set_bool_prop("visible", true)
	_diag_last_col = collection_id
	_diag_last_asset = asset_id


func _play_dialogue_speech(media: String) -> void:
	_stop_dialogue_speech()
	if media.is_empty() or movie == null:
		return
	if _diag_speech == null or not is_instance_valid(_diag_speech):
		_diag_speech = AudioStreamPlayer.new()
		_diag_speech.name = "DialogueSpeech"
		add_child(_diag_speech)
	var path := movie.media_dir().path_join("audio").path_join(media)
	if engine != null:
		var resolved = engine.resolve_media_path(path)
		if resolved is String and not String(resolved).is_empty():
			path = String(resolved)
	var stream := TilBuciMediaLoader.load_audio(path)
	if stream == null:
		return
	_diag_speech.stream = stream
	_diag_speech.play()


func _stop_dialogue_speech() -> void:
	if _diag_speech != null and is_instance_valid(_diag_speech):
		_diag_speech.stop()
		_diag_speech.stream = null


## --- scene transform (zoom, pan, shake) -------------------------------------

func scene_zoom(percent: float) -> bool:
	_ensure_world()
	var factor := clampf(percent / 100.0, 0.01, 20.0)
	_kill_scene_tween()
	_world.scale = Vector2(factor, factor)
	if is_equal_approx(factor, 1.0):
		_world.position = Vector2.ZERO
	return true


func scene_change_zoom(delta_percent: float) -> bool:
	_ensure_world()
	_kill_scene_tween()
	var target := clampf(_world.scale.x + delta_percent / 100.0, 0.01, 20.0)
	_scene_tween = create_tween()
	_scene_tween.tween_property(_world, "scale", Vector2(target, target), 0.25)
	if is_equal_approx(target, 1.0):
		_world.position = Vector2.ZERO
	return true


func scene_reset() -> bool:
	_ensure_world()
	_kill_scene_tween()
	_world.position = Vector2.ZERO
	_world.scale = Vector2.ONE
	return true


func scene_position_reset() -> bool:
	_ensure_world()
	_kill_scene_tween()
	_world.position = Vector2.ZERO
	return true


func scene_move_center() -> bool:
	return _tween_scene_position(_scene_center_target())


func scene_move_top() -> bool:
	_ensure_world()
	return _tween_scene_position(Vector2(_world.position.x, 0.0))


func scene_move_bottom() -> bool:
	_ensure_world()
	return _tween_scene_position(Vector2(_world.position.x,
			logical_size().y - _scaled_scene_size().y))


func scene_move_left() -> bool:
	_ensure_world()
	return _tween_scene_position(Vector2(0.0, _world.position.y))


func scene_move_right() -> bool:
	_ensure_world()
	return _tween_scene_position(Vector2(logical_size().x - _scaled_scene_size().x,
			_world.position.y))


func scene_move(dx_percent: float, dy_percent: float) -> bool:
	_ensure_world()
	var scaled := _scaled_scene_size()
	var target := _world.position + Vector2(
			dx_percent / 100.0 * scaled.x, dy_percent / 100.0 * scaled.y)
	return _tween_scene_position(target)


## Jitters the scene for a while, restores it and runs the "end" event.
func scene_shake(duration: float, intensity: float, events: Dictionary = {}) -> bool:
	_ensure_world()
	_kill_scene_tween()
	var base := _world.position
	var length := maxf(0.05, duration)
	var steps := maxi(4, int(round(length * 20.0)))
	_scene_tween = create_tween()
	for _step in steps:
		var offset := Vector2(randf_range(-intensity, intensity), randf_range(-intensity, intensity))
		_scene_tween.tween_callback(_set_scene_position.bind(base + offset))
		_scene_tween.tween_interval(length / float(steps))
	_scene_tween.tween_callback(_set_scene_position.bind(base))
	if engine != null and not events.is_empty():
		_scene_tween.finished.connect(func() -> void: engine.run_event(events, "end"))
	return true


func scene_zoom_level() -> float:
	return 1.0 if _world == null else _world.scale.x


func scene_offset() -> Vector2:
	return Vector2.ZERO if _world == null else _world.position


## --- instance zoom and drag (startdrag/stopdrag are extended) ---------------

## Opens the zoom display for a picture or video instance (Haxe
## Contraptions.zoomInstance): the media is scaled to fit the stage minus a
## 10 px margin, centered over a 50% black curtain, the scene is paused and a
## click on the media closes it. Any other asset type returns false, exactly
## like the Haxe player, and an open zoom is unloaded.
func instance_zoom(instance_name: String) -> bool:
	var node := _instance_node(instance_name)
	if node == null or _zoom_overlay == null:
		return _abort_zoom()
	if not _zoom_overlay.open(node, Vector2(logical_size())):
		return _abort_zoom()
	_zoomed_node = node
	# Haxe pauses the area while the zoom is displayed.
	pause()
	_apply_click_through()
	return true


## Unloads a zoom that could not be shown (Haxe hides the overlay in its
## failure branch too), resuming the movie when one was open.
func _abort_zoom() -> bool:
	var had_zoom := _zoomed_node != null or zoom_overlay_open()
	_zoomed_node = null
	_hide_zoom_overlay()
	if had_zoom:
		play()
	_apply_click_through()
	return false


func close_zoom() -> bool:
	if _zoomed_node == null and not zoom_overlay_open():
		return false
	_zoomed_node = null
	_hide_zoom_overlay()
	# Haxe onZoomPClick/onZoomVClick always resume the area.
	play()
	_apply_click_through()
	return true


func _hide_zoom_overlay() -> void:
	if _zoom_overlay != null and is_instance_valid(_zoom_overlay):
		_zoom_overlay.clear_media()


## Overlay used by instance.zoom (null before the surface is initialised).
func zoom_overlay() -> TilBuciZoomOverlay:
	return _zoom_overlay


func zoom_overlay_open() -> bool:
	return _zoom_overlay != null and is_instance_valid(_zoom_overlay) \
		and _zoom_overlay.is_open()


func instance_clear_zoom(instance_name: String) -> bool:
	var node := _instance_node(instance_name)
	if node == null:
		return false
	node.clear_prop("width")
	node.clear_prop("height")
	node.clear_prop("x")
	node.clear_prop("y")
	if _zoomed_node == node:
		_zoomed_node = null
		_hide_zoom_overlay()
		play()
		_apply_click_through()
	return true


func is_zoomed(instance_name: String = "") -> bool:
	if _zoomed_node == null or not is_instance_valid(_zoomed_node):
		return false
	if instance_name.is_empty():
		return true
	return _zoomed_node.definition != null and _zoomed_node.definition.name == instance_name


func start_drag(instance_name: String, events: Dictionary = {}) -> bool:
	var node := _instance_node(instance_name)
	if node == null:
		return false
	_drag_node = node
	_drag_events = events if events != null else {}
	if _target_click_pending:
		# The target already knows where the click landed.
		_drag_offset = _target_click_offset
	else:
		var pointer := _world_pointer(get_local_mouse_position())
		_drag_offset = pointer - node.position
	return true


func stop_drag() -> bool:
	if _drag_node == null:
		return false
	_drag_node = null
	var events := _drag_events
	_drag_events = {}
	if engine != null and not events.is_empty():
		engine.run_event(events, "complete")
	return true


func is_dragging() -> bool:
	return _drag_node != null


func drag_instance_name() -> String:
	if _drag_node == null or _drag_node.definition == null:
		return ""
	return _drag_node.definition.name


func is_overlapping(first: String, second: String) -> bool:
	var first_node := _instance_node(first)
	var second_node := _instance_node(second)
	if first_node == null or second_node == null:
		return false
	var first_rect := Rect2(first_node.position, first_node.size)
	var second_rect := Rect2(second_node.position, second_node.size)
	return first_rect.intersects(second_rect)


## --- target navigation (target.*) -------------------------------------------

## Shows the target at the center of the movie and starts the hover check.
## Mirrors Target.show() from the Haxe player.
func show_target() -> void:
	_ensure_initialized()
	if _target == null:
		return
	stop_drag()
	var logical := Vector2(logical_size())
	# Haxe: usingTarget = round(area width / 64), clamped by the height.
	# target_speed scales the step (and therefore the held movement), default 2x.
	_target_step = maxi(1, roundi(
		minf(logical.x, logical.y) / 64.0 * maxf(0.25, target_speed)))
	_target_visible = true
	_target_goal = logical * 0.5
	_target.set_logical_position(_target_goal)
	_target.modulate.a = 1.0
	_target.set_active(true)
	_clear_target_hover()
	_target_repeat_direction = ""
	_target_repeat_elapsed = 0.0
	_target_repeat_ready = false
	set_process(true)
	_start_target_timer()
	_check_target_over()


func hide_target() -> void:
	_target_visible = false
	if _target != null and is_instance_valid(_target):
		_target.set_active(false)
	_stop_target_timer()
	_clear_target_hover()
	_target_repeat_direction = ""
	_target_repeat_elapsed = 0.0
	_target_repeat_ready = false
	set_process(false)


func toggle_target() -> void:
	if _target_visible:
		hide_target()
	else:
		show_target()


func is_target_visible() -> bool:
	return _target_visible


func target_position() -> Vector2:
	return Vector2.ZERO if _target == null else _target.logical_position


func target_step() -> int:
	return _target_step


## Starts a smooth one-step target move while keeping the Haxe step size.
## The direction may combine two tokens with "+" (for example "up+right").
func move_target(direction: String) -> bool:
	if not _target_visible or _target == null:
		return false
	var logical := Vector2(logical_size())
	var vector := _target_direction_vector(direction)
	if vector.is_zero_approx():
		return false
	var goal := _target_goal + vector * float(_target_step)
	goal = Vector2(
		clampf(goal.x, 0.0, logical.x),
		clampf(goal.y, 0.0, logical.y))
	if goal.is_equal_approx(_target_goal):
		return false
	_target_goal = goal
	return true


## Advances target motion and held-key repeat. Called from _process with the
## direction polled from keyboard/d-pad/analog; host tools may call it directly.
## Two directions joined with "+" (for example "up+right") move diagonally.
func update_target_repeat(direction: String, delta: float) -> void:
	if not _target_visible:
		_target_repeat_direction = ""
		_target_repeat_elapsed = 0.0
		_target_repeat_ready = false
		return
	if direction.is_empty():
		_target_repeat_direction = ""
		_target_repeat_elapsed = 0.0
		_target_repeat_ready = false
		_advance_target_glide(delta)
		return
	if direction != _target_repeat_direction:
		# The key/button event already started the one-step glide; keep the
		# current delay when a second direction is added or removed.
		_target_repeat_direction = direction
	var remaining := maxf(0.0, delta)
	if _target_repeat_ready:
		_target_goal = _target.logical_position
		if remaining > 0.0:
			_advance_target_hold(direction, remaining)
		return
	var delay_remaining := maxf(0.0, TARGET_REPEAT_DELAY - _target_repeat_elapsed)
	var used := minf(remaining, delay_remaining)
	_advance_target_glide(used)
	_target_repeat_elapsed += used
	remaining -= used
	if _target_repeat_elapsed < TARGET_REPEAT_DELAY - 0.00001:
		return
	_target_repeat_ready = true
	_target_repeat_elapsed = 0.0
	_target_goal = _target.logical_position
	if remaining > 0.0:
		_advance_target_hold(direction, remaining)


## Unit vector for a direction string ("up", "right", "up+right", ...).
## Diagonals are normalized so they keep the same speed as straight moves.
func _target_direction_vector(direction: String) -> Vector2:
	var result := Vector2.ZERO
	for part in direction.split("+", false):
		match part.strip_edges():
			"up":
				result.y -= 1.0
			"down":
				result.y += 1.0
			"left":
				result.x -= 1.0
			"right":
				result.x += 1.0
	if result.length_squared() > 1.0:
		result = result.normalized()
	return result


## Speed in logical pixels per second for both the one-step glide and the
## continuous movement while a direction is held.
func _target_move_speed() -> float:
	return float(_target_step) / TARGET_REPEAT_INTERVAL


func _advance_target_glide(delta: float) -> void:
	if delta <= 0.0 or _target == null:
		return
	var current := _target.logical_position
	var difference := _target_goal - current
	if difference.is_zero_approx():
		return
	var travel := _target_move_speed() * delta
	if difference.length() <= travel:
		_set_target_motion_position(_target_goal)
	else:
		_set_target_motion_position(current + difference.normalized() * travel)


func _advance_target_hold(direction: String, delta: float) -> void:
	if delta <= 0.0 or _target == null:
		return
	var vector := _target_direction_vector(direction)
	if vector.is_zero_approx():
		return
	var position := _target.logical_position
	position += vector * _target_move_speed() * delta
	_set_target_motion_position(position)
	_target_goal = _target.logical_position


func _set_target_motion_position(position: Vector2) -> void:
	var logical := Vector2(logical_size())
	_target.set_logical_position(Vector2(
		clampf(position.x, 0.0, logical.x),
		clampf(position.y, 0.0, logical.y)
	))
	_move_dragged_with_target()


func _process(delta: float) -> void:
	if not _target_visible:
		return
	var before := _target.logical_position if _target != null else Vector2.ZERO
	update_target_repeat(_held_target_direction(), delta)
	if _target != null and not _target.logical_position.is_equal_approx(before):
		_check_target_over()


## Currently held navigation direction ("" when none), combining opposite axes
## so up+right (or d-pad/analog equivalents) moves diagonally.
func _held_target_direction() -> String:
	var up := Input.is_key_pressed(KEY_UP)
	var down := Input.is_key_pressed(KEY_DOWN)
	var left := Input.is_key_pressed(KEY_LEFT)
	var right := Input.is_key_pressed(KEY_RIGHT)
	if accept_gamepad:
		var pads := Input.get_connected_joypads()
		if not pads.is_empty():
			var device: int = pads[0]
			up = up or Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_UP)
			down = down or Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_DOWN)
			left = left or Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_LEFT)
			right = right or Input.is_joy_button_pressed(device, JOY_BUTTON_DPAD_RIGHT)
			var axis_x := Input.get_joy_axis(device, JOY_AXIS_LEFT_X)
			var axis_y := Input.get_joy_axis(device, JOY_AXIS_LEFT_Y)
			if absf(axis_y) >= GAMEPAD_AXIS_THRESHOLD:
				if axis_y > 0.0:
					down = true
				else:
					up = true
			if absf(axis_x) >= GAMEPAD_AXIS_THRESHOLD:
				if axis_x > 0.0:
					right = true
				else:
					left = true
	var parts := PackedStringArray()
	if up != down:
		parts.append("up" if up else "down")
	if left != right:
		parts.append("left" if left else "right")
	return "+".join(parts)


## Positions the target in movie coordinates, showing it when needed.
func set_target_position(position: Vector2) -> void:
	if not _target_visible:
		show_target()
	if _target == null:
		return
	var logical := Vector2(logical_size())
	_target_goal = Vector2(
		clampf(position.x, 0.0, logical.x),
		clampf(position.y, 0.0, logical.y)
	)
	_target.set_logical_position(_target_goal)
	_move_dragged_with_target()


## Loads a custom target from contraptions.json (target.set).
func set_target_graphic(target_id: String) -> bool:
	_ensure_initialized()
	if movie == null or contraptions == null or not contraptions.has_target(target_id):
		TilBuciLog.warning("target", "Target not found", {"id": target_id})
		return false
	var definition := contraptions.target(target_id)
	if not _load_target_definition(definition):
		return false
	_target_definition = definition
	_target_graphic_id = target_id
	_apply_target_graphic(_target_over)
	return true


## Returns to the default crosshair (target.clear).
func clear_target_graphic() -> void:
	_target_definition = {}
	_target_graphic_id = ""
	if _target != null and is_instance_valid(_target):
		_target.set_custom_texture(null)


func has_target_graphic() -> bool:
	return _target != null and is_instance_valid(_target) and _target.has_custom_texture()


## Identifier of what the target is over (instance name, "_interface_", or "").
func target_over() -> String:
	return _target_over


## Runs the hover check immediately (the timer does it every 500 ms).
## With force=true the hover action runs again even for the same instance.
func refresh_target_over(force: bool = false) -> void:
	_check_target_over(force)


## Activates the instance under the target, if any (target trigger button).
func trigger_target() -> bool:
	if not _target_visible or _target == null:
		return false
	if _drag_node != null:
		stop_drag()
		_target.modulate.a = 1.0
		return true
	# Form controls (ok/cancel graphics and fields) and inline inputs sit right
	# below the target; triggering over them presses the button or gives the
	# field keyboard focus instead of activating the scene.
	if input_overlay != null and is_instance_valid(input_overlay) \
			and input_overlay.activate_input_at(_target.logical_position):
		return true
	# An open message is checked before the other panels and interfaces, like
	# MovieArea.triggerTarget.
	if message_open():
		var message_index := _message_overlay.option_at(_target.logical_position)
		if message_index >= 0:
			return _message_overlay.activate(message_index)
	# An open menu is checked before the interfaces and instances, like
	# MovieArea.triggerTarget.
	if menu_open():
		var menu_index := _menu_overlay.option_at(_target.logical_position)
		if menu_index >= 0:
			return _menu_overlay.activate(menu_index)
	# Interfaces are checked before instances, like MovieArea.triggerTarget.
	var interface_action := _interface_action_at(_target.logical_position)
	if not interface_action.is_empty():
		_on_interface_activated(interface_action)
		return true
	var node := _instance_under_target()
	if node == null:
		return true
	_target_click_offset = _stage_to_world(_target.logical_position) - node.position
	_target_click_pending = true
	_on_instance_activated(node.definition.name, _target_click_offset)
	_target_click_pending = false
	return true


## --- profile notices --------------------------------------------------------

## Adds a non-blocking notice. dedup_key avoids repeating the same message.
func notify(message: String, severity: String = "warning", dedup_key: String = "") -> bool:
	if not show_profile_notices:
		return false
	if not dedup_key.is_empty():
		if _notice_keys.has(dedup_key):
			return false
		_notice_keys[dedup_key] = true
	if notices == null:
		_build_nodes()
	notices.add_notice(message, severity)
	TilBuciLog.info("surface", "Notice shown", {"severity": severity, "message": message})
	return true


func notice_count() -> int:
	return 0 if notices == null else notices.notice_count()


func notice_texts() -> PackedStringArray:
	if notices == null:
		return PackedStringArray()
	return notices.notice_texts()


func has_notice_containing(fragment: String) -> bool:
	return notices != null and notices.has_notice_containing(fragment)


func clear_notices() -> void:
	_notice_keys.clear()
	if notices != null and is_instance_valid(notices):
		notices.clear()


## --- music and sound contraptions -------------------------------------------

func music_play(media_id: String) -> bool:
	if contraptions == null:
		return false
	var file := contraptions.music(media_id)
	if file.is_empty():
		TilBuciLog.warning("contraptions", "Music not found", {"id": media_id})
		return false
	# Only one music track plays at a time, like the Haxe player.
	for other_key in _music_players.keys():
		if String(other_key) == media_id:
			continue
		var other := _music_players[other_key] as AudioStreamPlayer
		if other != null and is_instance_valid(other) and other.playing:
			other.stream_paused = true
	var player := _music_player(media_id, file)
	if player == null:
		return false
	_resume_player(player)
	return true


func music_pause() -> void:
	for player in _music_players.values():
		var audio := player as AudioStreamPlayer
		if audio != null and is_instance_valid(audio) and audio.playing:
			audio.stream_paused = true


func music_stop() -> void:
	for player in _music_players.values():
		var audio := player as AudioStreamPlayer
		if audio != null and is_instance_valid(audio):
			audio.stream_paused = false
			audio.stop()


func music_volume(volume: float) -> void:
	_music_volume = clampf(volume / 100.0, 0.0, 1.0)
	for player in _music_players.values():
		var audio := player as AudioStreamPlayer
		if audio != null and is_instance_valid(audio):
			audio.volume_db = _volume_db(_music_volume)


func music_playing_id() -> String:
	for media_key in _music_players.keys():
		var audio := _music_players[media_key] as AudioStreamPlayer
		if audio != null and is_instance_valid(audio) and audio.playing and not audio.stream_paused:
			return String(media_key)
	return ""


func sound_play(media_id: String) -> bool:
	if contraptions == null:
		return false
	var file := contraptions.sound(media_id)
	if file.is_empty():
		TilBuciLog.warning("contraptions", "Sound effect not found", {"id": media_id})
		return false
	var player := _sound_player(media_id, file)
	if player == null:
		return false
	_resume_player(player)
	return true


func sound_pause(media_id: String = "") -> void:
	_sound_action(media_id, "pause")


func sound_stop(media_id: String = "") -> void:
	_sound_action(media_id, "stop")


func sound_volume(volume: float, media_id: String = "") -> void:
	var linear := clampf(volume / 100.0, 0.0, 1.0)
	if media_id.is_empty():
		_sound_volume = linear
	for media_key in _sound_players.keys():
		if not media_id.is_empty() and String(media_key) != media_id:
			continue
		var player = _sound_players[media_key]
		if player is AudioStreamPlayer and is_instance_valid(player):
			player.volume_db = _volume_db(linear)


func sound_playing(media_id: String) -> bool:
	var audio := _sound_players.get(media_id, null) as AudioStreamPlayer
	return audio != null and is_instance_valid(audio) and audio.playing and not audio.stream_paused


## Ids of the sound effects currently playing (excludes paused ones).
func sound_playing_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for media_key in _sound_players.keys():
		if sound_playing(String(media_key)):
			ids.append(String(media_key))
	return ids


func _sound_action(media_id: String, method: String) -> void:
	for media_key in _sound_players.keys():
		if not media_id.is_empty() and String(media_key) != media_id:
			continue
		var audio := _sound_players[media_key] as AudioStreamPlayer
		if audio == null or not is_instance_valid(audio):
			continue
		if method == "pause":
			if audio.playing:
				audio.stream_paused = true
		else:
			audio.stream_paused = false
			audio.stop()


func _on_interface_activated(action_name: String) -> void:
	if action_name.begins_with("@playback:"):
		var payload := action_name.substr(10)
		var separator := payload.rfind(":")
		if separator > 0:
			var node := interface_node(payload.substr(0, separator))
			var kind := payload.substr(separator + 1)
			if node != null and node.handle_playback_action(kind):
				interface_activated.emit("playback-" + kind)
				return
		return
	if engine == null:
		return
	engine.had_interaction = true
	var resolved: String = engine.resolve_string(action_name)
	interface_activated.emit(resolved)
	if not engine.run_named_action(resolved):
		TilBuciLog.warning("contraptions", "Interface action not found", {"action": resolved})


## --- internals --------------------------------------------------------------

func _ensure_world() -> void:
	if _world == null:
		_build_nodes()
	_layout_viewport()


func _kill_scene_tween() -> void:
	if _scene_tween != null and _scene_tween.is_valid():
		_scene_tween.kill()
	_scene_tween = null


func _scaled_scene_size() -> Vector2:
	var factor := 1.0 if _world == null else _world.scale.x
	return Vector2(logical_size()) * factor


func _scene_center_target() -> Vector2:
	var logical := Vector2(logical_size())
	var scaled := _scaled_scene_size()
	return Vector2((logical.x - scaled.x) * 0.5, (logical.y - scaled.y) * 0.5)


func _tween_scene_position(target: Vector2) -> bool:
	_ensure_world()
	_kill_scene_tween()
	_scene_tween = create_tween()
	_scene_tween.tween_property(_world, "position", target, 0.25)
	return true


func _set_scene_position(value: Vector2) -> void:
	if _world != null and is_instance_valid(_world):
		_world.position = value


## Converts a surface (Control) position into movie logical coordinates,
## undoing the letterbox scale and the scene pan/zoom.
func _world_pointer(surface_position: Vector2) -> Vector2:
	if _container == null or _world == null:
		return surface_position
	if is_zero_approx(_container.scale.x) or is_zero_approx(_world.scale.x):
		return surface_position
	var local := (surface_position - _container.position) / _container.scale.x
	return (local - _world.position) / _world.scale.x


func _move_dragged(surface_position: Vector2) -> void:
	if _drag_node == null:
		return
	# Haxe onDragMove uses area.setProperty(), i.e. ImageSet.setProp: the drag
	# position is a FIXED property. It therefore survives the periodic keyframe
	# reload instead of snapping back to the design position.
	var target := _world_pointer(surface_position) - _drag_offset
	_drag_node.set_prop("x", target.x)
	_drag_node.set_prop("y", target.y)


## Converts a stage point (movie viewport coordinates) into scene-world
## coordinates, undoing the scene pan/zoom.
func _stage_to_world(stage_point: Vector2) -> Vector2:
	if _world == null or is_zero_approx(_world.scale.x):
		return stage_point
	return (stage_point - _world.position) / _world.scale.x


## Moves the dragged instance with the target and hides the cursor, following
## MovieArea.moveTarget() in the Haxe player.
func _move_dragged_with_target() -> void:
	if _drag_node == null or _target == null:
		return
	var target := _stage_to_world(_target.logical_position) - _drag_offset
	_drag_node.set_prop("x", target.x)
	_drag_node.set_prop("y", target.y)
	_target.modulate.a = 0.0


## Action name of the topmost interface element under the target, or "".
func _interface_action_at(stage_point: Vector2) -> String:
	if _interface_layer == null or _target == null:
		return ""
	var size := _target.graphic_size()
	var target_rect := Rect2(stage_point - size * 0.5, size)
	var children := _interface_layer.get_children()
	for index in range(children.size() - 1, -1, -1):
		var entry = children[index]
		if not (entry is TilBuciInterfaceContraption):
			continue
		var node: TilBuciInterfaceContraption = entry
		if not node.visible:
			continue
		var action_name := node.action_in_rect(
			Rect2(target_rect.position - node.position, target_rect.size))
		if not action_name.is_empty():
			return action_name
	return ""


## Bounding box of the target graphic in world (stage) coordinates. The Haxe
## player uses hitTestObject (bounding boxes), so any overlap counts as "over";
## a single point misses targets drawn half-on a button edge.
func _target_world_bounds() -> Rect2:
	if _target == null:
		return Rect2()
	var factor := 1.0 if _world == null else maxf(0.0001, _world.scale.x)
	var world_size := _target.graphic_size() / factor
	var center := _stage_to_world(_target.logical_position)
	return Rect2(center - world_size * 0.5, world_size)


## Topmost visible instance containing a point in scene-world coordinates.
func _top_instance_at(world_point: Vector2) -> TilBuciInstanceNode:
	var found: TilBuciInstanceNode = null
	var found_order := -2147483648
	var found_index := -1
	for value in _instances.values():
		if not (value is TilBuciInstanceNode):
			continue
		var node: TilBuciInstanceNode = value
		if node.definition == null or not node.visible:
			continue
		if not Rect2(node.position, node.size).has_point(world_point):
			continue
		var order: int = node.z_index
		var index: int = node.get_index()
		if order > found_order or (order == found_order and index > found_index):
			found_order = order
			found_index = index
			found = node
	return found


## Topmost visible instance under the target, or null. Ties are broken by the
## visual z_index (instances use the layout order as z_index).
func _instance_under_target() -> TilBuciInstanceNode:
	if _target == null:
		return null
	var bounds := _target_world_bounds()
	var found: TilBuciInstanceNode = null
	var found_order := -2147483648
	var found_index := -1
	for value in _instances.values():
		if not (value is TilBuciInstanceNode):
			continue
		var node: TilBuciInstanceNode = value
		if node.definition == null or not node.visible:
			continue
		if not Rect2(node.position, node.size).intersects(bounds):
			continue
		var order: int = node.z_index
		var index: int = node.get_index()
		if order > found_order or (order == found_order and index > found_index):
			found_order = order
			found_index = index
			found = node
	return found


func _start_target_timer() -> void:
	_stop_target_timer()
	if not is_inside_tree():
		return
	_target_timer = Timer.new()
	_target_timer.name = "TilBuciTargetTimer"
	_target_timer.wait_time = 0.5
	_target_timer.one_shot = false
	_target_timer.timeout.connect(_on_target_timer)
	add_child(_target_timer)
	_target_timer.start()


func _on_target_timer() -> void:
	_check_target_over()


func _stop_target_timer() -> void:
	if _target_timer != null and is_instance_valid(_target_timer):
		_target_timer.stop()
		_target_timer.queue_free()
	_target_timer = null


func _check_target_over(force: bool = false) -> void:
	if not _target_visible or _target == null:
		return
	var interface_action := _interface_action_at(_target.logical_position)
	var over := ""
	if not interface_action.is_empty():
		over = "_interface_"
	elif (menu_open() and _menu_overlay.option_at(_target.logical_position) >= 0) \
			or (message_open()
				and _message_overlay.panel_rect().has_point(
					_target.logical_position)):
		# Haxe checkTargetOver maps menus/messages (and other contraption
		# panels) to the "_menu_" graphic; the interface still wins.
		over = "_menu_"
	else:
		var node := _instance_under_target()
		over = "" if node == null else node.definition.name
	if not _target_graphic_id.is_empty():
		_apply_target_graphic(over)
	if over == _target_over and not force:
		return
	var previous := _target_over
	_target_over = over
	if not previous.is_empty() and previous != over \
			and previous != "_interface_" and previous != "_menu_":
		_on_instance_hover(previous, false, "target")
	if not over.is_empty() and over != "_interface_" and over != "_menu_":
		_on_instance_hover(over, true, "target")


## Clears the instance currently under the target (hide, show reset, scene swap).
func _clear_target_hover() -> void:
	var previous := _target_over
	_target_over = ""
	if not previous.is_empty() and previous != "_interface_" and previous != "_menu_":
		_on_instance_hover(previous, false, "target")


func _load_target_definition(definition: Dictionary) -> bool:
	var file := TilBuciUtil.to_string_safe(definition.get("defaultp", ""), "")
	if file.is_empty():
		TilBuciLog.warning("target", "Target without a default image")
		return false
	var texture := _target_texture(file)
	if texture == null:
		return false
	_target.set_custom_texture(texture)
	return true


## Picks the custom graphic for what is under the target: the interface/menu
## variants or the instance prefix variants (inst1..inst3).
func _apply_target_graphic(over: String) -> void:
	if _target == null or _target_definition.is_empty():
		return
	var file := TilBuciUtil.to_string_safe(_target_definition.get("defaultp", ""), "")
	if over == "_interface_":
		var interf := TilBuciUtil.to_string_safe(_target_definition.get("interf", ""), "")
		if not interf.is_empty():
			file = interf
	elif over == "_menu_":
		var menus := TilBuciUtil.to_string_safe(_target_definition.get("menus", ""), "")
		if not menus.is_empty():
			file = menus
	else:
		for index in [1, 2, 3]:
			var prefix := TilBuciUtil.to_string_safe(
				_target_definition.get("inst%dname" % index, ""), "")
			if prefix.is_empty() or not over.begins_with(prefix):
				continue
			var variant := TilBuciUtil.to_string_safe(
				_target_definition.get("inst%d" % index, ""), "")
			if not variant.is_empty():
				file = variant
			break
	var texture := _target_texture(file)
	if texture != null:
		_target.set_custom_texture(texture)


func _target_texture(file: String) -> Texture2D:
	var resolved := TilBuciMediaLoader.resolve_picture_path(
		movie, file, _media_resolver())
	if resolved.is_empty():
		return null
	if not TilBuciMediaLoader.path_exists(resolved):
		TilBuciLog.warning("target", "Missing target image", {"path": resolved})
		return null
	return TilBuciMediaLoader.load_texture(resolved)


func _media_resolver() -> Callable:
	if engine == null:
		return Callable()
	return Callable(engine, "resolve_media_path")


func _refresh_background() -> bool:
	if _background == null or movie == null or _background_id.is_empty():
		return false
	return _background.show_for(_current_orientation(), movie.screen.big, movie.screen.small)


func _refresh_cover() -> bool:
	if _cover == null or movie == null or _cover_id.is_empty():
		return false
	return _cover.show_for(_current_orientation(), movie.screen.big, movie.screen.small)


func _music_player(media_id: String, file: String) -> AudioStreamPlayer:
	if _music_players.has(media_id):
		return _music_players[media_id]
	var player := _audio_player(media_id, file, "Music_")
	if player == null:
		return null
	player.volume_db = _volume_db(_music_volume)
	_music_players[media_id] = player
	return player


func _sound_player(media_id: String, file: String) -> AudioStreamPlayer:
	if _sound_players.has(media_id):
		return _sound_players[media_id]
	var player := _audio_player(media_id, file, "Sound_")
	if player == null:
		return null
	player.volume_db = _volume_db(_sound_volume)
	_sound_players[media_id] = player
	return player


func _audio_player(media_id: String, file: String, prefix: String) -> AudioStreamPlayer:
	if movie == null:
		return null
	if _viewport == null:
		_build_nodes()
	var path := movie.media_dir().path_join("audio").path_join(file)
	var resolver := _media_resolver()
	if resolver.is_valid():
		var resolved = resolver.call(path)
		if resolved is String and not String(resolved).is_empty():
			path = String(resolved)
	var stream := TilBuciMediaLoader.load_audio(path)
	if stream == null:
		TilBuciLog.error("contraptions", "Contraption audio unavailable", {"file": file})
		return null
	var player := AudioStreamPlayer.new()
	player.name = prefix + media_id
	player.stream = stream
	_viewport.add_child(player)
	return player


func _volume_db(linear: float) -> float:
	if linear <= 0.0:
		return -80.0
	return linear_to_db(clampf(linear, 0.0001, 1.0))


## AudioStreamPlayer has no pause(); stream_paused keeps the position.
## Haxe AudioImage.play() stops the running channel and starts from 0 unless
## it was paused (pause() stores the position), so a repeated soundplay()
## restarts the effect instead of being ignored.
func _resume_player(player: AudioStreamPlayer) -> void:
	if player.stream_paused:
		player.stream_paused = false
	else:
		player.stop()
		player.play()


func _reset_dialogue() -> void:
	_stop_dialogue_speech()
	_dialogue = {}
	_dialogue_folder = ""
	_diag_last_col = ""
	_diag_last_asset = ""
	_diag_scene = ""
	_diag_keyframe = -1


func _reset_contraptions() -> void:
	if _inventory_overlay != null:
		_inventory_overlay.reset()
	if _battle_overlay != null:
		_battle_overlay.reset()
	_hide_dflow()
	hide_message()
	_background_id = ""
	if _background != null and is_instance_valid(_background):
		_background.clear()
	_cover_id = ""
	if _cover != null and is_instance_valid(_cover):
		_cover.clear()
	hide_all_interfaces()
	_free_audio_players(_music_players)
	_free_audio_players(_sound_players)
	_music_volume = 1.0
	_sound_volume = 1.0


func _free_audio_players(players: Dictionary) -> void:
	for player in players.values():
		var audio := player as AudioStreamPlayer
		if audio != null and is_instance_valid(audio):
			audio.stop()
			audio.queue_free()
	players.clear()


## Paints (or hides) the movie screen color behind the movie viewport.
func _refresh_movie_background() -> void:
	if _backdrop == null or not is_instance_valid(_backdrop):
		return
	_backdrop.visible = draw_movie_background
	_backdrop.color = movie.screen.bgcolor if movie != null else Color.BLACK


func _build_nodes() -> void:
	clip_contents = true
	_backdrop = ColorRect.new()
	_backdrop.name = "Backdrop"
	_backdrop.color = Color.BLACK
	_backdrop.visible = draw_movie_background
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_container = SubViewportContainer.new()
	_container.name = "MovieViewportContainer"
	# Stretch is disabled on purpose: the viewport must keep the movie logical
	# resolution (1:1 with the movie data) and the container is scaled instead.
	_container.stretch = false
	_container.mouse_filter = Control.MOUSE_FILTER_STOP
	_container.gui_input.connect(_on_container_input)
	add_child(_container)
	_apply_click_through()

	_viewport = SubViewport.new()
	_viewport.name = "MovieViewport"
	# Transparent so the surface background comes from the movie color (or the
	# host content when draw_movie_background is false) instead of Godot's
	# default clear color, which used to cover the backdrop with grey.
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.handle_input_locally = true
	_container.add_child(_viewport)

	# Viewport layer order: background, scene instances, interfaces, a11y.
	_background = TilBuciBackgroundContraption.new()
	_background.name = "BackgroundLayer"
	_background.z_index = LAYER_BACKGROUND
	_viewport.add_child(_background)

	_stage = Control.new()
	_stage.name = "Stage"
	_stage.z_index = LAYER_CONTENT
	_stage.clip_contents = true
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport.add_child(_stage)
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_world = Control.new()
	_world.name = "SceneWorld"
	_world.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world.clip_contents = false
	_stage.add_child(_world)

	_cover = TilBuciCoverContraption.new()
	_cover.name = "CoverLayer"
	_cover.z_index = LAYER_COVER
	_viewport.add_child(_cover)

	# Message contraption (Haxe "contraptions-messages" overlay): above the
	# cover and below the menu/interfaces.
	_message_overlay = TilBuciMessageOverlay.new()
	_message_overlay.name = "MessageLayer"
	_message_overlay.z_index = LAYER_MESSAGES
	_viewport.add_child(_message_overlay)
	_message_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_message_overlay.visible = false
	_message_overlay.option_selected.connect(_on_message_selected)

	# Menu contraption (Haxe "contraptions-menu" overlay): above the cover and
	# below the interfaces.
	_menu_overlay = TilBuciMenuOverlay.new()
	_menu_overlay.name = "MenuLayer"
	_menu_overlay.z_index = LAYER_MENU
	_viewport.add_child(_menu_overlay)
	_menu_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu_overlay.visible = false
	_menu_overlay.option_selected.connect(_on_menu_selected)

	_interface_layer = Control.new()
	_interface_layer.name = "InterfaceLayer"
	_interface_layer.z_index = LAYER_INTERFACE
	_interface_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport.add_child(_interface_layer)
	_interface_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Decision flow buttons mirror the Haxe "contraptions-dflow" overlay: they
	# sit above the interfaces but below the narrative panels and do not follow
	# the scene pan/zoom.
	_dflow_overlay = TilBuciDflowOverlay.new()
	_dflow_overlay.name = "DflowLayer"
	_dflow_overlay.z_index = LAYER_DFLOW
	_viewport.add_child(_dflow_overlay)
	_dflow_overlay.visible = false
	_dflow_overlay.option_activated.connect(_on_dflow_option)

	# Narrative panels are created here (before any movie is loaded) and receive
	# the movie/narrative references later through setup().
	_inventory_overlay = TilBuciInventoryOverlay.new()
	_inventory_overlay.name = "InventoryLayer"
	_inventory_overlay.z_index = LAYER_INVENTORY
	_viewport.add_child(_inventory_overlay)
	_inventory_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_inventory_overlay.setup(self, movie, narrative)
	_inventory_overlay.close_requested.connect(hide_inventory)

	_battle_overlay = TilBuciBattleOverlay.new()
	_battle_overlay.name = "BattleLayer"
	_battle_overlay.z_index = LAYER_BATTLE
	_viewport.add_child(_battle_overlay)
	_battle_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_battle_overlay.setup(self, movie, narrative)
	_battle_overlay.close_requested.connect(hide_battle)

	# instance.zoom curtain (Haxe "contraptions-zoom" overlay): a click on the
	# media closes it, the curtain itself only swallows the click.
	_zoom_overlay = TilBuciZoomOverlay.new()
	_zoom_overlay.name = "ZoomLayer"
	_zoom_overlay.z_index = LAYER_ZOOM
	_viewport.add_child(_zoom_overlay)
	_zoom_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_zoom_overlay.visible = false
	_zoom_overlay.close_requested.connect(close_zoom)

	_target = TilBuciTarget.new()
	_target.name = "TargetLayer"
	# Layer bands keep the target above the interface and every instance
	# (instances add their layout order to LAYER_CONTENT).
	_target.z_index = LAYER_TARGET
	_viewport.add_child(_target)
	_target.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	alt_text_overlay = AltTextOverlay.new()
	alt_text_overlay.name = "AltTextLayer"
	alt_text_overlay.z_index = LAYER_ALTTEXT
	_viewport.add_child(alt_text_overlay)
	alt_text_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	input_overlay = TilBuciInputOverlay.new()
	input_overlay.name = "InputOverlay"
	input_overlay.z_index = LAYER_INPUT
	_viewport.add_child(input_overlay)
	input_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	input_overlay.overlay_changed.connect(_apply_click_through)

	notices = TilBuciNoticeOverlay.new()
	notices.name = "NoticeOverlay"
	notices.z_index = LAYER_NOTICES
	_viewport.add_child(notices)
	notices.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	accessibility_display = TilBuciAccessibilityDisplay.new()
	accessibility_display.name = "AccessibilityOverlay"
	accessibility_display.z_index = LAYER_ACCESSIBILITY
	accessibility_display.visible = false
	_viewport.add_child(accessibility_display)
	accessibility_display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _layout_viewport() -> void:
	if _viewport == null or _container == null:
		return
	var orientation := _current_orientation()
	var logical := Vector2(logical_size())
	_viewport.size = Vector2i(maxi(1, int(logical.x)), maxi(1, int(logical.y)))
	_container.size = logical
	if _world != null:
		_world.size = logical
	if _zoom_overlay != null:
		_zoom_overlay.set_stage_size(logical)
	if _menu_overlay != null:
		_menu_overlay.relayout(logical)
	if _message_overlay != null:
		_message_overlay.relayout(logical)
	var orientation_changed := orientation != _applied_orientation
	_applied_orientation = orientation
	if orientation_changed:
		_apply_instance_orientation(orientation)
	if size.x < 1.0 or size.y < 1.0:
		_container.scale = Vector2.ONE
		_container.position = Vector2.ZERO
		return
	var factor := minf(size.x / logical.x, size.y / logical.y)
	_container.scale = Vector2(factor, factor)
	_container.position = ((size - logical * factor) * 0.5).floor()
	if _background != null and _background.visible:
		_refresh_background()
	if _cover != null and _cover.visible:
		_refresh_cover()


## Re-applies the layout of the instances already on screen when the logical
## orientation flips (surface resized in "auto" mode or orientation_mode set by
## the host). Payloads and playback state are preserved: only the layout data
## (position/size/order/alpha) changes, exactly like the editor's per-orientation
## definition. Runtime instance.* changes are lost on the flip, as in the Haxe
## player, which rebuilds the layout on orientation changes.
func _apply_instance_orientation(orientation: String) -> void:
	if scene == null:
		return
	var changed := false
	for instance_name in _instances.keys():
		var node: TilBuciInstanceNode = _instances[instance_name]
		if node == null:
			continue
		var definition := scene.instance_definition(String(instance_name), current_keyframe)
		if definition == null:
			continue
		node.orientation = orientation
		node.apply_layout(definition.layout(orientation), 0.0)
		changed = true
	if changed:
		_queue_instance_sort()


func _current_orientation() -> String:
	if orientation_mode == ORIENTATION_VERTICAL:
		return ORIENTATION_VERTICAL
	if orientation_mode == ORIENTATION_HORIZONTAL:
		return ORIENTATION_HORIZONTAL
	if movie == null:
		return ORIENTATION_HORIZONTAL
	if movie.screen.is_landscape_only():
		return ORIENTATION_HORIZONTAL
	if movie.screen.is_portrait_only():
		return ORIENTATION_VERTICAL
	return ORIENTATION_VERTICAL if size.y > size.x else ORIENTATION_HORIZONTAL


func _build_keyframe(index: int, animate: bool) -> void:
	if scene == null:
		return
	current_keyframe = index
	var frame := scene.keyframe(index)
	var kept: Dictionary = {}
	for instance_name in frame.keys():
		var key := String(instance_name)
		kept[key] = true
		var definition := scene.instance_definition(key, index)
		if definition == null:
			continue
		var asset := _resolve_asset(definition)
		_report_media_issue(definition, asset)
		var node := _instance_node(key)
		var layout_time := _layout_duration(movie.time)
		if node == null:
			node = TilBuciInstanceNode.new()
			node.activated.connect(_on_instance_activated)
			node.hover_changed.connect(_on_instance_hover)
			node.alt_text_popup_changed.connect(_on_instance_alt_text_popup)
			node.order_changed.connect(_queue_instance_sort)
			node.asset_action_requested.connect(_on_instance_asset_action)
			node.collection = _resolve_collection(definition)
			node.movie = movie
			node.media_resolver = Callable(engine, "resolve_media_path")
			node.text_parser = Callable(engine, "parse_text")
			_world.add_child(node)
			_instances[key] = node
			node.setup(definition, asset, movie, _current_orientation(), animate, layout_time)
			node.easing_name = animation_mode
			node.set_unfocused(focus_mode_enabled and not _def_focus(definition))
			if not definition.play:
				node.pause_media()
		else:
			node.definition = definition
			node.collection = _resolve_collection(definition)
			node.movie = movie
			node.media_resolver = Callable(engine, "resolve_media_path")
			node.text_parser = Callable(engine, "parse_text")
			node.easing_name = animation_mode
			node.apply_layout(definition.layout(_current_orientation()), layout_time if animate else 0.0)
			node.set_asset(asset)
			node.set_unfocused(focus_mode_enabled and not _def_focus(definition))
			node.set_alt_text(definition.alt_text)
			node.refresh_highlight()
	for existing in _instances.keys():
		if not kept.has(String(existing)):
			var stale: TilBuciInstanceNode = _instances[existing]
			if stale != null and is_instance_valid(stale):
				stale.animate_exit(movie, Vector2(logical_size()), movie.time)
				if _zoomed_node == stale:
					_zoomed_node = null
					_hide_zoom_overlay()
			_instances.erase(existing)
	_queue_instance_sort()
	# A periodic keyframe reload rebuilds the assets; keep the dialogue text,
	# navigation and character expression applied (without restarting speech).
	# Only for the scene/keyframe where the dialogue is active: another scene
	# can reuse the same instance names and must show its own design content.
	if not _dialogue.is_empty() and scene.id == _diag_scene \
			and index == _diag_keyframe:
		_show_dialogue(false)
	_refresh_dflow()


## Haxe MovieArea.loadKeyframe shows the decision flow only at the last
## keyframe and only when another flow is not already on screen.
func _refresh_dflow() -> void:
	if _dflow_overlay == null or scene == null or contraptions == null or movie == null:
		return
	if current_keyframe != scene.keyframe_count() - 1:
		return
	if _dflow_overlay.is_open():
		return
	if not scene.has_dflow():
		return
	if _dflow_overlay.movie != movie or _dflow_overlay.config.is_empty():
		var parser := Callable(engine, "parse_text") if engine != null else Callable()
		_dflow_overlay.setup(movie, contraptions.dflow("dflow"), _media_resolver(), parser)
	if not _dflow_overlay.show_options(scene.dflow, Vector2(logical_size())):
		TilBuciLog.warning("contraptions", "Dflow could not be displayed", {"scene": scene.id})
		return
	_apply_click_through()


func _hide_dflow() -> void:
	if _dflow_overlay != null and is_instance_valid(_dflow_overlay):
		_dflow_overlay.hide_options()
	_apply_click_through()


## A decision-flow click loads the chosen scene and hides the flow (the Haxe
## DflowContraption.onClick runs scene.load and then remove()).
func _on_dflow_option(index: int) -> void:
	if scene == null or index < 0 or index >= scene.dflow.size():
		return
	var option = scene.dflow[index]
	if not (option is Array) or option.size() < 2:
		return
	var target := String(option[1])
	_hide_dflow()
	if target.is_empty() or engine == null:
		return
	engine.run({"ac": "scene.load", "param": [target]}, true)


## Godot picks the mouse target by tree order, not by z_index, while the Haxe
## player dispatches to the visually topmost instance. Instances reused across
## scenes keep their old tree index, so a full-screen instance created later
## (Cave "cave wall") would swallow clicks meant for "right cave". Mirror the
## layout order in the tree, batching the reorder to the end of the frame.
func _queue_instance_sort() -> void:
	if _sort_pending or _world == null:
		return
	_sort_pending = true
	call_deferred("_sort_instance_nodes")


func _sort_instance_nodes() -> void:
	_sort_pending = false
	if _world == null:
		return
	var entries: Array = []
	var index := 0
	for child in _world.get_children():
		if child is TilBuciInstanceNode:
			entries.append({"node": child, "index": index})
		index += 1
	entries.sort_custom(func(a, b) -> bool:
		var za: int = (a["node"] as TilBuciInstanceNode).z_index
		var zb: int = (b["node"] as TilBuciInstanceNode).z_index
		if za == zb:
			return int(a["index"]) < int(b["index"])
		return za < zb
	)
	var target_index := 0
	for entry in entries:
		var node: TilBuciInstanceNode = entry["node"]
		if node.get_index() != target_index:
			_world.move_child(node, target_index)
		target_index += 1


func _resolve_collection(definition: TilBuciInstanceDef) -> TilBuciCollection:
	if movie == null:
		return null
	return movie.collection(definition.collection)


func _resolve_asset(definition: TilBuciInstanceDef) -> TilBuciAsset:
	var collection := _resolve_collection(definition)
	if collection == null:
		return null
	return collection.asset(definition.asset)


## Reports (once) why an instance cannot render its media in the Godot profile.
func _report_media_issue(definition: TilBuciInstanceDef, asset: TilBuciAsset) -> void:
	var reason := _media_issue(definition, asset)
	if reason.is_empty():
		return
	notify(reason, "error", "media:" + reason)


func _media_issue(definition: TilBuciInstanceDef, asset: TilBuciAsset) -> String:
	if asset == null:
		return "Missing asset in instance '%s'" % definition.name
	var media_type := asset.type
	if media_type in ["text", "paragraph", "shape"]:
		return ""
	if media_type == "html":
		# HTML is embedded-only content and is intentionally ignored, so it is
		# not reported as a media error.
		return ""
	if media_type not in ["picture", "spritemap", "video", "audio"]:
		return "Unknown asset type in instance '%s': %s" % [definition.name, media_type]
	var relative := asset.media_path(TilBuciInstanceFactory.ASSET_VARIANT)
	if relative.is_empty():
		return "Media without a file in instance '%s'" % definition.name
	var path := TilBuciInstanceFactory.media_path(movie, asset,
			TilBuciInstanceFactory.ASSET_VARIANT, _media_resolver())
	if not TilBuciMediaLoader.path_exists(path):
		return "Missing media: %s" % relative
	# The extension alone is not trusted: some movies ship Ogg Theora under a
	# ".mp4" name, and a sibling ".ogv" companion is accepted as a fallback
	# (see TilBuciMediaLoader).
	if media_type == "video":
		var resolved := TilBuciMediaLoader.resolve_video_path(path)
		if not TilBuciMediaLoader.is_supported_video(resolved):
			return "Video '%s' not supported; use Ogg Theora" % relative
	return ""


func _instance_node(instance_name: String) -> TilBuciInstanceNode:
	if _instances.has(instance_name):
		return _instances[instance_name]
	return null


func _on_instance_activated(instance_name: String, _local_position: Vector2) -> void:
	instance_activated.emit(instance_name)
	var node := _instance_node(instance_name)
	if node == null or engine == null or node.definition == null:
		return
	if not TilBuciActionList.is_empty(node.definition.action):
		engine.run(node.definition.action, true)


func _on_instance_hover(instance_name: String, hovered: bool,
		source: String = "mouse") -> void:
	var node := _instance_node(instance_name)
	# Mouse and target hover are tracked separately so the highlight and the
	# alt text popup stay on while either source is over the instance.
	if node != null:
		if source == "target":
			node.set_target_hovered(hovered)
		else:
			node.set_mouse_hovered(hovered)
	hover_changed.emit(instance_name, hovered)
	if node == null or engine == null or node.definition == null or not hovered:
		return
	if not TilBuciActionList.is_empty(node.definition.action_over):
		engine.run(node.definition.action_over, true)


func _on_instance_alt_text_popup(instance_name: String, visible: bool) -> void:
	if alt_text_overlay == null:
		return
	var node := _instance_node(instance_name)
	if visible and node != null and node.is_alt_text_hovered():
		if not _alt_text_active.has(node):
			_alt_text_active.append(node)
	else:
		if node != null:
			_alt_text_active.erase(node)
	_prune_alt_text_active()
	if _alt_text_active.is_empty():
		alt_text_overlay.hide_popup()
		return
	alt_text_overlay.show_for(_alt_text_choice())


func _prune_alt_text_active() -> void:
	for index in range(_alt_text_active.size() - 1, -1, -1):
		var candidate = _alt_text_active[index]
		if not is_instance_valid(candidate) \
				or not candidate.is_alt_text_hovered():
			_alt_text_active.remove_at(index)


## Target hover wins over mouse hover when both point to different instances.
func _alt_text_choice() -> TilBuciInstanceNode:
	for index in range(_alt_text_active.size() - 1, -1, -1):
		var candidate: TilBuciInstanceNode = _alt_text_active[index]
		if candidate.is_target_hovered():
			return candidate
	return _alt_text_active.back() as TilBuciInstanceNode


func _hide_alt_text_popup() -> void:
	_alt_text_active.clear()
	if alt_text_overlay != null:
		alt_text_overlay.hide_popup()


## A collection asset whose end action is a script (anything other than
## next/previous/stop/loop) runs it, like TilBuciImage.endAction().
func _on_instance_asset_action(action_text: String) -> void:
	if engine == null or action_text.is_empty():
		return
	engine.run(action_text, true)


func _on_action_failed(action_name: String, reason: String) -> void:
	TilBuciLog.warning("surface", "Action not executed", {"ac": action_name, "reason": reason})
	notify("Unsupported action: %s" % action_name, "warning", "action:" + action_name)
	action_failed.emit(action_name, reason)


func _on_external_call(callback_name: String, args: Array) -> void:
	external_called.emit(callback_name, args)


## --- accessibility ----------------------------------------------------------

## Enables focus mode: keyboard navigation over the instances plus the visual
## unfocus effect from accessibility.focuson/focusoff/focusswitch.
func set_focus_enabled(enabled: bool) -> void:
	focus_mode_enabled = enabled
	var first_focusable: TilBuciInstanceNode = null
	for node in _instances.values():
		if not (node is TilBuciInstanceNode):
			continue
		node.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
		var focused: bool = _def_focus(node.definition)
		node.set_unfocused(enabled and not focused)
		if enabled and focused and first_focusable == null and node.visible:
			first_focusable = node
	if enabled and first_focusable != null:
		first_focusable.grab_focus()
	TilBuciLog.info("accessibility", "Focus mode changed", {"enabled": enabled})


func _def_focus(definition: TilBuciInstanceDef) -> bool:
	return definition != null and definition.focus


## Haxe focus mode stretches every instance/keyframe transition to 3 seconds
## (MovieArea.loadKeyframe uses Actuate.tween(this, 3, ...) and place() too).
func _layout_duration(base: float) -> float:
	return 3.0 if focus_mode_enabled else base


## --- input (movie.json inputs map) ------------------------------------------

## Runs the named action mapped to a TilBuci input event ("keyright", ...).
func dispatch_input_event(event_name: String) -> bool:
	if movie == null or engine == null or event_name.is_empty():
		return false
	engine.had_interaction = true
	# Target navigation captures the arrows/d-pad and the trigger button, like
	# ScriptParser.checkKeyboard/checkJoystick in the Haxe player.
	if _target_visible:
		match event_name:
			"keyup":
				move_target("up")
				return true
			"keydown":
				move_target("down")
				return true
			"keyleft":
				move_target("left")
				return true
			"keyright":
				move_target("right")
				return true
			"keyspace":
				trigger_target()
				return true
	var action_name := movie.input_action(event_name)
	if action_name.is_empty():
		return false
	# ScriptParser.runInput: some values are not movie actions but built-in
	# commands (scene.navigate, keyframe jumps and target.toggle).
	match action_name:
		"nothing":
			return false
		"up", "down", "left", "right", "nin", "nout":
			return engine.run({"ac": "scene.navigate", "param": [action_name]}, true)
		"nextkf":
			return next_keyframe()
		"prevkf":
			return previous_keyframe()
		"lastkf":
			if scene == null:
				return false
			return load_keyframe(scene.keyframe_count() - 1)
		"firstkf":
			if scene == null:
				return false
			return load_keyframe(0)
		"target":
			toggle_target()
			return true
	return engine.run_named_action(action_name)


## Handles keyboard/gamepad at the _input stage when input_capture_mode gives
## the surface priority. Returns true when the event belongs to the surface
## (blocked or marked so _unhandled_input does not process it twice).
func _handle_priority_keyboard_gamepad(event: InputEvent) -> bool:
	if input_capture_mode == INPUT_CAPTURE_NORMAL or not _input_focused:
		return false
	if not (event is InputEventKey or event is InputEventJoypadButton
			or event is InputEventJoypadMotion):
		return false
	if event.has_meta("tilbuci_priority_input"):
		return true
	event.set_meta("tilbuci_priority_input", true)
	var block := input_capture_mode == INPUT_CAPTURE_BLOCK
	if event is InputEventKey:
		var key := event as InputEventKey
		if _input_overlay_uses_keyboard():
			# Dialogs and inline/form fields live inside the movie viewport:
			# forward the key so normal handling still works when the main
			# event is blocked below.
			if block and _viewport != null:
				_viewport.push_input(key, true)
		else:
			_handle_key(key, false)
	elif event is InputEventJoypadButton and accept_gamepad:
		_handle_joypad_button(event as InputEventJoypadButton, false)
	elif event is InputEventJoypadMotion and accept_gamepad:
		_handle_joypad_motion(event as InputEventJoypadMotion, false)
	if block:
		get_viewport().set_input_as_handled()
	return true


func _input_overlay_uses_keyboard() -> bool:
	if input_overlay == null:
		return false
	return input_overlay.dialog_visible() or input_overlay.has_inline_inputs() \
			or input_overlay.has_form()


func _unhandled_input(event: InputEvent) -> void:
	if event.has_meta("tilbuci_priority_input"):
		return
	if event is InputEventKey:
		_handle_key(event as InputEventKey)
	elif accept_gamepad and event is InputEventJoypadButton:
		_handle_joypad_button(event as InputEventJoypadButton)
	elif accept_gamepad and event is InputEventJoypadMotion:
		_handle_joypad_motion(event as InputEventJoypadMotion)


## TilBuci has no native joypad input names, so buttons map to the keyboard
## names the movie must declare in movie.json.inputs. Mirrors Joystick.hx:
## BUTTON_0..3 -> '0'..'3' -> keyspace/keyenter/keypup/keypdown, with the
## d-pad/analog sticks reusing keyup/keydown/keyleft/keyright.
static func gamepad_button_name(button_index: int) -> String:
	match button_index:
		JOY_BUTTON_DPAD_UP:
			return "keyup"
		JOY_BUTTON_DPAD_DOWN:
			return "keydown"
		JOY_BUTTON_DPAD_LEFT:
			return "keyleft"
		JOY_BUTTON_DPAD_RIGHT:
			return "keyright"
		JOY_BUTTON_A:
			return "keyspace"
		JOY_BUTTON_B:
			return "keyenter"
		JOY_BUTTON_X:
			return "keypup"
		JOY_BUTTON_Y:
			return "keypdown"
	return ""


## Dispatches the movie input mapped to a joypad button. Hosts may call this
## directly to remap a controller without touching the movie data.
func dispatch_gamepad_button(button_index: int) -> bool:
	var event_name := gamepad_button_name(button_index)
	if event_name.is_empty():
		return false
	return dispatch_input_event(event_name)


## Turns an analog axis into a directional input, firing only when the
## direction changes (avoids repeating the action every frame).
func dispatch_gamepad_motion(axis: int, value: float) -> bool:
	var direction := 0
	if value >= GAMEPAD_AXIS_THRESHOLD:
		direction = 1
	elif value <= -GAMEPAD_AXIS_THRESHOLD:
		direction = -1
	var previous := int(_joy_axis_state.get(axis, 0))
	if direction == previous:
		return false
	_joy_axis_state[axis] = direction
	if direction == 0:
		return false
	var event_name := ""
	match axis:
		JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_X:
			event_name = "keyright" if direction > 0 else "keyleft"
		JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_Y:
			event_name = "keydown" if direction > 0 else "keyup"
		_:
			return false
	return dispatch_input_event(event_name)


func _handle_joypad_button(event: InputEventJoypadButton,
		consume: bool = true) -> bool:
	if input_overlay != null and input_overlay.dialog_visible():
		if event.pressed:
			if event.button_index == JOY_BUTTON_A:
				input_overlay.confirm_dialog()
			elif event.button_index == JOY_BUTTON_B:
				input_overlay.cancel_dialog()
		if consume:
			get_viewport().set_input_as_handled()
		return true
	if not event.pressed:
		return false
	if dispatch_gamepad_button(event.button_index):
		if consume:
			get_viewport().set_input_as_handled()
		return true
	return false


func _handle_joypad_motion(event: InputEventJoypadMotion,
		consume: bool = true) -> bool:
	if input_overlay != null and input_overlay.dialog_visible():
		return false
	if dispatch_gamepad_motion(event.axis, event.axis_value):
		if consume:
			get_viewport().set_input_as_handled()
		return true
	return false


## Tracks the instance drag until the pointer button is released.
func _input(event: InputEvent) -> void:
	if _handle_priority_keyboard_gamepad(event):
		return
	if input_overlay != null and input_overlay.dialog_visible():
		return
	# click_through routes the pointer manually: when it reaches interactive
	# movie content the event is consumed; otherwise it is left alone so the
	# GUI delivers it to the controls behind the surface.
	if click_through and not _click_through_modal():
		if _click_through_pointer(event):
			return
	if _drag_node == null:
		return
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_move_dragged(_event_local_position(event))
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index == MOUSE_BUTTON_LEFT and not button.pressed:
			stop_drag()
	# InputEventScreenDrag/ScreenTouch are ignored on purpose (see the container
	# handler): touch belongs to the host application.


func _event_local_position(event: InputEventMouse) -> Vector2:
	return get_global_transform().affine_inverse() * event.position


func _pointer_stage(local_point: Vector2) -> Vector2:
	if _container == null or is_zero_approx(_container.scale.x):
		return local_point
	return (local_point - _container.position) / _container.scale.x


## Pointer routing for click_through. Returns true when the event was consumed
## by the movie; false lets it reach the controls behind the surface.
func _click_through_pointer(event: InputEvent) -> bool:
	if not (event is InputEventMouse):
		return false
	var local := _event_local_position(event as InputEventMouse)
	if event is InputEventMouseMotion:
		if _drag_node != null:
			_move_dragged(local)
			get_viewport().set_input_as_handled()
			return true
		var inside := display_rect().has_point(local)
		if inside:
			_update_click_through_hover(local)
		else:
			_clear_click_through_hover()
		if inside and _stage_hits_movie(_pointer_stage(local)):
			get_viewport().set_input_as_handled()
			return true
		return false
	if not (event is InputEventMouseButton):
		return false
	var button := event as InputEventMouseButton
	var stage_point := _pointer_stage(local)
	if button.button_index != MOUSE_BUTTON_LEFT:
		var inside := display_rect().has_point(local)
		if inside and _stage_hits_movie(stage_point):
			get_viewport().set_input_as_handled()
			return true
		return false
	if button.pressed:
		if _clickthrough_press:
			return true
		if not display_rect().has_point(local):
			return false
		if not _stage_hits_movie(stage_point):
			return false
		_clickthrough_press = true
		_drag_start = stage_point
		_dragging = true
		get_viewport().set_input_as_handled()
		_activate_click_through(stage_point)
		return true
	if not _clickthrough_press:
		return false
	_clickthrough_press = false
	if _dragging:
		_dragging = false
		_commit_swipe(stage_point)
	if _drag_node != null:
		stop_drag()
	get_viewport().set_input_as_handled()
	return true


## Runs the click on the topmost interactive element at a stage point. Modal
## panels are excluded (they use the regular container routing).
func _activate_click_through(stage_point: Vector2) -> void:
	if is_target_visible():
		return
	if _zoomed_node != null:
		close_zoom()
		return
	var interface_action := _click_through_interface_action(stage_point)
	if not interface_action.is_empty():
		_on_interface_activated(interface_action)
		return
	var world_point := _stage_to_world(stage_point)
	var node := _top_instance_at(world_point)
	if node == null or node.definition == null:
		return
	if TilBuciActionList.is_empty(node.definition.action):
		return
	_on_instance_activated(node.definition.name, world_point - node.position)


func _click_through_interface_action(stage_point: Vector2) -> String:
	if _interface_layer == null:
		return ""
	var children := _interface_layer.get_children()
	for index in range(children.size() - 1, -1, -1):
		var entry = children[index]
		if not (entry is TilBuciInterfaceContraption):
			continue
		var interface := entry as TilBuciInterfaceContraption
		if not interface.visible:
			continue
		var action_name := interface.action_at(stage_point - interface.position)
		if not action_name.is_empty():
			return action_name
	return ""


func _update_click_through_hover(local_point: Vector2) -> void:
	var node := _top_instance_at(_stage_to_world(_pointer_stage(local_point)))
	if node == _clickthrough_hover:
		return
	_clear_click_through_hover()
	_clickthrough_hover = node
	if node != null and node.definition != null:
		_on_instance_hover(node.definition.name, true)


func _clear_click_through_hover() -> void:
	if _clickthrough_hover != null and is_instance_valid(_clickthrough_hover) \
			and _clickthrough_hover.definition != null:
		_on_instance_hover(_clickthrough_hover.definition.name, false)
	_clickthrough_hover = null


func _handle_key(event: InputEventKey, consume: bool = true) -> bool:
	if event.has_meta("tilbuci_input_dialog"):
		return false
	if input_overlay != null and input_overlay.dialog_visible():
		if input_overlay.handle_key_event(event):
			event.set_meta("tilbuci_input_dialog", true)
			if consume:
				get_viewport().set_input_as_handled()
			return true
		return false
	if not event.pressed or event.echo:
		return false
	var event_name := key_event_name(event)
	if event_name.is_empty():
		return false
	if dispatch_input_event(event_name):
		if consume:
			get_viewport().set_input_as_handled()
		return true
	return false


## Maps a key to the TilBuci input name used in movie.json.
static func key_event_name(event: InputEventKey) -> String:
	match event.keycode:
		KEY_UP:
			return "keyup"
		KEY_DOWN:
			return "keydown"
		KEY_LEFT:
			return "keyleft"
		KEY_RIGHT:
			return "keyright"
		KEY_ENTER, KEY_KP_ENTER:
			return "keyenter"
		KEY_ESCAPE:
			return "keyesc"
		KEY_SPACE:
			return "keyspace"
		KEY_PAGEUP:
			return "keypup"
		KEY_PAGEDOWN:
			return "keypdown"
		KEY_HOME:
			return "keyhome"
		KEY_END:
			return "keyend"
		KEY_TAB:
			return "keytab"
		KEY_BACKSPACE:
			return "keyback"
	if event.keycode >= KEY_A and event.keycode <= KEY_Z:
		return "key" + char(event.keycode).to_lower()
	if event.keycode >= KEY_0 and event.keycode <= KEY_9:
		return "key" + char(event.keycode)
	return ""


func _on_container_input(event: InputEvent) -> void:
	if input_overlay != null and input_overlay.dialog_visible():
		return
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.button_index != MOUSE_BUTTON_LEFT:
			return
		# While the zoom is open the scene ignores presses: the overlay closes
		# only when the click lands on the media (Haxe adds the listener to the
		# picture/video, not to the whole curtain).
		if _zoomed_node != null:
			return
		if button.pressed:
			_drag_start = button.position
			_dragging = true
		elif _dragging:
			_dragging = false
			_commit_swipe(button.position)
	# Touchscreen events are intentionally ignored: the host Godot application
	# owns touch input (and its mouse emulation), so the movie only reacts to
	# keyboard and mouse here.


## Open modal panels need the regular container routing (their buttons live in
## the SubViewport). click_through only applies to the normal scene.
func _click_through_modal() -> bool:
	if input_overlay != null and input_overlay.dialog_visible():
		return true
	if input_overlay != null and input_overlay.has_inline_inputs():
		return true
	if input_overlay != null and input_overlay.has_form():
		return true
	if _zoomed_node != null or zoom_overlay_open():
		return true
	if menu_open() or message_open():
		return true
	if _inventory_overlay != null and _inventory_overlay.is_open():
		return true
	if _battle_overlay != null and _battle_overlay.is_open():
		return true
	if _dflow_overlay != null and _dflow_overlay.is_open():
		return true
	return false


## Enables/disables the pass-through mode. When active (and no modal panel is
## open) the surface stops receiving GUI input; _input forwards only the clicks
## that land on interactive content, letting empty areas reach controls behind.
func _apply_click_through() -> void:
	if _container == null or not is_instance_valid(_container):
		return
	if not click_through:
		_container.mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_filter = Control.MOUSE_FILTER_STOP
		return
	if _click_through_modal():
		_container.mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_filter = Control.MOUSE_FILTER_STOP
		return
	_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## True when a surface-local point lands on interactive movie content. Used by
## click_through and available to hosts that want to arbitrate the pointer.
func pointer_hits_movie(surface_point: Vector2) -> bool:
	if _container == null or is_zero_approx(_container.scale.x):
		return false
	var stage_point := (surface_point - _container.position) / _container.scale.x
	return _stage_hits_movie(stage_point)


## Same check using movie viewport (stage) coordinates.
func stage_pointer_hits_movie(stage_point: Vector2) -> bool:
	return _stage_hits_movie(stage_point)


## Interactive movie content at a stage point: target/zoom/drag, open panels,
## dflow buttons, interface elements with actions and interactive instances.
## Transparent pixels are not evaluated: an interactive instance always holds.
func _stage_hits_movie(stage_point: Vector2) -> bool:
	if movie == null or scene == null:
		return false
	var logical := Vector2(logical_size())
	if stage_point.x < 0.0 or stage_point.y < 0.0 \
			or stage_point.x > logical.x or stage_point.y > logical.y:
		return false
	if zoom_overlay_open() or menu_open() or message_open() \
			or _drag_node != null or is_target_visible():
		return true
	if _inventory_overlay != null and _inventory_overlay.is_open():
		return true
	if _battle_overlay != null and _battle_overlay.is_open():
		return true
	if _dflow_overlay != null and _dflow_overlay.is_open():
		for index in _dflow_overlay.option_count():
			if _dflow_overlay.option_rect(index).has_point(stage_point):
				return true
	if _interface_layer != null:
		for entry in _interface_layer.get_children():
			if not (entry is TilBuciInterfaceContraption):
				continue
			var interface := entry as TilBuciInterfaceContraption
			if not interface.visible:
				continue
			if not interface.action_at(stage_point - interface.position).is_empty():
				return true
	var node := _top_instance_at(_stage_to_world(stage_point))
	if node == null or node.definition == null:
		return false
	return not TilBuciActionList.is_empty(node.definition.action)


func _commit_swipe(end_position: Vector2) -> void:
	var delta := end_position - _drag_start
	if delta.length() < 50.0:
		return
	if absf(delta.x) > absf(delta.y):
		dispatch_input_event("swiperight" if delta.x > 0.0 else "swipeleft")
	else:
		dispatch_input_event("swipedown" if delta.y > 0.0 else "swipeup")


func _fail(reason: String) -> void:
	TilBuciLog.error("surface", "Surface failure", {"reason": reason})
	load_failed.emit(reason)
