# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciInstanceNode
extends Control
## One TilBuci instance on screen.
##
## Coordinates come straight from the movie (top-left, pixels), so this node is
## positioned with position/size and rotated around its own top-left corner,
## matching the original Sprite behaviour.

signal activated(instance_name: String, local_position: Vector2)
signal hover_changed(instance_name: String, hovered: bool)
## Emitted when the movie highlight glow turns on/off for this instance.
signal highlight_changed(instance_name: String, active: bool)
## Emitted when the alt text popup should appear/disappear for this instance.
signal alt_text_popup_changed(instance_name: String, visible: bool)
## Emitted when the visual order (z_index) changes, so the surface can mirror it
## in the tree order (Godot picks mouse controls by tree order, not z_index).
signal order_changed()
## Collection assets may use a movie script as their end action (asset.action
## with a value other than next/previous/stop/loop). The surface runs it.
signal asset_action_requested(action_text: String)

## Asset types whose time is counted by the player (video/audio count on their
## own clocks), mirroring TilBuciImage._useTimer.
const TIMED_ASSET_TYPES := ["picture", "text", "paragraph", "html", "spritemap", "shape"]

const HighlightOverlay := preload("res://addons/tilbuci/runtime/tb_highlight.gd")

var definition: TilBuciInstanceDef
var asset: TilBuciAsset
var collection: TilBuciCollection
var movie: TilBuciMovie
var payload: Control
var current_layout: TilBuciLayout
var orientation: String = "horizontal"
## Applied to media paths so replace.setfile is honoured (may be invalid).
var media_resolver: Callable = Callable()
## Applied to text/paragraph content, mirroring parser.parseString() (resolves
## "$variables" and replace.setstring markers such as [NAME]).
var text_parser: Callable = Callable()
## Easing name from movie.json (movie.animation), used by every tween here.
var easing_name: String = "linear"
## Properties fixed by instance.set* (Haxe ImageSet.fixProp): they take
## precedence over the keyframe layout until instance.clear* or instance.clearall.
var _fixed_props: Dictionary = {}
var alt_text: String = ""
var _exiting: bool = false
var _warned_blend: bool = false
## Current line used by instance.scroll* on paragraph payloads.
var _scroll_line: int = 0
## Hover sources used by the movie highlight glow (mouse and target can overlap).
var _mouse_hovered: bool = false
var _target_hovered: bool = false
var _highlighted: bool = false
var _highlight_overlay: Control
## Alt text popup currently owned by the surface (mouse or target hover).
var _alt_text_shown: bool = false

var _tween: Tween
## Collection playback (asset.time + asset.action), like TilBuciImage:
## a 1 s Timer counts whole seconds and runs endAction() at asset.time.
var _asset_timer: Timer
var _asset_action := ""
var _asset_time := 0.0
var _asset_elapsed := 0.0
var _asset_playing: bool = false
## Mirrors InstanceImage._playOnLoad: false when a keyframe/action paused it.
var _play_on_load: bool = true
## Asset id last loaded from the keyframe definition. Runtime content changes
## (slideshow next/previous, narrative dialogue expressions) update `asset` but
## not this id, so the periodic keyframe reload keeps that content (Haxe
## compares the definition path with InstanceImage._path, which asset changes
## do not modify).
var _keyframe_asset_id := ""
## Running collection content transition (old payload leaving, new entering).
var _transition_tween: Tween
## Old payload kept alive until the transition finishes (freed if interrupted).
var _transition_old: Control


## The surface may build instances before its own root enters the SceneTree
## (a SceneTree script adding the surface in _initialize). Asset playback then
## starts once the instance is actually inside the tree.
func _ready() -> void:
	if _play_on_load:
		_start_asset_playback()
	refresh_highlight()
	refresh_alt_text_popup()


func _exit_tree() -> void:
	_free_highlight_overlay()


func _notification(what: int) -> void:
	# Visibility notifications also arrive while the parent is still adding the
	# node; creating the highlight overlay then would fail (parent busy).
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready():
		refresh_highlight()
		refresh_alt_text_popup()


func setup(setup_definition: TilBuciInstanceDef, setup_asset: TilBuciAsset,
		setup_movie: TilBuciMovie, setup_orientation: String, animate: bool,
		entry_time: float = -1.0) -> void:
	definition = setup_definition
	asset = setup_asset
	movie = setup_movie
	orientation = setup_orientation
	name = "Instance_" + definition.name.replace(" ", "_")
	set_meta("tilbuci_instance", definition.name)
	set_alt_text(definition.alt_text)
	focus_mode = Control.FOCUS_ALL if definition.focus else Control.FOCUS_NONE
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	pivot_offset = Vector2.ZERO
	size = Vector2(1.0, 1.0)
	modulate.a = 0.0

	current_layout = definition.layout(orientation)
	_keyframe_asset_id = asset.id if asset != null else ""
	_build_payload()

	easing_name = setup_movie.animation
	if not TilBuciEasing.is_known(easing_name):
		TilBuciLog.warning("instances", "Unknown easing", {"easing": easing_name})
		easing_name = "linear"

	if not mouse_entered.is_connected(_on_mouse_entered):
		mouse_entered.connect(_on_mouse_entered)
	if not mouse_exited.is_connected(_on_mouse_exited):
		mouse_exited.connect(_on_mouse_exited)
	# Haxe InstanceImage.load() places new instances at their "origin" entry
	# point and place() tweens them to the keyframe layout over movie.time:
	# "none" starts already in place (no entrance), "alpha" fades in, the
	# top/bottom/left/right variants slide in from that screen edge and the
	# "*keep" variants add the keyframe offset. The default (center) grows from
	# the screen centre with a 10x10 box, alpha 0. That is also what makes a
	# scene change animate: the same loadKeyframe() runs for a new scene, so
	# reused instances move from their old layout. Laying out instantly is
	# reserved for the very first load.
	var entry_duration := 0.0
	if animate:
		_place_entry_state(setup_movie, setup_movie.screen.logical_size(setup_orientation))
		entry_duration = setup_movie.time if entry_time < 0.0 else entry_time
	apply_layout(current_layout, entry_duration)
	_play_on_load = definition.play
	_start_asset_playback()


