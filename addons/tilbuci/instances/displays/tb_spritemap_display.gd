# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciSpritemapDisplay
extends TextureRect
## Strip animation used by the TilBuci "spritemap" assets.
##
## The source image holds "frames" columns; "frtime" is the delay between
## frames in milliseconds.

var frames: int = 1
var frame_time_ms: int = 100
var current_frame: int = 0
var playing: bool = false

var _atlas: AtlasTexture
var _frame_size: Vector2 = Vector2.ZERO
var _elapsed_ms: float = 0.0


func setup(source: Texture2D, frame_count: int, frame_time: int) -> bool:
	if source == null:
		return false
	frames = maxi(1, frame_count)
	frame_time_ms = maxi(1, frame_time)
	_frame_size = Vector2(source.get_width() / float(frames), source.get_height())
	_atlas = AtlasTexture.new()
	_atlas.atlas = source
	_atlas.filter_clip = true
	# The parameter used to be named "texture", shadowing the TextureRect
	# property, so the strip was never assigned and spritemaps stayed invisible.
	texture = _atlas
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	set_frame(0)
	return true


func _process(delta: float) -> void:
	if not playing:
		set_process(false)
		return
	if frames <= 1:
		return
	_elapsed_ms += delta * 1000.0
	if _elapsed_ms >= float(frame_time_ms):
		_elapsed_ms = fmod(_elapsed_ms, float(frame_time_ms))
		set_frame((current_frame + 1) % frames)


func set_frame(index: int) -> void:
	if _atlas == null:
		return
	current_frame = clampi(index, 0, frames - 1)
	_atlas.region = Rect2(
		Vector2(_frame_size.x * float(current_frame), 0.0),
		_frame_size
	)
	queue_redraw()


func play() -> void:
	playing = true
	set_process(true)


func pause() -> void:
	playing = false
	set_process(false)


func stop() -> void:
	playing = false
	set_process(false)
	_elapsed_ms = 0.0
	set_frame(0)


func frame_count() -> int:
	return frames
