# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

extends Control
## Glow drawn around one highlighted instance (movie.json "highlight").
##
## The Haxe player applies GlowFilter(highlight, 1, 4, 4, 255, 1, true) to the
## hovered instance. Godot has no per-item filter, so this sibling control
## follows the instance rectangle and paints a soft halo outside it. It is
## never clipped (control clip_contents is false by default) and ignores the
## mouse, so it does not change picking.

const GLOW_RADIUS := 8.0
const GLOW_LAYERS := 6
const OUTLINE_WIDTH := 2.0

## Instance owning the glow (TilBuciInstanceNode). The overlay frees itself
## when the instance leaves the highlight or is destroyed.
var target_node: Control
var color: Color = Color(1.0, 1.0, 1.0, 1.0)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func _process(_delta: float) -> void:
	if not is_instance_valid(target_node) \
			or not target_node.is_highlighted() or not target_node.visible:
		queue_free()
		return
	if not position.is_equal_approx(target_node.position):
		position = target_node.position
	if not size.is_equal_approx(target_node.size):
		size = target_node.size
	if not is_equal_approx(rotation_degrees, target_node.rotation_degrees):
		rotation_degrees = target_node.rotation_degrees
	if z_index != target_node.z_index:
		z_index = target_node.z_index
	queue_redraw()


func sync_with(node: Control) -> void:
	if node == null:
		return
	target_node = node
	position = node.position
	size = node.size
	rotation_degrees = node.rotation_degrees
	z_index = node.z_index
	queue_redraw()


func _draw() -> void:
	if target_node == null or not is_instance_valid(target_node):
		return
	var alpha := color.a * clampf(target_node.modulate.a, 0.0, 1.0)
	if alpha <= 0.0:
		return
	var rect := Rect2(Vector2.ZERO, size)
	for layer in range(GLOW_LAYERS):
		var step := float(layer + 1) / float(GLOW_LAYERS)
		var grow := GLOW_RADIUS * step
		var fade := pow(1.0 - step * 0.85, 1.6)
		draw_rect(rect.grow(grow), Color(color.r, color.g, color.b, alpha * fade),
			false, OUTLINE_WIDTH)
	draw_rect(rect.grow(1.0), Color(color.r, color.g, color.b, alpha * 0.9),
		false, 1.5)