## Initial placement of a new instance, mirroring the first-load branch of
## InstanceImage.load(): coordinates, size, alpha and rotation come from the
## keyframe except for the origin-specific entry edge/centre.
func _place_entry_state(entry_movie: TilBuciMovie, logical: Vector2i) -> void:
	var layout := current_layout
	var target := Vector2(maxf(1.0, layout.width), maxf(1.0, layout.height))
	rotation_degrees = layout.rotation
	match entry_movie.origin:
		"none":
			# Already in place: no entrance animation at all.
			position = Vector2(layout.x, layout.y)
			size = target
			modulate.a = layout.alpha
		"alpha":
			position = Vector2(layout.x, layout.y)
			size = target
			modulate.a = 0.0
		"top":
			size = target
			modulate.a = layout.alpha
			position = Vector2(layout.x, -10.0 - target.y)
		"topkeep":
			size = target
			modulate.a = layout.alpha
			position = Vector2(layout.x, -10.0 - float(logical.y) + layout.y)
		"bottom":
			size = target
			modulate.a = layout.alpha
			position = Vector2(layout.x, float(logical.y) + 10.0)
		"bottomkeep":
			size = target
			modulate.a = layout.alpha
			position = Vector2(layout.x, float(logical.y) + 10.0 + layout.y)
		"left":
			size = target
			modulate.a = layout.alpha
			position = Vector2(-10.0 - target.x, layout.y)
		"leftkeep":
			size = target
			modulate.a = layout.alpha
			position = Vector2(-10.0 - float(logical.x) + layout.x, layout.y)
		"right":
			size = target
			modulate.a = layout.alpha
			position = Vector2(float(logical.x) + 10.0, layout.y)
		"rightkeep":
			size = target
			modulate.a = layout.alpha
			position = Vector2(float(logical.x) + 10.0 + layout.x, layout.y)
		_:
			# center (movie default): grow from the centre.
			position = Vector2(logical) * 0.5
			size = Vector2(10.0, 10.0)
			modulate.a = 0.0
			rotation_degrees = 0.0


## Animates the removal of this instance following movie.origin, then frees it.
func animate_exit(exit_movie: TilBuciMovie, logical: Vector2, duration: float) -> void:
	if _exiting:
		return
	_exiting = true
	_mouse_hovered = false
	_target_hovered = false
	refresh_highlight()
	refresh_alt_text_popup()
	# The instance is leaving the scene: it must not swallow mouse clicks nor
	# keep running its collection timer/transition.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stop_asset_timer(true)
	_kill_transition_tween()
	_stop_tween()
	var end_position := position
	var end_size := size
	var end_alpha := modulate.a
	match exit_movie.origin:
		"none":
			end_alpha = 0.0
		"alpha":
			end_alpha = 0.0
		"top":
			end_position.y = logical.y + 10.0
		"topkeep":
			end_position.y = logical.y + 10.0 + position.y
		"bottom":
			end_position.y = -10.0 - size.y
		"bottomkeep":
			end_position.y = -10.0 - logical.y + position.y
		"left":
			end_position.x = logical.x + 10.0
		"leftkeep":
			end_position.x = logical.x + 10.0 + position.x
		"right":
			end_position.x = -10.0 - size.x
		"rightkeep":
			end_position.x = -10.0 - logical.x + position.x
		_:
			end_size = Vector2.ONE
			end_position = logical * 0.5
			end_alpha = 0.0
	var tween := create_tween().set_parallel(true)
	tween.set_trans(TilBuciEasing.transition(easing_name))
	tween.set_ease(TilBuciEasing.ease_type(easing_name))
	tween.tween_property(self, "position", end_position, duration)
	tween.tween_property(self, "size", end_size, duration)
	tween.tween_property(self, "modulate:a", end_alpha, duration)
	tween.finished.connect(func() -> void:
		if is_instance_valid(self):
			queue_free()
	)


func apply_layout(layout: TilBuciLayout, duration: float = 0.0) -> void:
	if layout == null or _exiting:
		return
	# instance.set* values override the layout in every keyframe/scene reload,
	# mirroring ImageSet.setProp() ignoring fixed properties.
	if not _fixed_props.is_empty():
		layout = _layout_with_fixed(layout)
	current_layout = layout.copy()
	layout = current_layout
	visible = layout.visible
	# Keep instances inside the content band (TilBuciSurface reserves 500-wide
	# bands per layer, so interfaces/menus/cover always stay above the scene).
	var order := clampi(layout.order, 0, 499)
	if z_index != order:
		z_index = order
		order_changed.emit()
	mouse_filter = Control.MOUSE_FILTER_STOP if layout.visible else Control.MOUSE_FILTER_IGNORE
	var target_position := Vector2(layout.x, layout.y)
	var target_size := Vector2(maxf(1.0, layout.width), maxf(1.0, layout.height))
	if duration <= 0.0 or not is_inside_tree():
		_stop_tween()
		position = target_position
		size = target_size
		rotation_degrees = layout.rotation
		modulate.a = layout.alpha
		refresh_visuals()
		return
	_stop_tween()
	_tween = create_tween().set_parallel(true)
	_tween.set_trans(TilBuciEasing.transition(easing_name))
	_tween.set_ease(TilBuciEasing.ease_type(easing_name))
	_tween.tween_property(self, "position", target_position, duration)
	_tween.tween_property(self, "size", target_size, duration)
	_tween.tween_property(self, "rotation_degrees", layout.rotation, duration)
	_tween.tween_property(self, "modulate:a", layout.alpha, duration)


