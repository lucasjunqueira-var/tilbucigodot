# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciInstanceFactory
extends RefCounted
## Builds the Godot Control that renders one TilBuci asset.

const FOLDER_BY_TYPE := {
	"picture": "picture",
	"spritemap": "spritemap",
	"video": "video",
	"audio": "audio",
	"html": "html",
}

## Always use the "@1" variant of the media files.
const ASSET_VARIANT := 1


static func build(definition: TilBuciInstanceDef, asset: TilBuciAsset, movie: TilBuciMovie,
		layout: TilBuciLayout, resolver: Callable = Callable(),
		text_parser: Callable = Callable()) -> Control:
	if asset == null:
		return placeholder("missing asset")
	var type := asset.type
	match type:
		"picture":
			return _build_picture(asset, movie, resolver)
		"spritemap":
			return _build_spritemap(asset, movie, resolver)
		"video":
			return _build_video(definition, asset, movie, resolver)
		"audio":
			return _build_audio(definition, asset, movie, layout, resolver)
		"text":
			return _build_text(asset, layout, false, movie, text_parser)
		"paragraph":
			return _build_text(asset, layout, true, movie, text_parser)
		"shape":
			return _build_shape(asset)
		"html":
			# Embedded HTML has no webview in the Godot host: the instance is
			# ignored (no payload, no placeholder box), like media/embed files.
			TilBuciLog.info("instances", "HTML asset ignnored by the profile", {"asset": asset.id})
			return null
		_:
			TilBuciLog.error("instances", "Unknown asset type", {"type": type, "asset": asset.id})
			return placeholder("unknown type: %s" % type)


## Visual placeholder for a media refused by the Godot profile.
static func placeholder(message: String) -> Control:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.03, 0.03, 0.9)
	style.border_width_left = 6
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.95, 0.3, 0.3)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.text = message
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.9))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(label)
	return panel


static func media_path(movie: TilBuciMovie, asset: TilBuciAsset, variant: int = ASSET_VARIANT,
		resolver: Callable = Callable()) -> String:
	var folder: String = FOLDER_BY_TYPE.get(asset.type, "")
	var relative := asset.media_path(variant)
	if folder.is_empty():
		return ""
	var path := movie.media_dir().path_join(folder).path_join(relative)
	if resolver.is_valid():
		var resolved = resolver.call(path)
		if resolved is String and not String(resolved).is_empty():
			return String(resolved)
	return path


static func _build_picture(asset: TilBuciAsset, movie: TilBuciMovie,
		resolver: Callable) -> Control:
	var path := media_path(movie, asset, ASSET_VARIANT, resolver)
	var texture := TilBuciMediaLoader.load_texture(path)
	if texture == null:
		return placeholder("image unavailable")
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


static func _build_spritemap(asset: TilBuciAsset, movie: TilBuciMovie,
		resolver: Callable) -> Control:
	var path := media_path(movie, asset, ASSET_VARIANT, resolver)
	var texture := TilBuciMediaLoader.load_texture(path)
	if texture == null:
		return placeholder("spritemap unavailable")
	var display := TilBuciSpritemapDisplay.new()
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not display.setup(texture, asset.frames, asset.frame_time):
		return placeholder("invalid spritemap")
	display.play()
	return display


static func _build_video(definition: TilBuciInstanceDef, asset: TilBuciAsset,
		movie: TilBuciMovie, resolver: Callable) -> Control:
	var path := media_path(movie, asset, ASSET_VARIANT, resolver)
	var stream := TilBuciMediaLoader.load_video(path)
	if stream == null:
		return placeholder("video not supported (%s)" % path.get_extension())
	var player := VideoStreamPlayer.new()
	player.stream = stream
	player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Looping is decided by the instance node from the asset "action": in the
	# TilBuci editor an empty action means "loop" (Haxe TilBuciImage.onEnd()
	# restarts the video for every action except next/previous/stop). Keeping
	# player.loop false lets the node see the end of the stream and apply the
	# action (including "next"/"previous"/"stop" and custom scripts).
	player.loop = false
	# Same rule as the audio payload: the keyframe "play" flag decides whether
	# the video starts as soon as it enters the tree. Without autoplay the
	# VideoStreamPlayer would stay on its first (empty) frame forever.
	player.autoplay = definition.play
	if player.has_method("set_expand"):
		player.set("expand", true)
	return player


static func _build_audio(definition: TilBuciInstanceDef, asset: TilBuciAsset,
		movie: TilBuciMovie, layout: TilBuciLayout, resolver: Callable) -> Control:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var path := media_path(movie, asset, ASSET_VARIANT, resolver)
	var stream := TilBuciMediaLoader.load_audio(path)
	if stream == null:
		return placeholder("audio unavailable")
	var player := AudioStreamPlayer.new()
	player.name = "AudioStreamPlayer"
	player.stream = stream
	player.volume_db = linear_to_db(clampf(layout.volume, 0.0001, 1.0))
	# The payload is parented after build(); autoplay starts it when it enters
	# the tree instead of failing with "not inside the scene tree".
	player.autoplay = definition.play
	if asset.action.strip_edges().to_lower() == "loop" and stream is AudioStreamWAV:
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
	elif asset.action.strip_edges().to_lower() == "loop" and stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif asset.action.strip_edges().to_lower() == "loop" and stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	holder.add_child(player)
	return holder


