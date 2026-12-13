# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciSurface3D
extends Node3D
## Optional 3D wrapper for TilBuciSurface.
##
## The surface keeps its 2D behavior inside a SubViewport; this node shows that
## viewport on a QuadMesh, so the quad can be rotated/scaled in X/Y/Z like any
## Node3D. Input is no longer automatic: pointer events are mapped from the 3D
## hit point to viewport coordinates and pushed into the SubViewport.

signal movie_loaded(movie_id: String)
signal load_failed(reason: String)
## Emitted when an action from run() is refused by the Godot profile.
signal action_failed(action_name: String, reason: String)
## Emitted for every system.calljs forwarded by the wrapped surface.
signal external_called(callback_name: String, args: Array)

@export var movie_id: String = ""
@export var zip_path: String = ""
## Tries ../exemplos/<movie_id>.zip when the repository has no movie yet.
@export var auto_import_from_exemplos: bool = true
## Quad width/height in meters; height is adjusted to the movie aspect.
@export var quad_size: Vector2 = Vector2(1.92, 1.08)
@export var render_size: Vector2i = Vector2i(1920, 1080)
@export var auto_size_from_movie: bool = true
@export var transparent_background: bool = false
@export var invert_y: bool = true
## always, when_visible or once.
@export_enum("always", "when_visible", "once") var update_mode: String = "always"
## area3d uses Area3D.input_event; raycast checks the quad manually; none
## disables pointer input (keyboard/gamepad are still forwarded).
@export_enum("area3d", "raycast", "none") var input_mode: String = "area3d"

var surface: TilBuciSurface
var _viewport: SubViewport
var _mesh_instance: MeshInstance3D
var _quad: QuadMesh
var _area: Area3D
var _last_pointer: Vector2 = Vector2.ZERO


func _ready() -> void:
	_build_nodes()
	surface.movie_loaded.connect(_on_movie_loaded)
	surface.load_failed.connect(_on_load_failed)
	surface.action_failed.connect(_on_action_failed)
	surface.external_called.connect(_on_external_call)
	if not zip_path.is_empty():
		surface.load_zip(zip_path)
	elif not movie_id.is_empty():
		if not surface.load_movie_id(movie_id):
			_try_import_example()


func _unhandled_input(event: InputEvent) -> void:
	# Keyboard and gamepad are forwarded so the surface handles them exactly
	# like in the 2D mode.
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_viewport.push_input(event, true)
		return
	if input_mode != "raycast":
		return
	if not (event is InputEventMouseButton or event is InputEventMouseMotion):
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var from := camera.project_ray_origin(event.position)
	var to := from + camera.project_ray_normal(event.position) * 1000.0
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	if _forward_pointer(event, map_hit_to_viewport(hit["position"])):
		get_viewport().set_input_as_handled()


## --- public API -------------------------------------------------------------

func load_movie_id(id: String) -> bool:
	return surface.load_movie_id(id)


## Runs a TilBuci action list on the wrapped surface. Accepts the same values
## as TilBuciSurface.run(): a JSON string, an Array of actions or a single
## action Dictionary.
func run(script_value) -> bool:
	if surface == null:
		return false
	return surface.run(script_value)


## Host callbacks reached by movies through system.calljs.
func register_host_call(callback_name: String, callback: Callable) -> bool:
	if surface == null:
		return false
	return surface.register_host_call(callback_name, callback)


func unregister_host_call(callback_name: String) -> void:
	if surface != null:
		surface.unregister_host_call(callback_name)


func has_host_call(callback_name: String) -> bool:
	return surface != null and surface.has_host_call(callback_name)


## Movie variable access, mirroring the functions the Haxe player exposes to
## the host page (tilbuci_get*/tilbuci_set*).
func tilbuci_getstring(variable_name: String) -> String:
	return surface.tilbuci_getstring(variable_name) if surface != null else ""


func tilbuci_getfloat(variable_name: String) -> float:
	return surface.tilbuci_getfloat(variable_name) if surface != null else 0.0