## --- property access used by the script engine ------------------------------

func get_prop(prop: String) -> float:
	match prop:
		"order":
			return float(current_layout.order)
		"x":
			return current_layout.x
		"y":
			return current_layout.y
		"width":
			return current_layout.width
		"height":
			return current_layout.height
		"alpha":
			return current_layout.alpha
		"rotation":
			return current_layout.rotation
		"volume":
			return current_layout.volume
		"pan":
			return current_layout.pan
		"coloralpha":
			return current_layout.color_alpha
		"fontsize":
			return float(current_layout.text_size)
		"fontleading":
			return current_layout.text_leading
		_:
			TilBuciLog.warning("instances", "Unknown numeric property", {"prop": prop})
			return 0.0


## instance.set* fixes the property (Haxe ImageSet.fixProp): the value overrides
## the keyframe layout in later reloads until clear_prop/clear_all_props.
func set_prop(prop: String, value: float) -> bool:
	if not _write_numeric_prop(prop, value):
		return false
	_fixed_props[prop] = _layout_value(prop)
	apply_layout(current_layout, 0.0)
	return true


func set_bool_prop(prop: String, value: bool) -> bool:
	if not _write_bool_prop(prop, value):
		return false
	_fixed_props[prop] = value
	apply_layout(current_layout, 0.0)
	return true


func get_bool_prop(prop: String) -> bool:
	match prop:
		"visible":
			return current_layout.visible
		"fontbold":
			return current_layout.text_bold
		"fontitalic":
			return current_layout.text_italic
		"playing":
			return is_media_playing()
		_:
			return false


func set_string_prop(prop: String, value: String) -> bool:
	if prop == "text" or prop == "paragraph":
		set_text_content(value)
		return true
	if not _write_string_prop(prop, value):
		return false
	_fixed_props[prop] = _layout_value(prop)
	refresh_visuals()
	return true


func get_string_prop(prop: String) -> String:
	match prop:
		"text", "paragraph":
			return text_content()
		"font":
			return current_layout.text_font
		"fontcolor":
			return current_layout.text_color.to_html(false)
		"color":
			return current_layout.color.to_html(false)
		"fontalign":
			return current_layout.text_align
		"fontbackground":
			return current_layout.text_background
		_:
			return ""


## instance.clear* releases the fixed value and restores the keyframe layout.
func clear_prop(prop: String) -> bool:
	if definition == null:
		return false
	_fixed_props.erase(prop)
	var base := definition.layout(orientation)
	match prop:
		"order":
			return _write_numeric_and_apply("order", float(base.order))
		"x":
			return _write_numeric_and_apply("x", base.x)
		"y":
			return _write_numeric_and_apply("y", base.y)
		"width":
			return _write_numeric_and_apply("width", base.width)
		"height":
			return _write_numeric_and_apply("height", base.height)
		"alpha":
			return _write_numeric_and_apply("alpha", base.alpha)
		"rotation":
			return _write_numeric_and_apply("rotation", base.rotation)
		"volume":
			return _write_numeric_and_apply("volume", base.volume)
		"pan":
			return _write_numeric_and_apply("pan", base.pan)
		"coloralpha":
			return _write_numeric_and_apply("coloralpha", base.color_alpha)
		"visible":
			return _write_bool_and_apply("visible", base.visible)
		"fontsize":
			return _write_numeric_and_apply("fontsize", float(base.text_size))
		"fontcolor":
			return _write_string_and_apply("fontcolor", base.text_color.to_html(false))
		"fontbold":
			return _write_bool_and_apply("fontbold", base.text_bold)
		"fontitalic":
			return _write_bool_and_apply("fontitalic", base.text_italic)
		"fontleading":
			return _write_numeric_and_apply("fontleading", base.text_leading)
		"color":
			return _write_string_and_apply("color", base.color.to_html(false))
		"fontalign":
			return _write_string_and_apply("fontalign", base.text_align)
		"fontbackground":
			return _write_string_and_apply("fontbackground", base.text_background)
		"font":
			return _write_string_and_apply("font", base.text_font)
		_:
			TilBuciLog.warning("instances", "unknown clear", {"prop": prop})
			return false


func clear_all_props() -> bool:
	if definition == null:
		return false
	_fixed_props.clear()
	apply_layout(definition.layout(orientation), 0.0)
	return true


## --- fixed property helpers -------------------------------------------------

## Copies the layout and overlays the values fixed by instance.set*.
func _layout_with_fixed(base: TilBuciLayout) -> TilBuciLayout:
	var merged: TilBuciLayout = base.copy()
	for prop in _fixed_props.keys():
		var value = _fixed_props[prop]
		if value == null:
			continue
		match String(prop):
			"order":
				merged.order = int(value)
			"x":
				merged.x = float(value)
			"y":
				merged.y = float(value)
			"width":
				merged.width = maxf(1.0, float(value))
			"height":
				merged.height = maxf(1.0, float(value))
			"alpha":
				merged.alpha = clampf(float(value), 0.0, 1.0)
			"rotation":
				merged.rotation = float(value)
			"volume":
				merged.volume = clampf(float(value), 0.0, 1.0)
			"pan":
				merged.pan = clampf(float(value), -1.0, 1.0)
			"coloralpha":
				merged.color_alpha = clampf(float(value), 0.0, 1.0)
			"fontsize":
				merged.text_size = maxi(1, int(value))
			"fontleading":
				merged.text_leading = float(value)
			"visible":
				merged.visible = bool(value)
			"fontbold":
				merged.text_bold = bool(value)
			"fontitalic":
				merged.text_italic = bool(value)
			"font":
				merged.text_font = String(value)
			"fontcolor":
				if value is Color:
					merged.text_color = value
			"color":
				if value is Color:
					merged.color = value
			"fontalign":
				merged.text_align = String(value)
			"fontbackground":
				merged.text_background = String(value)
	return merged


