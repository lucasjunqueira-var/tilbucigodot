# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciTarget
extends Control
## On-screen target used for keyboard/gamepad navigation (target.* actions).
##
## The control covers the whole stage and draws the crosshair at a logical
## position, so it stays in screen space like the Haxe player target (which
## lives outside the scene holder and is not affected by scene zoom/pan).

const RING_RADIUS := 22.0
const INNER_RADIUS := 7.0
const LINE_LENGTH := 32.0
const LINE_WIDTH := 2.0

## Position in movie logical coordinates (the movie screen size).
var logical_position: Vector2 = Vector2.ZERO
var active: bool = false
## Custom graphic loaded from contraptions.json targets (target.set).
var custom_texture: Texture2D = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func set_active(value: bool) -> void:
	active = value
	visible = value
	queue_redraw()


func is_active() -> bool:
	return active


func set_logical_position(value: Vector2) -> void:
	if logical_position == value:
		return
	logical_position = value
	queue_redraw()


func set_custom_texture(texture: Texture2D) -> void:
	custom_texture = texture
	queue_redraw()


func has_custom_texture() -> bool:
	return custom_texture != null


## Size of the graphic drawn around the logical position. The target sprite is
## centered on its position, like Target.hx (offset by half its size); the
## default crosshair spans LINE_LENGTH on each side.
func graphic_size() -> Vector2:
	if custom_texture != null:
		return Vector2(custom_texture.get_size())
	return Vector2(LINE_LENGTH * 2.0, LINE_LENGTH * 2.0)


func _draw() -> void:
	if not active:
		return
	var center := logical_position
	if custom_texture != null:
		var texture_size := Vector2(custom_texture.get_size())
		draw_texture(custom_texture, center - texture_size * 0.5)
		return
	var light := Color(1.0, 1.0, 1.0, 0.95)
	var dark := Color(0.0, 0.0, 0.0, 0.8)
	draw_arc(center, RING_RADIUS + 1.0, 0.0, TAU, 48, dark, LINE_WIDTH + 2.0)
	draw_arc(center, RING_RADIUS, 0.0, TAU, 48, light, LINE_WIDTH)
	draw_circle(center, INNER_RADIUS + 1.0, dark)
	draw_circle(center, INNER_RADIUS, light)
	draw_line(center - Vector2(LINE_LENGTH, 0.0), center - Vector2(RING_RADIUS, 0.0),
			light, LINE_WIDTH)
	draw_line(center + Vector2(RING_RADIUS, 0.0), center + Vector2(LINE_LENGTH, 0.0),
			light, LINE_WIDTH)
	draw_line(center - Vector2(0.0, LINE_LENGTH), center - Vector2(0.0, RING_RADIUS),
			light, LINE_WIDTH)
	draw_line(center + Vector2(0.0, RING_RADIUS), center + Vector2(0.0, LINE_LENGTH),
			light, LINE_WIDTH)
