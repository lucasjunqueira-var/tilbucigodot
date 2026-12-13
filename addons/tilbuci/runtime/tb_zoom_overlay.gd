# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciZoomOverlay
extends Control
## "instance.zoom" display, mirroring the Haxe contraption
## (Contraptions.zoomInstance/onZoomPic/onZoomVideo).
##
## A 50% black curtain covers the whole stage and the instance media is drawn
## on top of it, scaled to fit the stage minus a 10 px margin and centered.
## The Haxe player listens for the click on the picture/video itself, so the
## curtain swallows clicks and only a click over the media closes the zoom.

signal close_requested

## Margin (px) kept around the media, like the Haxe "aWidth - 10" maths.
const MARGIN := 10.0
## Curtain colour and alpha used by the Haxe beginFill(0, 0.5).
const CURTAIN := Color(0.0, 0.0, 0.0, 0.5)

var _curtain: ColorRect
## Sized to the media; receives the click that closes the zoom.
var _holder: Control
var _media: Control
var _video: VideoStreamPlayer
## Intrinsic media size (Haxe PictureImage.oWidth/oHeight). Kept at zero while
## a video stream did not produce a frame yet.
var _native_size: Vector2 = Vector2.ZERO
var _stage_size: Vector2 = Vector2.ZERO
var _instance_name: String = ""
var _kind: String = ""


func _ready() -> void:
	_ensure_nodes()


## Godot only exposes the native video size once the player produced a frame,
## so the fit is corrected on the first frames (the Haxe player reads it from
## the media metadata).
func _process(_delta: float) -> void:
	if _native_size.x > 0.0 and _native_size.y > 0.0:
		set_process(false)
		return
	if _video == null or not is_instance_valid(_video):
		set_process(false)
		return
	if not _video.has_method("get_video_texture"):
		set_process(false)
		return
	var texture: Texture2D = _video.get_video_texture()
	if texture == null:
		return
	var video_size := texture.get_size()
	if video_size.x <= 0.0 or video_size.y <= 0.0:
		return
	_native_size = video_size
	_fit_media()
	set_process(false)


## Shows the current media of an instance. Only picture and video payloads are
## supported (the Haxe player returns false for every other type) and any
## previous media is unloaded first.
func open(instance_node: TilBuciInstanceNode, stage_size: Vector2) -> bool:
	_ensure_nodes()
	clear_media()
	if instance_node == null or instance_node.asset == null:
		return false
	_instance_name = instance_node.definition.name if instance_node.definition != null else ""
	_kind = instance_node.asset.type
	set_stage_size(stage_size)
	match _kind:
		"picture":
			var texture := instance_node.current_texture()
			if texture == null:
				_reset_state()
				return false
			var picture := TextureRect.new()
			picture.name = "ZoomPicture"
			picture.texture = texture
			picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			picture.stretch_mode = TextureRect.STRETCH_SCALE
			picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_media = picture
			_native_size = texture.get_size()
		"video":
			var stream := instance_node.current_video_stream()
			if stream == null:
				_reset_state()
				return false
			_video = VideoStreamPlayer.new()
			_video.name = "ZoomVideo"
			_video.stream = stream
			# Haxe onZoomVideoEnd() seeks back to 0 and plays again.
			_video.loop = true
			_video.autoplay = true
			_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_media = _video
			# Fallback ratio until the first frame arrives.
			_native_size = instance_node.size
		_:
			_reset_state()
			return false
	_holder.add_child(_media)
	_holder.mouse_filter = Control.MOUSE_FILTER_STOP
	visible = true
	_fit_media()
	set_process(_video != null and not (_native_size.x > 0.0 and _native_size.y > 0.0))
	return true


## Unloads the media and hides the overlay (the movie play state is not
## touched: the surface decides whether to resume, like the Haxe player).
func clear_media() -> void:
	set_process(false)
	if _video != null and is_instance_valid(_video):
		_video.stop()
	if _media != null and is_instance_valid(_media):
		_media.queue_free()
	_video = null
	_media = null
	_native_size = Vector2.ZERO
	_reset_state()
	if _holder != null:
		_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_holder.size = Vector2.ZERO
		_holder.position = Vector2.ZERO


## Stage size used to fit the media; called by the surface on layout changes.
func set_stage_size(value: Vector2) -> void:
	if value.x <= 0.0 or value.y <= 0.0:
		return
	_stage_size = value
	_fit_media()


func is_open() -> bool:
	return visible and _media != null and is_instance_valid(_media)


func instance_name() -> String:
	return _instance_name


func media_kind() -> String:
	return _kind


## Native media size (0 until a zoomed video produced a frame).
func native_size() -> Vector2:
	return _native_size


func stage_size() -> Vector2:
	return _stage_size


func media_size() -> Vector2:
	if not is_open():
		return Vector2.ZERO
	return _holder.size


func media_rect() -> Rect2:
	if not is_open():
		return Rect2()
	return Rect2(_holder.position, _holder.size)


func media_content() -> Control:
	return _media


func curtain_color() -> Color:
	return CURTAIN if _curtain == null else _curtain.color


func _ensure_nodes() -> void:
	if _curtain != null and is_instance_valid(_curtain):
		return
	mouse_filter = Control.MOUSE_FILTER_STOP
	_curtain = ColorRect.new()
	_curtain.name = "Curtain"
	_curtain.color = CURTAIN
	# The curtain swallows clicks: only the media closes the zoom.
	_curtain.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_curtain)
	_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_holder = Control.new()
	_holder.name = "ZoomMedia"
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.clip_contents = true
	add_child(_holder)
	_holder.gui_input.connect(_on_media_gui_input)


## Haxe maths: width = aWidth - 10, height from the media ratio; when the
## height overflows, aHeight - 10 becomes the limit and the width follows.
func _fit_media() -> void:
	if _media == null or not is_instance_valid(_media):
		return
	var stage := _stage_size
	if stage.x <= 0.0 or stage.y <= 0.0:
		stage = size
	if stage.x <= 0.0 or stage.y <= 0.0:
		return
	var bounds := Vector2(maxf(1.0, stage.x - MARGIN), maxf(1.0, stage.y - MARGIN))
	var native := _native_size
	if native.x <= 0.0 or native.y <= 0.0:
		native = Vector2(1.0, 1.0)
	var factor := minf(bounds.x / native.x, bounds.y / native.y)
	var media_size := Vector2(maxf(1.0, native.x * factor), maxf(1.0, native.y * factor))
	# The holder is both the clickable area and the clipping box (a video may
	# report its final ratio a few frames later).
	_holder.size = media_size
	_holder.position = ((stage - media_size) * 0.5).floor()
	_media.size = media_size
	_media.position = Vector2.ZERO


func _on_media_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var button := event as InputEventMouseButton
	if button.button_index != MOUSE_BUTTON_LEFT or not button.pressed:
		return
	accept_event()
	close_requested.emit()


func _reset_state() -> void:
	_instance_name = ""
	_kind = ""
	visible = false