## Effective value of a property in the current layout (what gets fixed).
func _layout_value(prop: String) -> Variant:
	match prop:
		"order":
			return current_layout.order
		"x":
			return current_layout.x
		"y":
			return current_layout.y
		"width":
			return current_layout.width
		"height":
			return current_layout.height
		"alpha":
			return current_layout.alpha
		"rotation":
			return current_layout.rotation
		"volume":
			return current_layout.volume
		"pan":
			return current_layout.pan
		"coloralpha":
			return current_layout.color_alpha
		"fontsize":
			return current_layout.text_size
		"fontleading":
			return current_layout.text_leading
		"visible":
			return current_layout.visible
		"fontbold":
			return current_layout.text_bold
		"fontitalic":
			return current_layout.text_italic
		"font":
			return current_layout.text_font
		"fontcolor":
			return current_layout.text_color
		"color":
			return current_layout.color
		"fontalign":
			return current_layout.text_align
		"fontbackground":
			return current_layout.text_background
	return null


func _write_numeric_prop(prop: String, value: float) -> bool:
	match prop:
		"order":
			current_layout.order = int(round(value))
		"x":
			current_layout.x = value
		"y":
			current_layout.y = value
		"width":
			current_layout.width = maxf(1.0, value)
		"height":
			current_layout.height = maxf(1.0, value)
		"alpha":
			current_layout.alpha = clampf(value, 0.0, 1.0)
		"rotation":
			current_layout.rotation = value
		"volume":
			current_layout.volume = clampf(value, 0.0, 1.0)
		"pan":
			current_layout.pan = clampf(value, -1.0, 1.0)
		"coloralpha":
			current_layout.color_alpha = clampf(value, 0.0, 1.0)
		"fontsize":
			current_layout.text_size = maxi(1, int(round(value)))
		"fontleading":
			current_layout.text_leading = value
		_:
			TilBuciLog.warning("instances", "Unknown numeric property", {"prop": prop})
			return false
	return true


func _write_bool_prop(prop: String, value: bool) -> bool:
	match prop:
		"visible":
			current_layout.visible = value
		"fontbold":
			current_layout.text_bold = value
		"fontitalic":
			current_layout.text_italic = value
		_:
			return false
	return true


func _write_string_prop(prop: String, value: String) -> bool:
	match prop:
		"font":
			current_layout.text_font = value
		"fontcolor":
			current_layout.text_color = TilBuciUtil.parse_color(value, current_layout.text_color)
		"color":
			current_layout.color = TilBuciUtil.parse_color(value, current_layout.color)
		"fontalign":
			current_layout.text_align = value
		"fontbackground":
			current_layout.text_background = value
		_:
			return false
	return true


func _write_numeric_and_apply(prop: String, value: float) -> bool:
	if not _write_numeric_prop(prop, value):
		return false
	apply_layout(current_layout, 0.0)
	return true


func _write_bool_and_apply(prop: String, value: bool) -> bool:
	if not _write_bool_prop(prop, value):
		return false
	apply_layout(current_layout, 0.0)
	return true


func _write_string_and_apply(prop: String, value: String) -> bool:
	if not _write_string_prop(prop, value):
		return false
	refresh_visuals()
	return true


## --- media ------------------------------------------------------------------

## Replaces the asset and rebuilds the payload when it actually changed.
## Keyframes can reuse the same instance name with a different asset (the
## solarsystem "about" panel does this), so the payload cannot be kept.
## `new_collection` is the keyframe definition collection; it is applied only
## when the definition asset changes.
func set_asset(new_asset: TilBuciAsset,
		new_collection: TilBuciCollection = null) -> bool:
	var new_id := new_asset.id if new_asset != null else ""
	var changed := _keyframe_asset_id != new_id \
		or asset == null or new_asset == null or asset.type != new_asset.type
	if not changed:
		# Same definition asset: keep the content currently displayed (the
		# slideshow or a narrative expression may have changed it).
		return false
	_keyframe_asset_id = new_id
	asset = new_asset
	if new_collection != null:
		collection = new_collection
	# Haxe InstanceImage.load() updates _playOnLoad only when the definition
	# asset changes; a periodic keyframe reload must not resume a paused asset.
	_play_on_load = definition.play
	_build_payload()
	refresh_visuals()
	# Keyframes can reuse the instance with another asset; its own time/action
	# starts counting now, like TilBuciImage.load() on an existing instance.
	_start_asset_playback()
	return true


## Changes the collection asset with the collection transition (right/left/top/
## bottom/alpha over collection.time), like InstanceImage.next()/previous().
func load_asset(asset_id: String) -> bool:
	return _switch_asset(asset_id, 0)


## Runtime content change from another collection (narrative dialogue
## expressions), mirroring InstanceImage.loadCollectionAsset(). The keyframe
## definition tracking stays untouched, so a keyframe reload keeps the content.
func load_collection_asset(collection_id: String, asset_id: String) -> bool:
	if movie == null or collection_id.is_empty() or asset_id.is_empty():
		return false
	var target_collection := movie.collection(collection_id)
	if target_collection == null or target_collection.asset(asset_id) == null:
		return false
	if collection != null and collection.id == collection_id \
			and asset != null and asset.id == asset_id:
		return true
	collection = target_collection
	return _switch_asset(asset_id, 0)


