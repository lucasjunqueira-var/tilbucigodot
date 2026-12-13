# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciShapeDisplay
extends Control
## Draws the TilBuci "shape" asset types inside the instance rect.
##
## Geometry mirrors display/ShapeImage.hx: the editor draws every shape in a
## fixed 256x256 space (hard-coded vertices per type), rotates it by the asset
## "rotation" and fits the resulting bounds into the instance rect. Keeping the
## same coordinates makes heptagons/decagons/triangles match the reference
## player instead of being approximated by regular polygons.

## Coordinate space used by the TilBuci editor for shape vertices.
const BASE := 256.0

var shape_type: String = "square"
var fill_color: Color = Color.WHITE
var fill_alpha: float = 1.0
var border_width: float = 0.0
var border_color: Color = Color.WHITE
var border_alpha: float = 1.0
## Rotation in radians, from the asset JSON "rotation" field (degrees).
var extra_rotation: float = 0.0

## Base-space vertices after rotation (empty for circle/square).
var _points := PackedVector2Array()
var _bounds := Rect2()
var _circle_radius := BASE * 0.5
var _square_rect := Rect2(Vector2.ZERO, Vector2(BASE, BASE))
var _stroke_width := 0.0
var _stroke_color := Color.WHITE
var _body_color := Color.WHITE


func setup(data: Dictionary) -> void:
	shape_type = TilBuciUtil.to_string_safe(data.get("type", "square"), "square")
	fill_color = TilBuciUtil.parse_color(data.get("color", "0xFFFFFF"), Color.WHITE)
	fill_alpha = clampf(TilBuciUtil.to_float(data.get("alpha", 1.0), 1.0), 0.0, 1.0)
	border_width = maxf(0.0, TilBuciUtil.to_float(data.get("border", 0.0), 0.0))
	border_color = TilBuciUtil.parse_color(data.get("bdcolor", "0xFFFFFF"), Color.WHITE)
	border_alpha = clampf(TilBuciUtil.to_float(data.get("bdalpha", 1.0), 1.0), 0.0, 1.0)
	extra_rotation = deg_to_rad(TilBuciUtil.to_float(data.get("rotation", 0.0), 0.0))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rebuild()
	queue_redraw()


## Base-space vertices (256x256 space, rotated), as drawn. Circle and square
## return an empty array: their geometry lives in `circle_radius`/`square_rect`.
func polygon_points() -> PackedVector2Array:
	return _points


func shape_bounds() -> Rect2:
	return _bounds


func circle_radius() -> float:
	return _circle_radius


func square_rect() -> Rect2:
	return _square_rect


## Haxe ShapeImage.load(): border 0 still strokes with 0.2 in the fill color,
## which is also the value used for the vertex offsets (b / 2).
func _stroke_border() -> float:
	return border_width if border_width > 0.0 else 0.2


func _rebuild() -> void:
	var b := _stroke_border()
	_body_color = Color(fill_color.r, fill_color.g, fill_color.b, fill_color.a * fill_alpha)
	if border_width > 0.0:
		_stroke_color = Color(border_color.r, border_color.g, border_color.b,
			border_color.a * border_alpha)
	else:
		_stroke_color = _body_color
	_stroke_width = b
	_circle_radius = BASE * 0.5 - 2.0 * b
	_square_rect = Rect2(Vector2(b, b) * 0.5, Vector2(BASE - 2.0 * b, BASE - 2.0 * b))
	_points = _base_points(b)
	if not is_zero_approx(extra_rotation):
		var center := Vector2(BASE, BASE) * 0.5
		for index in _points.size():
			_points[index] = center + (_points[index] - center).rotated(extra_rotation)
	_bounds = _compute_bounds()