func tilbuci_getint(variable_name: String) -> int:
	return surface.tilbuci_getint(variable_name) if surface != null else 0


func tilbuci_getbool(variable_name: String) -> bool:
	return surface.tilbuci_getbool(variable_name) if surface != null else false


func tilbuci_setstring(variable_name: String, value: String) -> void:
	if surface != null:
		surface.tilbuci_setstring(variable_name, value)


func tilbuci_setfloat(variable_name: String, value) -> void:
	if surface != null:
		surface.tilbuci_setfloat(variable_name, value)


func tilbuci_setint(variable_name: String, value) -> void:
	if surface != null:
		surface.tilbuci_setint(variable_name, value)


func tilbuci_setbool(variable_name: String, value) -> void:
	if surface != null:
		surface.tilbuci_setbool(variable_name, value)


## Current movie/scene information, forwarded from the wrapped surface:
## [movie title, movie id, scene title, scene id, current keyframe].
func tilbuci_getinfo() -> PackedStringArray:
	if surface == null:
		return PackedStringArray(["", "", "", "", "0"])
	return surface.tilbuci_getinfo()


## Loads a movie by id (when available) and a scene of the current movie.
func tilbuci_setmovie(movie_id: String) -> bool:
	if surface == null:
		return false
	return surface.tilbuci_setmovie(movie_id)


func tilbuci_setscene(scene_id: String) -> bool:
	if surface == null:
		return false
	return surface.tilbuci_setscene(scene_id)


func load_zip(path: String) -> bool:
	return surface.load_zip(path)


func set_launch_params(params: Dictionary) -> void:
	surface.set_launch_params(params)


func render_resolution() -> Vector2i:
	return _viewport.size if _viewport != null else render_size


## Maps a global 3D hit point to viewport coordinates. Returns (-1, -1) when
## the point is outside the quad.
func map_hit_to_viewport(hit_global: Vector3) -> Vector2:
	var local := to_local(hit_global)
	var u := local.x / quad_size.x + 0.5
	var v := (0.5 - local.y / quad_size.y) if invert_y else (local.y / quad_size.y + 0.5)
	# Small tolerance so exact corners are not rejected by float rounding.
	var epsilon := 0.0001
	if u < -epsilon or u > 1.0 + epsilon or v < -epsilon or v > 1.0 + epsilon:
		return Vector2(-1.0, -1.0)
	u = clampf(u, 0.0, 1.0)
	v = clampf(v, 0.0, 1.0)
	return Vector2(u * float(_viewport.size.x), v * float(_viewport.size.y))


## Simulates a click at a global 3D point (useful for tests and touch-free
## kiosks). Returns false when the point is outside the quad.
func push_pointer_at(hit_global: Vector3, pressed: bool,
		button_index: int = MOUSE_BUTTON_LEFT) -> bool:
	var position := map_hit_to_viewport(hit_global)
	if position.x < 0.0:
		return false
	var event := InputEventMouseButton.new()
	event.button_index = button_index
	event.pressed = pressed
	event.position = position
	event.global_position = position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	_viewport.push_input(event, true)
	return true


## --- internals --------------------------------------------------------------

func _build_nodes() -> void:
	_viewport = SubViewport.new()
	_viewport.name = "MovieViewport"
	_viewport.size = render_size
	_viewport.transparent_bg = transparent_background
	_viewport.render_target_update_mode = _update_mode()
	add_child(_viewport)

	surface = TilBuciSurface.new()
	surface.name = "Surface"
	_viewport.add_child(surface)
	# Top-left anchors + explicit size avoid the "opposite anchors override
	# size" warning; the wrapper keeps the size in sync with the viewport.
	surface.set_anchors_preset(Control.PRESET_TOP_LEFT)
	surface.position = Vector2.ZERO
	surface.size = Vector2(render_size)

	_quad = QuadMesh.new()
	# QuadMesh.size is Vector2 (width, height) in Godot 4.
	_quad.size = Vector2(quad_size.x, quad_size.y)
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "Screen"
	_mesh_instance.mesh = _quad
	_mesh_instance.material_override = _build_material()
	add_child(_mesh_instance)

	_area = Area3D.new()
	_area.name = "PointerArea"
	_area.collision_layer = 1
	_area.collision_mask = 0
	_area.input_ray_pickable = input_mode == "area3d"
	_area.input_event.connect(_on_area_input)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(quad_size.x, quad_size.y, 0.02)
	shape.shape = box
	_area.add_child(shape)
	add_child(_area)