func next_asset() -> bool:
	return _cycle_asset(1)


func previous_asset() -> bool:
	return _cycle_asset(-1)


## Current asset id ("" when no asset is set). Used by tests/HUDs.
func asset_id() -> String:
	return asset.id if asset != null else ""


## Texture currently rendered by a picture payload. Used by instance.zoom,
## which shows the current media (Haxe InstanceImage.currentMedia), including
## a page selected at runtime through a collection.
func current_texture() -> Texture2D:
	var rect := payload as TextureRect
	if rect == null:
		return null
	return rect.texture


## Stream currently played by a video payload (see current_texture).
func current_video_stream() -> VideoStream:
	var player := payload as VideoStreamPlayer
	if player == null:
		return null
	return player.stream


## True while a collection content transition is running.
func is_transitioning() -> bool:
	return _transition_tween != null and _transition_tween.is_valid()


## True while the asset timer (collection slideshow) is counting.
func is_asset_playing() -> bool:
	return _asset_playing


func play_media() -> bool:
	_play_on_load = true
	var handled := _play_asset_timer()
	if payload == null:
		return handled
	# Unsupported media (e.g. an MP4 video) is displayed as a placeholder
	# panel. play/pause/stop are no-ops there, but must report success:
	# scripts like acstart = [instance.play videobg, soundplay intro] would
	# otherwise abort before the sound effect (run() stops on a false result).
	if payload is PanelContainer:
		return true
	if payload is VideoStreamPlayer:
		var video := payload as VideoStreamPlayer
		video.paused = false
		if not video.is_playing():
			video.play()
		return true
	if payload.has_method("play"):
		payload.call("play")
		return true
	for child in payload.get_children():
		if child is AudioStreamPlayer:
			(child as AudioStreamPlayer).play()
			return true
		if child is VideoStreamPlayer:
			var video := child as VideoStreamPlayer
			video.paused = false
			if not video.is_playing():
				video.play()
			return true
	return handled


func pause_media() -> bool:
	_play_on_load = false
	var handled := _pause_asset_timer()
	if payload == null:
		return handled
	if payload is PanelContainer:
		return true
	if payload is VideoStreamPlayer:
		(payload as VideoStreamPlayer).paused = true
		return true
	if payload.has_method("pause"):
		payload.call("pause")
		return true
	for child in payload.get_children():
		if child is AudioStreamPlayer:
			(child as AudioStreamPlayer).stop()
			return true
		if child is VideoStreamPlayer:
			(child as VideoStreamPlayer).paused = true
			return true
	return handled


func stop_media() -> bool:
	_play_on_load = false
	_stop_asset_timer(true)
	var handled := _asset_time > 0.0 and asset != null and asset.type in TIMED_ASSET_TYPES
	if payload is PanelContainer:
		return true
	if payload is VideoStreamPlayer:
		(payload as VideoStreamPlayer).stop()
		return true
	if payload != null and payload.has_method("stop"):
		payload.call("stop")
		return true
	for child in payload.get_children():
		if child is AudioStreamPlayer:
			(child as AudioStreamPlayer).stop()
			return true
		if child is VideoStreamPlayer:
			(child as VideoStreamPlayer).stop()
			return true
	return handled


func is_media_playing() -> bool:
	if _asset_playing:
		return true
	if payload == null:
		return false
	if payload is TilBuciSpritemapDisplay:
		return (payload as TilBuciSpritemapDisplay).playing
	if payload is VideoStreamPlayer:
		var video := payload as VideoStreamPlayer
		return video.is_playing() and not video.paused
	for child in payload.get_children():
		if child is AudioStreamPlayer:
			return (child as AudioStreamPlayer).playing
		if child is VideoStreamPlayer:
			return (child as VideoStreamPlayer).is_playing()
	return false


func text_content() -> String:
	if payload is Label:
		return (payload as Label).text
	if payload is RichTextLabel:
		return (payload as RichTextLabel).text
	return ""


func set_text_content(value: String) -> bool:
	_scroll_line = 0
	if text_parser.is_valid():
		value = String(text_parser.call(value))
	if payload is Label:
		(payload as Label).text = value
		return true
	if payload is RichTextLabel:
		(payload as RichTextLabel).text = value
		(payload as RichTextLabel).scroll_to_line(0)
		return true
	return false


## Current paragraph scroll line (0 = top). Used by tests and HUDs.
func scroll_line() -> int:
	return _scroll_line


## Scrolls a paragraph by lines: 1 down, -1 up, 0 top, 2 bottom.
func scroll_text(mode: int) -> bool:
	if not (payload is RichTextLabel):
		return false
	var label := payload as RichTextLabel
	var max_line := maxi(0, label.get_line_count() - 1)
	match mode:
		1:
			_scroll_line = mini(_scroll_line + 1, max_line)
		-1:
			_scroll_line = maxi(_scroll_line - 1, 0)
		0:
			_scroll_line = 0
		2:
			_scroll_line = max_line
		_:
			return false
	label.scroll_to_line(_scroll_line)
	return true


func refresh_visuals() -> void:
	if payload == null:
		return
	if current_layout.color_alpha > 0.0:
		self_modulate = Color.WHITE.lerp(current_layout.color, current_layout.color_alpha)
	else:
		self_modulate = Color.WHITE
	var volume_db := linear_to_db(clampf(current_layout.volume, 0.0001, 1.0))
	if payload is VideoStreamPlayer:
		(payload as VideoStreamPlayer).volume_db = volume_db
	for child in payload.get_children():
		if child is AudioStreamPlayer:
			(child as AudioStreamPlayer).volume_db = volume_db
		elif child is VideoStreamPlayer:
			(child as VideoStreamPlayer).volume_db = volume_db
	_apply_blend()
	if payload is Label or payload is RichTextLabel:
		TilBuciInstanceFactory.apply_text_style(payload, current_layout, movie)