static func _build_text(asset: TilBuciAsset, layout: TilBuciLayout, rich: bool,
		movie: TilBuciMovie, text_parser: Callable = Callable()) -> Control:
	var content := asset.content_for(ASSET_VARIANT)
	if text_parser.is_valid():
		# Haxe ParagraphImage.setText()/load() call parser.parseString(), so
		# replace.setstring markers (e.g. [NAME]) are substituted when the text
		# is displayed, not stored in the asset.
		content = String(text_parser.call(content))
	if rich:
		var rich_text := RichTextLabel.new()
		rich_text.bbcode_enabled = false
		rich_text.fit_content = false
		rich_text.scroll_active = true
		# TilBuci renders paragraphs as HTML, so the text wraps inside the
		# instance box instead of overflowing on a single line.
		rich_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rich_text.text = content
		rich_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hide_scrollbar(rich_text)
		apply_text_style(rich_text, layout, movie)
		return rich_text
	var label := Label.new()
	label.text = content
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	apply_text_style(label, layout, movie)
	return label


## RichTextLabel shows its vertical scrollbar whenever the paragraph overflows.
## TilBuci texts are clipped to the instance box (the Haxe text field has no
## visible scrollbar), so the internal scrollbar theme pieces are replaced by
## empty styleboxes. This collapses its width to zero while scroll_to_line()
## and the instance.scroll* actions keep working.
static func hide_scrollbar(rich: RichTextLabel) -> void:
	if rich == null:
		return
	var bar: VScrollBar = rich.get_v_scroll_bar()
	if bar == null:
		return
	var empty := StyleBoxEmpty.new()
	for item in ["scroll", "scroll_focus", "grabber", "grabber_highlight",
			"grabber_pressed"]:
		bar.add_theme_stylebox_override(item, empty)
	bar.custom_minimum_size = Vector2.ZERO
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Looks up the layout "textFont" family: movie fonts first, then the four
## embedded TilBuci fonts. Returns null when the family is unknown (Godot's
## default font is kept).
static func resolve_font(movie: TilBuciMovie, font_name: String) -> Font:
	return TilBuciFonts.resolve(movie, font_name)


static func apply_text_style(control: Control, layout: TilBuciLayout,
		movie: TilBuciMovie = null) -> void:
	var font_size := maxi(1, layout.text_size)
	control.add_theme_font_size_override("font_size", font_size)
	control.add_theme_color_override("font_color", layout.text_color)
	if control is RichTextLabel:
		# RichTextLabel ignores "font_size"/"font_color": it uses one size and
		# the "default_color" key per text style. Without these overrides the
		# movie's textSize (e.g. 50) fell back to the 16 px default.
		control.add_theme_color_override("default_color", layout.text_color)
		for key in ["normal_font_size", "bold_font_size", "italics_font_size",
				"bold_italics_font_size", "mono_font_size"]:
			control.add_theme_font_size_override(key, font_size)

	var base := resolve_font(movie, layout.text_font)
	var variation := FontVariation.new()
	if base != null:
		variation.base_font = base
	if not is_zero_approx(layout.text_spacing):
		variation.spacing_glyph = int(layout.text_spacing)
	if layout.text_bold:
		variation.variation_embolden = 0.6
	if layout.text_italic:
		variation.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(-0.2, 1.0), Vector2.ZERO)
	if base != null or layout.text_bold or layout.text_italic \
			or not is_zero_approx(layout.text_spacing):
		control.add_theme_font_override("font", variation)
		if control is RichTextLabel:
			# RichTextLabel uses one theme font per text style.
			control.add_theme_font_override("normal_font", variation)
			control.add_theme_font_override("bold_font", variation)
			control.add_theme_font_override("italics_font", variation)
			control.add_theme_font_override("bold_italics_font", variation)
			control.add_theme_font_override("mono_font", variation)

	var leading := int(round(layout.text_leading))
	if control is Label:
		control.add_theme_constant_override("line_spacing", maxi(0, leading))
		match layout.text_align:
			"center":
				(control as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			"right":
				(control as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			_:
				(control as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	elif control is RichTextLabel:
		control.add_theme_constant_override("line_separation", maxi(0, leading))
		_apply_rich_paragraph(control as RichTextLabel, layout)

	if not layout.text_background.is_empty() and layout.text_background.to_lower() != "none":
		var box := StyleBoxFlat.new()
		box.bg_color = TilBuciUtil.parse_color(layout.text_background, Color(0, 0, 0, 0))
		box.content_margin_left = 0.0
		box.content_margin_right = 0.0
		box.content_margin_top = 0.0
		box.content_margin_bottom = 0.0
		control.add_theme_stylebox_override("normal", box)
	else:
		control.remove_theme_stylebox_override("normal")


static func _rich_alignment(align: String) -> int:
	match align:
		"center":
			return HORIZONTAL_ALIGNMENT_CENTER
		"right":
			return HORIZONTAL_ALIGNMENT_RIGHT
		"justify":
			return HORIZONTAL_ALIGNMENT_FILL
	return HORIZONTAL_ALIGNMENT_LEFT


## RichTextLabel only aligns through paragraph tags, so the text is rebuilt
## when the layout alignment changes. `refresh_visuals()` calls this on every
## keyframe step, hence the cached alignment in metadata.
static func _apply_rich_paragraph(rich: RichTextLabel, layout: TilBuciLayout) -> void:
	var alignment := _rich_alignment(layout.text_align)
	if int(rich.get_meta("tilbuci_paragraph", -1)) == alignment:
		return
	rich.set_meta("tilbuci_paragraph", alignment)
	var content := rich.get_parsed_text()
	rich.clear()
	rich.push_paragraph(alignment)
	rich.add_text(content)
	rich.pop()


static func _build_shape(asset: TilBuciAsset) -> Control:
	var display := TilBuciShapeDisplay.new()
	display.setup(asset.shape_data(ASSET_VARIANT))
	return display