func _build_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# SubViewport.get_texture() returns a ViewportTexture already bound to the
	# viewport render target. Creating a ViewportTexture and setting
	# `viewport_path` from script only resolves the path when the resource is
	# instantiated from a scene; doing it manually leaves the texture unbound
	# and the GPU samples Godot's magenta placeholder instead of the movie.
	material.albedo_texture = _viewport.get_texture()
	if transparent_background:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


func _update_mode() -> SubViewport.UpdateMode:
	match update_mode:
		"once":
			return SubViewport.UPDATE_ONCE
		"when_visible":
			return SubViewport.UPDATE_WHEN_VISIBLE
		_:
			return SubViewport.UPDATE_ALWAYS


func _try_import_example() -> void:
	var path := ProjectSettings.globalize_path("res://").path_join(
			"../exemplos/%s.zip" % movie_id).simplify_path()
	if not FileAccess.file_exists(path):
		push_error("TilBuciSurface3D: ZIP not found at " + path)
		return
	if not surface.load_zip(path):
		push_error("TilBuciSurface3D: failed to import " + path)


func _on_movie_loaded(id: String) -> void:
	if auto_size_from_movie:
		var logical := surface.logical_size()
		_viewport.size = logical
		surface.size = Vector2(logical)
		quad_size.y = quad_size.x * float(logical.y) / float(logical.x)
		_apply_quad_size()
	movie_loaded.emit(id)


func _on_load_failed(reason: String) -> void:
	load_failed.emit(reason)


func _on_action_failed(action_name: String, reason: String) -> void:
	action_failed.emit(action_name, reason)


func _on_external_call(callback_name: String, args: Array) -> void:
	external_called.emit(callback_name, args)


func _apply_quad_size() -> void:
	if _quad != null:
		_quad.size = Vector2(quad_size.x, quad_size.y)
	if _area != null:
		var collision := _area.get_child(0) as CollisionShape3D
		if collision != null and collision.shape is BoxShape3D:
			(collision.shape as BoxShape3D).size = Vector3(quad_size.x, quad_size.y, 0.02)


func _on_area_input(_camera: Node, event: InputEvent, event_position: Vector3,
		_normal: Vector3, _shape_idx: int) -> void:
	if input_mode != "area3d":
		return
	if not (event is InputEventMouseButton or event is InputEventMouseMotion):
		return
	_forward_pointer(event, map_hit_to_viewport(event_position))


func _forward_pointer(event: InputEvent, position: Vector2) -> bool:
	if position.x < 0.0:
		return false
	var forwarded: InputEvent = null
	if event is InputEventMouseButton:
		var source := event as InputEventMouseButton
		var button := InputEventMouseButton.new()
		button.button_index = source.button_index
		button.pressed = source.pressed
		button.button_mask = source.button_mask
		button.position = position
		button.global_position = position
		button.double_click = source.double_click
		button.factor = source.factor
		forwarded = button
		_last_pointer = position
	elif event is InputEventMouseMotion:
		var source := event as InputEventMouseMotion
		var motion := InputEventMouseMotion.new()
		motion.position = position
		motion.global_position = position
		motion.button_mask = source.button_mask
		motion.relative = position - _last_pointer
		forwarded = motion
		_last_pointer = position
	if forwarded == null:
		return false
	_viewport.push_input(forwarded, true)
	return true