## Applies the blend mode allowed by the profile (normal/add/multiply/subtract).
func _apply_blend() -> void:
	var blend := current_layout.blend.to_lower()
	var mode := CanvasItemMaterial.BLEND_MODE_MIX
	match blend:
		"add":
			mode = CanvasItemMaterial.BLEND_MODE_ADD
		"multiply":
			mode = CanvasItemMaterial.BLEND_MODE_MUL
		"subtract":
			mode = CanvasItemMaterial.BLEND_MODE_SUB
		"", "normal":
			mode = CanvasItemMaterial.BLEND_MODE_MIX
		_:
			if not _warned_blend:
				_warned_blend = true
				TilBuciLog.warning("instances", "Blend mode not supported by the profile", {
					"blend": blend,
					"instance": definition.name if definition != null else "",
				})
			mode = CanvasItemMaterial.BLEND_MODE_MIX
	if mode == CanvasItemMaterial.BLEND_MODE_MIX:
		if material != null:
			material = null
		return
	if material is CanvasItemMaterial and (material as CanvasItemMaterial).blend_mode == mode:
		return
	var canvas_material := CanvasItemMaterial.new()
	canvas_material.blend_mode = mode
	material = canvas_material


## Focus mode (accessibility.focus*): the Haxe player applies UnfocusShader to
## every instance whose keyframe entry is not marked as focus. Godot has no
## per-item shader filter, so non-focused instances are dimmed through the
## modulate RGB (alpha keeps following the keyframe tween).
func set_unfocused(unfocused: bool) -> void:
	var level := 0.55 if unfocused else 1.0
	modulate = Color(level, level, level, modulate.a)


## Alt text is shown in the surface popup (mouse or target hover) and used by
## the accessibility actions. The native tooltip stays disabled to avoid a
## second, unstyled popup.
func set_alt_text(value: String) -> void:
	alt_text = value
	tooltip_text = ""
	refresh_alt_text_popup()


## Seeks the current media (video/audio) to the given position in seconds,
## like the Haxe player (instance.seek uses seconds in ActionInfo and seek()).
func seek_media(seconds: int) -> bool:
	var target := maxf(0.0, float(seconds))
	if payload == null:
		return false
	if payload is VideoStreamPlayer:
		(payload as VideoStreamPlayer).stream_position = target
		return true
	for child in payload.get_children():
		if child is AudioStreamPlayer:
			(child as AudioStreamPlayer).seek(target)
			return true
		if child is VideoStreamPlayer:
			(child as VideoStreamPlayer).stream_position = target
			return true
	return false


## Current playback time in seconds, mirroring InstanceImage.getTime():
## timed collection assets count whole seconds on the asset timer and
## video/audio read the player stream position.
func media_time() -> float:
	if asset != null and asset.type in TIMED_ASSET_TYPES:
		return _asset_elapsed
	if payload == null:
		return 0.0
	if payload is VideoStreamPlayer:
		return (payload as VideoStreamPlayer).stream_position
	for child in payload.get_children():
		if child is VideoStreamPlayer:
			return (child as VideoStreamPlayer).stream_position
		if child is AudioStreamPlayer:
			return (child as AudioStreamPlayer).get_playback_position()
	return 0.0


## Total media time in seconds (InstanceImage.getTotalTime; 1 s fallback).
func media_total_time() -> float:
	if asset != null and asset.type in TIMED_ASSET_TYPES:
		return maxf(1.0, _asset_time)
	if payload == null:
		return 1.0
	if payload is VideoStreamPlayer:
		return maxf(1.0, (payload as VideoStreamPlayer).get_stream_length())
	for child in payload.get_children():
		if child is VideoStreamPlayer:
			return maxf(1.0,
					(child as VideoStreamPlayer).get_stream_length())
		if child is AudioStreamPlayer:
			var stream := (child as AudioStreamPlayer).stream
			return maxf(1.0, stream.get_length()) if stream != null else 1.0
	return 1.0


func payload_mouse_ignore(node: Node) -> void:
	if node == null:
		return
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		payload_mouse_ignore(child)


## --- internals --------------------------------------------------------------

func _build_payload() -> void:
	_free_payload()
	if movie == null or definition == null or asset == null:
		return
	payload = _create_payload()
	if payload == null:
		return
	refresh_visuals()


## Builds and attaches the Control that renders the current asset.
func _create_payload() -> Control:
	var built := TilBuciInstanceFactory.build(definition, asset, movie, current_layout,
		media_resolver, text_parser)
	if built == null:
		return null
	add_child(built)
	built.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	payload_mouse_ignore(built)
	_connect_payload_media(built)
	return built


func _free_payload() -> void:
	_stop_asset_timer(true)
	_kill_transition_tween()
	if payload != null and is_instance_valid(payload):
		payload.queue_free()
	payload = null


func _kill_transition_tween() -> void:
	if _transition_tween != null and _transition_tween.is_valid():
		_transition_tween.kill()
	_transition_tween = null
	if _transition_old != null and is_instance_valid(_transition_old):
		_transition_old.queue_free()
	_transition_old = null


## --- collection playback ----------------------------------------------------