func _base_points(b: float) -> PackedVector2Array:
	var half := b * 0.5
	match shape_type:
		"triangle":
			return PackedVector2Array([
				Vector2(128.0, 0.0),
				Vector2(BASE - half, 220.0),
				Vector2(half, 220.0),
			])
		"isoscelestriangle":
			return PackedVector2Array([
				Vector2(128.0, half),
				Vector2(BASE - half, BASE - half),
				Vector2(half, BASE - half),
			])
		"righttriangle":
			return PackedVector2Array([
				Vector2(half, half),
				Vector2(BASE - half, BASE - half),
				Vector2(half, BASE - half),
			])
		"pentagon":
			return PackedVector2Array([
				Vector2(128.0, half),
				Vector2(BASE - half, 98.0),
				Vector2(206.0, BASE - half),
				Vector2(50.0, BASE - half),
				Vector2(half, 98.0),
			])
		"hexagon":
			return PackedVector2Array([
				Vector2(65.0, 0.0),
				Vector2(191.0, 0.0),
				Vector2(BASE - half, 108.0),
				Vector2(191.0, 216.0),
				Vector2(65.0, 216.0),
				Vector2(half, 108.0),
			])
		"heptagon":
			return PackedVector2Array([
				Vector2(128.0, 3.0),
				Vector2(228.0, 54.0),
				Vector2(BASE - half, 165.0),
				Vector2(183.0, 253.0),
				Vector2(73.0, 253.0),
				Vector2(half, 165.0),
				Vector2(28.0, 54.0),
			])
		"octagon":
			return PackedVector2Array([
				Vector2(75.0, half),
				Vector2(181.0, half),
				Vector2(BASE - half, 75.0),
				Vector2(BASE - half, 181.0),
				Vector2(181.0, BASE - half),
				Vector2(75.0, BASE - half),
				Vector2(half, 181.0),
				Vector2(half, 75.0),
			])
		"eneagon":
			return PackedVector2Array([
				Vector2(128.0, 3.0),
				Vector2(210.0, 34.0),
				Vector2(BASE - half, 110.0),
				Vector2(239.0, 196.0),
				Vector2(173.0, 253.0),
				Vector2(83.0, 253.0),
				Vector2(17.0, 196.0),
				Vector2(half, 110.0),
				Vector2(46.0, 34.0),
			])
		"decagon":
			return PackedVector2Array([
				Vector2(87.0, 6.0),
				Vector2(169.0, 6.0),
				Vector2(231.0, 53.0),
				Vector2(BASE - half, 128.0),
				Vector2(231.0, 203.0),
				Vector2(169.0, 250.0),
				Vector2(87.0, 250.0),
				Vector2(25.0, 203.0),
				Vector2(half, 128.0),
				Vector2(25.0, 53.0),
			])
	return PackedVector2Array()


## Bounds of what is drawn, including half of the stroke (OpenFL getBounds).
func _compute_bounds() -> Rect2:
	var rect: Rect2
	if shape_type == "circle":
		var radius := Vector2(_circle_radius, _circle_radius)
		rect = Rect2(Vector2(BASE, BASE) * 0.5 - radius, radius * 2.0)
	elif shape_type == "square":
		rect = _square_rect
	elif not _points.is_empty():
		rect = Rect2(_points[0], Vector2.ZERO)
		for point in _points:
			rect = rect.expand(point)
	else:
		rect = Rect2(Vector2.ZERO, Vector2(BASE, BASE))
	return rect.grow(_stroke_width * 0.5)


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0 or _bounds.size.x <= 0.0 or _bounds.size.y <= 0.0:
		return
	var scale := Vector2(size.x / _bounds.size.x, size.y / _bounds.size.y)
	# Draw in the editor's 256 space and fit the (possibly rotated) bounds into
	# the control, exactly like the OpenFL shape + bounds translation.
	draw_set_transform(-_bounds.position * scale, 0.0, scale)
	if shape_type == "circle":
		draw_circle(Vector2(BASE, BASE) * 0.5, _circle_radius, _body_color)
		if _stroke_width > 0.0:
			draw_arc(Vector2(BASE, BASE) * 0.5, _circle_radius, 0.0, TAU, 64,
				_stroke_color, _stroke_width, true)
		return
	if shape_type == "square":
		draw_rect(_square_rect, _body_color, true)
		if _stroke_width > 0.0:
			draw_rect(_square_rect, _stroke_color, false, _stroke_width)
		return
	if _points.is_empty():
		return
	draw_colored_polygon(_points, _body_color)
	if _stroke_width > 0.0:
		var closed := _points.duplicate()
		closed.append(_points[0])
		draw_polyline(closed, _stroke_color, _stroke_width, true)