func _ensure_asset_timer() -> Timer:
	if _asset_timer == null or not is_instance_valid(_asset_timer):
		_asset_timer = Timer.new()
		_asset_timer.wait_time = 1.0
		_asset_timer.one_shot = false
		_asset_timer.timeout.connect(_on_asset_tick)
		add_child(_asset_timer)
	return _asset_timer


## TilBuciImage.startTimer(): (re)starts counting the current asset time.
func _start_asset_playback() -> void:
	_stop_asset_timer(true)
	if asset == null or definition == null:
		return
	_asset_action = asset.action
	_asset_time = maxf(0.0, asset.time)
	_asset_elapsed = 0.0
	if not _play_on_load or _asset_time <= 0.0 or not (asset.type in TIMED_ASSET_TYPES):
		return
	if is_inside_tree():
		_ensure_asset_timer().start()
		_asset_playing = true


## Stops the asset timer; reset=false pauses (Haxe pause keeps the count).
func _stop_asset_timer(reset: bool) -> void:
	if _asset_timer != null and is_instance_valid(_asset_timer):
		_asset_timer.stop()
	_asset_playing = false
	if reset:
		_asset_elapsed = 0.0


func _play_asset_timer() -> bool:
	if asset == null or _asset_time <= 0.0 or not (asset.type in TIMED_ASSET_TYPES):
		return false
	if not _asset_playing and is_inside_tree():
		_ensure_asset_timer().start()
		_asset_playing = true
	return true


func _pause_asset_timer() -> bool:
	if asset == null or _asset_time <= 0.0 or not (asset.type in TIMED_ASSET_TYPES):
		return false
	_stop_asset_timer(false)
	return true


func _on_asset_tick() -> void:
	if not _asset_playing:
		return
	_asset_elapsed += 1.0
	if _asset_elapsed < _asset_time:
		return
	_asset_elapsed = 0.0
	_run_asset_action()


## Videos count their own time: TilBuciImage.onEnd() restarts the stream for
## every action except next/previous/stop and then runs endAction(). An empty
## action means "loop" in the editor, so it must restart too.
func _connect_payload_media(node: Node) -> void:
	if node is VideoStreamPlayer:
		var player := node as VideoStreamPlayer
		player.loop = false
		if not player.has_meta("tilbuci_video_end"):
			player.set_meta("tilbuci_video_end", true)
			player.finished.connect(_on_video_finished.bind(player))
	for child in node.get_children():
		_connect_payload_media(child)


func _on_video_finished(player: VideoStreamPlayer) -> void:
	if not is_instance_valid(player) or asset == null:
		return
	# Ignore a payload already replaced by a collection transition.
	var still_current := payload == player
	if not still_current and payload != null and is_instance_valid(payload):
		still_current = payload.is_ancestor_of(player)
	if not still_current:
		return
	_asset_action = asset.action
	if not (_asset_action in ["next", "previous", "stop"]):
		player.stream_position = 0.0
		player.play()
	_run_asset_action()


## TilBuciImage.endAction(): next/previous change the asset, stop freezes, loop
## restarts the count and any other value is a movie script.
func _run_asset_action() -> void:
	match _asset_action:
		"next":
			next_asset()
		"previous":
			previous_asset()
		"stop":
			stop_media()
		"", "loop":
			pass
		_:
			asset_action_requested.emit(_asset_action)


func _cycle_asset(direction: int) -> bool:
	if collection == null or asset == null:
		return false
	var ids := collection.sorted_asset_ids()
	if ids.is_empty():
		return false
	var current_index := ids.find(asset.id)
	if current_index < 0:
		current_index = 0
	var next_index := posmod(current_index + direction, ids.size())
	return _switch_asset(ids[next_index], direction)


## Loads asset_id and cross-transitions the payloads (collection.transition over
## collection.time). direction < 0 mirrors left/right and top/bottom.
func _switch_asset(asset_id: String, direction: int) -> bool:
	if collection == null or movie == null or definition == null:
		return false
	var new_asset := collection.asset(asset_id)
	if new_asset == null:
		TilBuciLog.error("instances", "Asset not found", {"asset": asset_id})
		return false
	_stop_asset_timer(true)
	if asset != null and asset.id == new_asset.id:
		# Same content (single-asset collection with "next"): only restart.
		_start_asset_playback()
		return true
	var old_payload := payload
	payload = null
	asset = new_asset
	var new_payload := _create_payload()
	if new_payload == null:
		_build_payload()
		_start_asset_playback()
		return true
	payload = new_payload
	refresh_visuals()
	_transition_payloads(old_payload, new_payload, direction)
	_start_asset_playback()
	return true


## Applies the collection transition between the old and new payloads. Mirrors
## InstanceImage.onLoad(): "right" slides the new content from the right while
## the old one leaves to the left; direction < 0 swaps the pairs ("previous").
func _transition_payloads(old_payload: Control, new_payload: Control, direction: int) -> void:
	_kill_transition_tween()
	if old_payload == null or not is_instance_valid(old_payload):
		return
	new_payload.position = Vector2.ZERO
	old_payload.position = Vector2.ZERO
	new_payload.modulate.a = 1.0
	old_payload.modulate.a = 1.0
	var duration := collection.time if collection != null else 0.0
	var transition := collection.transition.to_lower() if collection != null else "alpha"
	if direction < 0:
		match transition:
			"right":
				transition = "left"
			"left":
				transition = "right"
			"top":
				transition = "bottom"
			"bottom":
				transition = "top"
	if duration <= 0.0 or not (transition in ["alpha", "right", "left", "top", "bottom"]):
		old_payload.queue_free()
		return
	_transition_old = old_payload
	var tween := create_tween().set_parallel(true)
	tween.set_trans(TilBuciEasing.transition(easing_name))
	tween.set_ease(TilBuciEasing.ease_type(easing_name))
	var width := size.x
	var height := size.y
	match transition:
		"alpha":
			new_payload.modulate.a = 0.0
			tween.tween_property(new_payload, "modulate:a", 1.0, duration)
			tween.tween_property(old_payload, "modulate:a", 0.0, duration)
		"right":
			new_payload.position.x = width
			tween.tween_property(new_payload, "position:x", 0.0, duration)
			tween.tween_property(old_payload, "position:x", -width, duration)
		"left":
			new_payload.position.x = -width
			tween.tween_property(new_payload, "position:x", 0.0, duration)
			tween.tween_property(old_payload, "position:x", width, duration)
		"top":
			new_payload.position.y = -height
			tween.tween_property(new_payload, "position:y", 0.0, duration)
			tween.tween_property(old_payload, "position:y", height, duration)
		"bottom":
			new_payload.position.y = height
			tween.tween_property(new_payload, "position:y", 0.0, duration)
			tween.tween_property(old_payload, "position:y", -height, duration)
	tween.finished.connect(func() -> void:
		if is_instance_valid(old_payload):
			old_payload.queue_free()
		if _transition_old == old_payload:
			_transition_old = null
		if _transition_tween == tween:
			_transition_tween = null
	)
	_transition_tween = tween


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			activated.emit(definition.name, button.position)
			accept_event()


## --- movie highlight glow ---------------------------------------------------

## Mouse hover over this instance (Control mouse signals and click-through
## hover checks in the surface).
func set_mouse_hovered(value: bool) -> void:
	_mouse_hovered = value
	refresh_highlight()
	refresh_alt_text_popup()


## Target hover over this instance (TilBuciSurface target checks). Highlight
## requires a click action on the instance.
func set_target_hovered(value: bool) -> void:
	_target_hovered = value
	refresh_highlight()
	refresh_alt_text_popup()


## True when the mouse or the target is over this instance (alt text popup).
func is_alt_text_hovered() -> bool:
	return _alt_text_eligible()


func is_target_hovered() -> bool:
	return _target_hovered


## Recomputes whether the alt text popup should be shown for this instance.
func refresh_alt_text_popup() -> void:
	var active := _alt_text_eligible()
	if active == _alt_text_shown:
		return
	_alt_text_shown = active
	alt_text_popup_changed.emit(definition.name if definition != null else "", active)


func _alt_text_eligible() -> bool:
	if _exiting or not is_visible_in_tree():
		return false
	if alt_text.strip_edges().is_empty():
		return false
	return _mouse_hovered or _target_hovered


## Recomputes whether the glow should be visible and creates/frees its overlay.
func refresh_highlight() -> void:
	var active := _highlight_eligible()
	if active == _highlighted:
		if active:
			_sync_highlight_overlay()
		return
	_highlighted = active
	if active:
		_ensure_highlight_overlay()
		_sync_highlight_overlay()
	else:
		_free_highlight_overlay()
	highlight_changed.emit(definition.name if definition != null else "", active)


func is_highlighted() -> bool:
	return _highlighted


## Overlay node currently drawing the glow (null when not highlighted).
func highlight_overlay() -> Control:
	if _highlight_overlay != null and is_instance_valid(_highlight_overlay):
		return _highlight_overlay
	return null


func _highlight_eligible() -> bool:
	if not (_mouse_hovered or _target_hovered):
		return false
	if _exiting or not is_visible_in_tree():
		return false
	if movie == null or not movie.has_highlight():
		return false
	return definition != null and not TilBuciActionList.is_empty(definition.action)


func _ensure_highlight_overlay() -> void:
	if _highlight_overlay != null and is_instance_valid(_highlight_overlay):
		return
	var parent := get_parent()
	if parent == null:
		return
	_highlight_overlay = HighlightOverlay.new()
	_highlight_overlay.name = "Highlight_" + name
	_highlight_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if movie != null:
		_highlight_overlay.color = movie.highlight_color
	_highlight_overlay.sync_with(self)
	# The sibling cannot be added while the parent is still setting up this
	# instance (hover may change during _ready); attach it at the end of the frame.
	call_deferred("_attach_highlight_overlay", _highlight_overlay, parent)


func _attach_highlight_overlay(overlay, parent) -> void:
	# Untyped on purpose: the deferred call may arrive after the overlay or the
	# parent was freed, and typed parameters would fail before this check.
	if overlay == null or not is_instance_valid(overlay):
		return
	if _highlight_overlay != overlay or overlay.is_queued_for_deletion():
		return
	if not is_instance_valid(parent) or parent != get_parent():
		return
	if overlay.get_parent() == null:
		parent.add_child(overlay)
		overlay.sync_with(self)


func _sync_highlight_overlay() -> void:
	if _highlight_overlay == null or not is_instance_valid(_highlight_overlay):
		return
	if movie != null:
		_highlight_overlay.color = movie.highlight_color
	_highlight_overlay.sync_with(self)


func _free_highlight_overlay() -> void:
	var overlay = _highlight_overlay
	_highlight_overlay = null
	if overlay == null or not is_instance_valid(overlay):
		return
	# Never remove a parented sibling synchronously: _exit_tree runs while the
	# parent may be busy tearing down its children.
	if overlay.get_parent() == null:
		overlay.free()
	else:
		overlay.queue_free()


func _on_mouse_entered() -> void:
	_mouse_hovered = true
	refresh_highlight()
	refresh_alt_text_popup()
	hover_changed.emit(definition.name, true)


func _on_mouse_exited() -> void:
	_mouse_hovered = false
	refresh_highlight()
	refresh_alt_text_popup()
	hover_changed.emit(definition.name, false)


func _stop_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
