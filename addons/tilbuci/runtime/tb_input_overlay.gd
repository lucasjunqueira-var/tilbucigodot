# This Source Code Form is subject to the terms of the Mozilla Public
# License, v. 2.0. If a copy of the MPL was not distributed with this
# file, You can obtain one at https://mozilla.org/MPL/2.0/.

class_name TilBuciInputOverlay
extends Control
## Native Godot input UI for the Haxe PlayerInput dialogs, inline inputs and
## the forms contraption.
##
## Dialogs (input.message/string/int/float/list/email) appear centered near
## the top of the movie, over a dim curtain, using native LineEdit, SpinBox,
## ItemList and Button controls. Inline inputs (input.add*, input.*tarea*,
## input.*numeric* and input.*toggle*) are placed directly at the movie
## coordinates from the actions, mirroring Player.hx (PlayerInput.hx draws the
## dialogs with FeathersUI; the Godot port has no visual parity requirement).
## Forms (contraption.form) reuse the same native controls and theme colors and
## sit on the same layer, below the target.

signal overlay_changed

const DIALOG_TOP := 40.0
const DIALOG_MARGIN := 16.0
const DIALOG_GAP := 8.0
const DIALOG_MIN_WIDTH := 320.0
const DIALOG_BUTTON_WIDTH := 160.0
const DIALOG_BUTTON_HEIGHT := 52.0
const INLINE_HEIGHT := 52.0
const FORM_TEXTAREA_HEIGHT := 120.0
const TOGGLE_SIZE := Vector2(72.0, 44.0)
## Native controls use Godot's default 16 px font; these sizes are ~1.5x.
const FONT_SIZE_INPUT := 24
const FONT_SIZE_TITLE := 33
const FONT_SIZE_MESSAGE := 27
const PANEL_COLOR := Color(0.1, 0.1, 0.12, 0.96)
const PANEL_BORDER := Color(0.35, 0.45, 0.6, 1.0)
const TEXT_COLOR := Color(1.0, 1.0, 1.0, 1.0)
const CURTAIN_COLOR := Color(0.0, 0.0, 0.0, 0.5)
## Relative z_index so the dialog curtain sits above the inline inputs and the
## form controls. The whole overlay is added below the target layer, so this
## small offset keeps every widget under the target.
const DIALOG_Z_OFFSET := 10

var _inline_layer: Control
var _form_layer: Control
var _dialog_root: ColorRect
var _dialog_panel: PanelContainer
var _dialog_header: Label
var _dialog_body: VBoxContainer
var _dialog_buttons: HBoxContainer
var _dialog_cancel_button: Button
var _dialog_ok_button: Button
var _dialog_text_field: LineEdit
var _dialog_number_box: SpinBox
var _dialog_list_box: ItemList
var _dialog_message_label: Label
var _dialog_domains: VBoxContainer
var _dialog_domain_buttons: Array[Button] = []
var _dialog_kind := ""
var _dialog_can_cancel := false
var _dialog_visible := false
var _dialog_result = null
var _dialog_on_ok := Callable()
var _dialog_on_cancel := Callable()
var _email_regex := RegEx.new()
var _dialog_panel_style: StyleBoxFlat
var _theme_panel_color := PANEL_COLOR
var _theme_header_color := Color(0.0, 0.0, 0.0, 0.0)
var _theme_header_text := TEXT_COLOR
var _theme_text_color := TEXT_COLOR
var _theme_button_color := Color(0.0, 0.0, 0.0, 0.0)

var _inputs: Dictionary = {}
var _tareas: Dictionary = {}
var _numerics: Dictionary = {}
var _toggles: Dictionary = {}
## Form contraptions created by show_form(), keyed by form id. Each entry keeps
## {"root", "background", "ok_button", "cancel_button", "fields", "on_ok",
## "on_cancel", "parser"} and reuses the controls across show/hide calls.
var _forms: Dictionary = {}
var _form_current: String = ""


func _ready() -> void:
	_ensure_nodes()


func _input(event: InputEvent) -> void:
	if not _dialog_visible:
		return
	if event is InputEventKey:
		if handle_key_event(event as InputEventKey):
			(event as InputEventKey).set_meta("tilbuci_input_dialog", true)
			get_viewport().set_input_as_handled()


func _ensure_nodes() -> void:
	if _inline_layer != null:
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_email_regex.compile("^.+@.+$")
	_inline_layer = Control.new()
	_inline_layer.name = "InlineInputs"
	_inline_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_inline_layer)
	_inline_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_form_layer = Control.new()
	_form_layer.name = "FormContraptions"
	_form_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_form_layer.visible = false
	add_child(_form_layer)
	_form_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dialog_root = ColorRect.new()
	_dialog_root.name = "DialogCurtain"
	_dialog_root.color = CURTAIN_COLOR
	_dialog_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_dialog_root.visible = false
	_dialog_root.z_index = DIALOG_Z_OFFSET
	add_child(_dialog_root)
	_dialog_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_dialog_panel()
	resized.connect(_layout_dialog)


func _build_dialog_panel() -> void:
	_dialog_panel = PanelContainer.new()
	_dialog_panel.name = "DialogPanel"
	_dialog_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_dialog_panel_style = StyleBoxFlat.new()
	_dialog_panel_style.bg_color = _theme_panel_color
	_dialog_panel_style.border_width_left = 1
	_dialog_panel_style.border_width_right = 1
	_dialog_panel_style.border_width_top = 1
	_dialog_panel_style.border_width_bottom = 1
	_dialog_panel_style.border_color = PANEL_BORDER
	_dialog_panel_style.content_margin_left = 14.0
	_dialog_panel_style.content_margin_right = 14.0
	_dialog_panel_style.content_margin_top = 10.0
	_dialog_panel_style.content_margin_bottom = 10.0
	_dialog_panel.add_theme_stylebox_override("panel", _dialog_panel_style)
	_dialog_root.add_child(_dialog_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_dialog_panel.add_child(column)
	_dialog_header = Label.new()
	_dialog_header.add_theme_font_size_override("font_size", FONT_SIZE_TITLE)
	_dialog_header.add_theme_color_override("font_color", _theme_header_text)
	column.add_child(_dialog_header)
	_dialog_body = VBoxContainer.new()
	_dialog_body.add_theme_constant_override("separation", 6)
	_dialog_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_dialog_body)
	_dialog_buttons = HBoxContainer.new()
	_dialog_buttons.alignment = BoxContainer.ALIGNMENT_END
	_dialog_buttons.add_theme_constant_override("separation", 10)
	column.add_child(_dialog_buttons)
	_dialog_cancel_button = _make_button(
		"Cancel", DIALOG_BUTTON_WIDTH, DIALOG_BUTTON_HEIGHT)
	_dialog_cancel_button.pressed.connect(_on_cancel_pressed)
	_dialog_buttons.add_child(_dialog_cancel_button)
	_dialog_ok_button = _make_button(
		"OK", DIALOG_BUTTON_WIDTH, DIALOG_BUTTON_HEIGHT)
	_dialog_ok_button.pressed.connect(_on_ok_pressed)
	_dialog_buttons.add_child(_dialog_ok_button)
	_apply_theme()


## --- dialog API (input.message/string/int/float/list/email) -----------------

func ask_message(title: String, message: String, allow_cancel: bool,
		on_ok: Callable, on_cancel: Callable) -> void:
	_begin_dialog("message", title, allow_cancel, on_ok, on_cancel)
	_dialog_message_label = Label.new()
	_dialog_message_label.text = message
	_dialog_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialog_message_label.add_theme_font_size_override(
		"font_size", FONT_SIZE_MESSAGE)
	_dialog_message_label.add_theme_color_override(
		"font_color", _theme_text_color)
	_dialog_message_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dialog_body.add_child(_dialog_message_label)
	_show_dialog(_dialog_ok_button)


func ask_text(title: String, initial: String,
		on_ok: Callable, on_cancel: Callable) -> void:
	_begin_dialog("text", title, true, on_ok, on_cancel)
	_dialog_text_field = _make_line_edit(initial, "")
	_dialog_body.add_child(_dialog_text_field)
	_show_dialog(_dialog_text_field)


func ask_email(title: String, initial: String, domains: Array,
		on_ok: Callable, on_cancel: Callable) -> void:
	_begin_dialog("email", title, true, on_ok, on_cancel)
	_dialog_text_field = _make_line_edit(initial, "")
	_dialog_body.add_child(_dialog_text_field)
	if not domains.is_empty():
		_dialog_domains = VBoxContainer.new()
		_dialog_domains.add_theme_constant_override("separation", 4)
		_dialog_body.add_child(_dialog_domains)
		for domain in domains:
			var domain_text := String(domain)
			var button := _make_button(domain_text, 0.0, 44.0)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.pressed.connect(_on_domain_pressed.bind(domain_text))
			_dialog_domains.add_child(button)
			_dialog_domain_buttons.append(button)
	_show_dialog(_dialog_text_field)


func ask_int(title: String, initial: int, minimum: int, maximum: int,
		step: int, on_ok: Callable, on_cancel: Callable) -> void:
	_begin_dialog("int", title, true, on_ok, on_cancel)
	var actual_step := step if step > 0 else 1
	_dialog_number_box = _make_spin_box(
		float(initial), float(minimum), float(maximum), float(actual_step), true)
	_dialog_body.add_child(_dialog_number_box)
	_show_dialog(_dialog_number_box)


func ask_float(title: String, initial: float, minimum: float, maximum: float,
		step: float, on_ok: Callable, on_cancel: Callable) -> void:
	_begin_dialog("float", title, true, on_ok, on_cancel)
	var actual_step := step if not is_zero_approx(step) else 0.5
	_dialog_number_box = _make_spin_box(
		initial, minimum, maximum, actual_step, false)
	_dialog_body.add_child(_dialog_number_box)
	_show_dialog(_dialog_number_box)


func ask_list(title: String, options: Array,
		on_ok: Callable, on_cancel: Callable) -> void:
	_begin_dialog("list", title, true, on_ok, on_cancel)
	_dialog_list_box = ItemList.new()
	_dialog_list_box.select_mode = ItemList.SELECT_SINGLE
	_dialog_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dialog_list_box.add_theme_font_size_override("font_size", FONT_SIZE_INPUT)
	_apply_text_color(_dialog_list_box)
	var height := clampf(float(options.size()) * 40.0 + 8.0, 80.0, 300.0)
	_dialog_list_box.custom_minimum_size = Vector2(0.0, height)
	for option in options:
		_dialog_list_box.add_item(String(option))
	if not options.is_empty():
		_dialog_list_box.select(0)
	_dialog_body.add_child(_dialog_list_box)
	_show_dialog(_dialog_list_box)


func dialog_visible() -> bool:
	return _dialog_visible


func dialog_kind() -> String:
	return _dialog_kind


func dialog_title() -> String:
	return _dialog_header.text if _dialog_header != null else ""


func dialog_text() -> String:
	return _dialog_text_field.text if _dialog_text_field != null else ""


func set_dialog_text(value: String) -> bool:
	if _dialog_text_field == null:
		return false
	_dialog_text_field.text = value
	return true


func dialog_message() -> String:
	return _dialog_message_label.text if _dialog_message_label != null else ""


func dialog_number() -> float:
	return _dialog_number_box.value if _dialog_number_box != null else 0.0


func set_dialog_number(value: float) -> bool:
	if _dialog_number_box == null:
		return false
	_dialog_number_box.value = value
	return true


func dialog_text_field() -> LineEdit:
	return _dialog_text_field


func dialog_number_box() -> SpinBox:
	return _dialog_number_box


func dialog_list_box() -> ItemList:
	return _dialog_list_box


func dialog_cancel_visible() -> bool:
	return _dialog_can_cancel and _dialog_cancel_button != null \
		and _dialog_cancel_button.visible


func dialog_panel() -> Control:
	return _dialog_panel


func dialog_domain_count() -> int:
	return _dialog_domain_buttons.size()


func press_dialog_domain(index: int) -> bool:
	if index < 0 or index >= _dialog_domain_buttons.size():
		return false
	var button := _dialog_domain_buttons[index]
	_on_domain_pressed(button.text)
	return true


func select_dialog_option(index: int) -> bool:
	if _dialog_list_box == null or index < 0 or index >= _dialog_list_box.item_count:
		return false
	_dialog_list_box.select(index)
	return true


func selected_dialog_option() -> int:
	if _dialog_list_box == null:
		return -1
	var selected := _dialog_list_box.get_selected_items()
	return selected[0] if selected.size() > 0 else -1


func confirm_dialog() -> void:
	_on_ok_pressed()


func cancel_dialog() -> void:
	if not _dialog_visible or not _dialog_can_cancel:
		return
	var callback := _dialog_on_cancel
	_close_dialog()
	if callback.is_valid():
		callback.call()


## Handles Enter (confirm) and Escape (cancel) while a dialog is open.
## Returns true when the key was consumed by the dialog.
func handle_key_event(event: InputEventKey) -> bool:
	if not _dialog_visible or not event.pressed or event.echo:
		return false
	match event.keycode:
		KEY_ESCAPE:
			if _dialog_can_cancel:
				cancel_dialog()
			return true
		KEY_ENTER, KEY_KP_ENTER:
			confirm_dialog()
			return true
	return false


func clear() -> void:
	_close_dialog()
	_destroy_forms()
	remove_all_inputs()
	remove_all_tareas()
	remove_all_numerics()
	remove_all_toggles()


## --- inline input API (Player.hx) ------------------------------------------

func has_inline_inputs() -> bool:
	return not (_inputs.is_empty() and _tareas.is_empty() \
		and _numerics.is_empty() and _toggles.is_empty())


func add_input(input_name: String, px: float, py: float, width: float,
		placeholder: String = "") -> bool:
	_ensure_nodes()
	var clean_name := input_name.strip_edges()
	if clean_name.is_empty():
		return false
	if not _inputs.has(clean_name):
		var edit := _make_line_edit("", placeholder)
		edit.name = "Input_" + clean_name
		_inline_layer.add_child(edit)
		_inputs[clean_name] = edit
	_place_control(_inputs[clean_name] as Control, px, py, width, INLINE_HEIGHT)
	overlay_changed.emit()
	return true


func place_input(input_name: String, px: float, py: float, width: float) -> bool:
	if not _inputs.has(input_name):
		return false
	_place_control(_inputs[input_name] as Control, px, py, width, INLINE_HEIGHT)
	return true


func remove_input(input_name: String) -> bool:
	return _remove_inline(_inputs, input_name)


func remove_all_inputs() -> void:
	_remove_all_inline(_inputs)


func input_node(input_name: String) -> LineEdit:
	return _inputs.get(input_name, null)


func has_input(input_name: String) -> bool:
	return _inputs.has(input_name)


func get_input_text(input_name: String) -> String:
	if not _inputs.has(input_name):
		return ""
	return (_inputs[input_name] as LineEdit).text


func set_input_text(input_name: String, value: String) -> bool:
	if not _inputs.has(input_name):
		return false
	(_inputs[input_name] as LineEdit).text = value
	return true


func set_input_password(input_name: String, hidden: bool) -> bool:
	if not _inputs.has(input_name):
		return false
	(_inputs[input_name] as LineEdit).secret = hidden
	return true


func add_tarea(input_name: String, px: float, py: float, width: float,
		height: float) -> bool:
	_ensure_nodes()
	var clean_name := input_name.strip_edges()
	if clean_name.is_empty():
		return false
	if not _tareas.has(clean_name):
		var area := TextEdit.new()
		area.name = "Tarea_" + clean_name
		area.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		area.add_theme_font_size_override("font_size", FONT_SIZE_INPUT)
		_apply_text_color(area)
		area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_inline_layer.add_child(area)
		_tareas[clean_name] = area
	_place_control(_tareas[clean_name] as Control, px, py, width,
		maxf(1.0, height))
	overlay_changed.emit()
	return true


func place_tarea(input_name: String, px: float, py: float, width: float,
		height: float) -> bool:
	if not _tareas.has(input_name):
		return false
	_place_control(_tareas[input_name] as Control, px, py, width,
		maxf(1.0, height))
	return true


func remove_tarea(input_name: String) -> bool:
	return _remove_inline(_tareas, input_name)


func remove_all_tareas() -> void:
	_remove_all_inline(_tareas)


func tarea_node(input_name: String) -> TextEdit:
	return _tareas.get(input_name, null)


func has_tarea(input_name: String) -> bool:
	return _tareas.has(input_name)


func get_tarea_text(input_name: String) -> String:
	if not _tareas.has(input_name):
		return ""
	return (_tareas[input_name] as TextEdit).text


func set_tarea_text(input_name: String, value: String) -> bool:
	if not _tareas.has(input_name):
		return false
	(_tareas[input_name] as TextEdit).text = value
	return true


func add_numeric(input_name: String, value: int, minimum: int, maximum: int,
		step: int) -> bool:
	_ensure_nodes()
	var clean_name := input_name.strip_edges()
	if clean_name.is_empty():
		return false
	if not _numerics.has(clean_name):
		var spin := SpinBox.new()
		spin.name = "Numeric_" + clean_name
		spin.allow_greater = false
		spin.allow_lesser = false
		spin.rounded = true
		spin.update_on_text_changed = true
		spin.add_theme_font_size_override("font_size", FONT_SIZE_INPUT)
		_inline_layer.add_child(spin)
		spin.get_line_edit().add_theme_font_size_override(
			"font_size", FONT_SIZE_INPUT)
		_apply_spin_theme(spin)
		_numerics[clean_name] = spin
		_apply_numeric_bounds(spin, minimum, maximum, step)
		spin.value = clampf(float(value), float(minimum), float(maximum))
	overlay_changed.emit()
	return true


func place_numeric(input_name: String, px: float, py: float,
		width: float) -> bool:
	if not _numerics.has(input_name):
		return false
	var spin := _numerics[input_name] as SpinBox
	var height := maxf(INLINE_HEIGHT, spin.get_combined_minimum_size().y)
	_place_control(spin, px, py, width, height)
	return true


func remove_numeric(input_name: String) -> bool:
	return _remove_inline(_numerics, input_name)


func remove_all_numerics() -> void:
	_remove_all_inline(_numerics)


func numeric_node(input_name: String) -> SpinBox:
	return _numerics.get(input_name, null)


func has_numeric(input_name: String) -> bool:
	return _numerics.has(input_name)


func get_numeric_value(input_name: String) -> int:
	if not _numerics.has(input_name):
		return 0
	return int(round((_numerics[input_name] as SpinBox).value))


func set_numeric_value(input_name: String, value: int) -> bool:
	if not _numerics.has(input_name):
		return false
	(_numerics[input_name] as SpinBox).value = float(value)
	return true


func set_numeric_bounds(input_name: String, minimum: int, maximum: int,
		step: int) -> bool:
	if not _numerics.has(input_name):
		return false
	var spin := _numerics[input_name] as SpinBox
	var current := spin.value
	_apply_numeric_bounds(spin, minimum, maximum, step)
	spin.value = clampf(current, spin.min_value, spin.max_value)
	return true


func add_toggle(input_name: String, value: bool, px: float, py: float) -> bool:
	_ensure_nodes()
	var clean_name := input_name.strip_edges()
	if clean_name.is_empty():
		return false
	if not _toggles.has(clean_name):
		var check := CheckButton.new()
		check.name = "Toggle_" + clean_name
		check.button_pressed = value
		check.add_theme_font_size_override("font_size", FONT_SIZE_INPUT)
		_apply_text_color(check)
		check.custom_minimum_size = TOGGLE_SIZE
		_inline_layer.add_child(check)
		_toggles[clean_name] = check
	_place_toggle(_toggles[clean_name] as Control, px, py)
	overlay_changed.emit()
	return true


func place_toggle(input_name: String, px: float, py: float) -> bool:
	if not _toggles.has(input_name):
		return false
	_place_toggle(_toggles[input_name] as Control, px, py)
	return true


func remove_toggle(input_name: String) -> bool:
	return _remove_inline(_toggles, input_name)


func remove_all_toggles() -> void:
	_remove_all_inline(_toggles)


func toggle_node(input_name: String) -> BaseButton:
	return _toggles.get(input_name, null)


func has_toggle(input_name: String) -> bool:
	return _toggles.has(input_name)


func get_toggle_value(input_name: String) -> bool:
	if not _toggles.has(input_name):
		return false
	return (_toggles[input_name] as BaseButton).button_pressed


func set_toggle_value(input_name: String, value: bool) -> bool:
	if not _toggles.has(input_name):
		return false
	(_toggles[input_name] as BaseButton).button_pressed = value
	return true


func invert_toggle(input_name: String) -> bool:
	if not _toggles.has(input_name):
		return false
	var check := _toggles[input_name] as BaseButton
	check.button_pressed = not check.button_pressed
	return true


func dialog_header_label() -> Label:
	return _dialog_header


func dialog_ok_button() -> Button:
	return _dialog_ok_button


## --- forms contraption (contraption.form) -----------------------------------
## Mirrors FormContraption.hx with native controls: LineEdit (input/password),
## OptionButton (select), SpinBox (numeric), CheckButton (toggle), TextEdit
## (textarea) and TextureButton (btok/btcancel). The background picture uses
## its native size at the form origin, like PictureImage in Haxe.

func show_form(form_id: String, elements: Array, px: float, py: float,
		movie, resolver: Callable, parser: Callable,
		on_ok: Callable, on_cancel: Callable) -> bool:
	_ensure_nodes()
	hide_form()
	var clean_id := form_id.strip_edges()
	if clean_id.is_empty():
		return false
	var state: Dictionary = {}
	if _forms.has(clean_id):
		state = _forms[clean_id] as Dictionary
	else:
		state = _build_form(clean_id, elements, movie, resolver)
		if state.is_empty():
			return false
		_forms[clean_id] = state
	state["on_ok"] = on_ok
	state["on_cancel"] = on_cancel
	state["parser"] = parser
	var root := state.get("root", null) as Control
	if root == null:
		return false
	_form_current = clean_id
	root.position = Vector2(px, py)
	root.visible = true
	_form_layer.visible = true
	overlay_changed.emit()
	return true


## Hides the visible form but keeps the created controls and their values,
## like Contraptions.hideForm/FormContraption in Haxe.
func hide_form() -> void:
	for state in _forms.values():
		if not (state is Dictionary):
			continue
		var root := (state as Dictionary).get("root", null) as Control
		if root != null and is_instance_valid(root):
			root.visible = false
	if _form_layer != null and is_instance_valid(_form_layer):
		_form_layer.visible = false
	overlay_changed.emit()


func form_visible() -> bool:
	if _form_layer == null or not _form_layer.visible:
		return false
	var state := _current_form_state()
	if state.is_empty():
		return false
	var root := state.get("root", null) as Control
	return root != null and is_instance_valid(root) and root.visible


func has_form() -> bool:
	return form_visible()


func current_form() -> String:
	return _form_current


func form_field(input_name: String) -> Control:
	var state := _current_form_state()
	if state.is_empty():
		return null
	var fields: Dictionary = state.get("fields", {})
	if not fields.has(input_name):
		return null
	var field: Dictionary = fields[input_name]
	return field.get("control", null) as Control


func form_field_type(input_name: String) -> String:
	var state := _current_form_state()
	if state.is_empty():
		return ""
	var fields: Dictionary = state.get("fields", {})
	if not fields.has(input_name):
		return ""
	return String((fields[input_name] as Dictionary).get("type", ""))


func form_layer() -> Control:
	return _form_layer


func form_root() -> Control:
	var state := _current_form_state()
	if state.is_empty():
		return null
	return state.get("root", null) as Control


func form_background() -> TextureRect:
	var state := _current_form_state()
	if state.is_empty():
		return null
	return state.get("background", null) as TextureRect


func form_ok_button() -> BaseButton:
	var state := _current_form_state()
	if state.is_empty():
		return null
	return state.get("ok_button", null) as BaseButton


func form_cancel_button() -> BaseButton:
	var state := _current_form_state()
	if state.is_empty():
		return null
	return state.get("cancel_button", null) as BaseButton


func set_form_value(input_name: String, value: String) -> bool:
	var state := _current_form_state()
	if state.is_empty():
		return false
	var fields: Dictionary = state.get("fields", {})
	if not fields.has(input_name):
		return false
	var field: Dictionary = fields[input_name]
	var kind := String(field.get("type", ""))
	var control = field.get("control", null)
	if control == null or not is_instance_valid(control):
		return false
	var parsed = _parse_form_value(state, value, kind)
	match kind:
		"input", "password":
			(control as LineEdit).text = String(parsed)
			return true
		"textarea":
			(control as TextEdit).text = String(parsed)
			return true
		"numeric":
			var number := 0.0
			if parsed is int or parsed is float:
				number = float(parsed)
			else:
				number = float(TilBuciUtil.to_int(String(parsed), 0))
			(control as SpinBox).value = number
			return true
		"toggle":
			var pressed := false
			if parsed is bool:
				pressed = bool(parsed)
			else:
				pressed = TilBuciUtil.to_bool(String(parsed), false)
			(control as BaseButton).button_pressed = pressed
			return true
		"select":
			var option := control as OptionButton
			if option == null:
				return false
			var wanted := String(parsed)
			for index in option.item_count:
				if option.get_item_text(index) == wanted:
					option.selected = index
					break
			return true
	return false


func set_form_stepper(input_name: String, minimum: int, maximum: int,
		step: int) -> bool:
	var state := _current_form_state()
	if state.is_empty():
		return false
	var fields: Dictionary = state.get("fields", {})
	if not fields.has(input_name):
		return false
	var field: Dictionary = fields[input_name]
	if String(field.get("type", "")) != "numeric":
		return false
	var spin := field.get("control", null) as SpinBox
	if spin == null:
		return false
	var current := spin.value
	_apply_numeric_bounds(spin, minimum, maximum, step)
	spin.value = clampf(current, spin.min_value, spin.max_value)
	return true


func get_form_value(input_name: String) -> String:
	var state := _current_form_state()
	if state.is_empty():
		return ""
	var fields: Dictionary = state.get("fields", {})
	if not fields.has(input_name):
		return ""
	var field: Dictionary = fields[input_name]
	var kind := String(field.get("type", ""))
	var control = field.get("control", null)
	if control == null or not is_instance_valid(control):
		return ""
	match kind:
		"input", "password":
			return (control as LineEdit).text
		"textarea":
			return (control as TextEdit).text
		"numeric":
			return str(int(round((control as SpinBox).value)))
		"toggle":
			return "true" if (control as BaseButton).button_pressed else "false"
		"select":
			var option := control as OptionButton
			if option == null or option.item_count == 0:
				return ""
			if option.selected < 0 or option.selected >= option.item_count:
				return ""
			return option.get_item_text(option.selected)
	return ""


func press_form_ok() -> bool:
	var state := _current_form_state()
	if state.is_empty():
		return false
	var button := state.get("ok_button", null) as BaseButton
	if button == null:
		return false
	_on_form_ok_pressed(_form_current)
	return true


func press_form_cancel() -> bool:
	var state := _current_form_state()
	if state.is_empty():
		return false
	var button := state.get("cancel_button", null) as BaseButton
	if button == null:
		return false
	_on_form_cancel_pressed(_form_current)
	return true


## Activates the visible input or form control under a movie logical point.
## Used by the target trigger: form ok/cancel graphics are pressed and form
## fields or inline inputs receive keyboard focus (the target layer is above
## the input layer, so the click/focus is manual).
func activate_input_at(point: Vector2) -> bool:
	_ensure_nodes()
	if _activate_form_control_at(point):
		return true
	var control := _inline_input_at(point)
	if control == null:
		return false
	_focus_input(control)
	return true


func _activate_form_control_at(point: Vector2) -> bool:
	if not form_visible():
		return false
	var state := _current_form_state()
	var root := state.get("root", null) as Control
	if root == null or not is_instance_valid(root):
		return false
	var children := root.get_children()
	for index in range(children.size() - 1, -1, -1):
		var child = children[index]
		if not (child is Control):
			continue
		var control := child as Control
		if not _control_contains(control, point):
			continue
		if control.has_meta("tilbuci_form_button"):
			var button := control as BaseButton
			if button == null or button.disabled:
				continue
			button.pressed.emit()
			return true
		if control.has_meta("tilbuci_form_field"):
			_focus_input(control)
			return true
	return false


func _inline_input_at(point: Vector2) -> Control:
	if _inline_layer == null or not is_instance_valid(_inline_layer):
		return null
	var children := _inline_layer.get_children()
	for index in range(children.size() - 1, -1, -1):
		var child = children[index]
		if not (child is Control):
			continue
		var control := child as Control
		if _control_contains(control, point):
			return control
	return null


func _control_contains(control: Control, point: Vector2) -> bool:
	if control == null or not is_instance_valid(control):
		return false
	if not control.is_visible_in_tree():
		return false
	if control.get_global_rect().has_point(point):
		return true
	return Rect2(control.global_position, control.size).has_point(point)


func _focus_input(control: Control) -> void:
	if control is SpinBox:
		var edit := (control as SpinBox).get_line_edit()
		if edit != null:
			edit.grab_focus()
			return
	control.grab_focus()


func _current_form_state() -> Dictionary:
	if _form_current.is_empty() or not _forms.has(_form_current):
		return {}
	var state = _forms[_form_current]
	return state if state is Dictionary else {}


func _parse_form_value(state: Dictionary, value: String, kind: String) -> Variant:
	var parser: Callable = state.get("parser", Callable())
	if parser.is_valid():
		return parser.call(value, kind)
	match kind:
		"numeric":
			return value.strip_edges().to_int()
		"toggle":
			var lower := value.strip_edges().to_lower()
			return lower == "true" or lower == "1"
	return value


func _build_form(form_id: String, elements: Array, movie,
		resolver: Callable) -> Dictionary:
	var root := Control.new()
	root.name = "Form_" + form_id
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_form_layer.add_child(root)
	var state: Dictionary = {
		"root": root,
		"background": null,
		"ok_button": null,
		"cancel_button": null,
		"fields": {},
		"on_ok": Callable(),
		"on_cancel": Callable(),
		"parser": Callable(),
	}
	var bg_elem: Dictionary = {}
	var ok_elem: Dictionary = {}
	var cancel_elem: Dictionary = {}
	var field_elems: Array = []
	for item in elements:
		if not (item is Dictionary):
			continue
		var elem: Dictionary = item
		var kind := String(elem.get("type", ""))
		match kind:
			"background":
				if not String(elem.get("file", "")).is_empty():
					bg_elem = elem
			"btok":
				ok_elem = elem
			"btcancel":
				if not String(elem.get("file", "")).is_empty():
					cancel_elem = elem
			"input", "password", "textarea", "select", "toggle", "numeric":
				field_elems.append(elem)
	if not bg_elem.is_empty():
		var bg_texture := _load_form_texture(movie, resolver,
				String(bg_elem.get("file", "")))
		if bg_texture != null:
			var background := TextureRect.new()
			background.name = "FormBackground"
			background.texture = bg_texture
			background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			background.stretch_mode = TextureRect.STRETCH_SCALE
			background.position = Vector2.ZERO
			background.size = bg_texture.get_size()
			background.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(background)
			state["background"] = background
	if not ok_elem.is_empty():
		var ok_button := _make_form_button(
				"ok", ok_elem, form_id, movie, resolver)
		root.add_child(ok_button)
		state["ok_button"] = ok_button
	if not cancel_elem.is_empty():
		var cancel_button := _make_form_button(
				"cancel", cancel_elem, form_id, movie, resolver)
		root.add_child(cancel_button)
		state["cancel_button"] = cancel_button
	var fields: Dictionary = state["fields"]
	for elem in field_elems:
		var field := _build_form_field(elem as Dictionary)
		if field.is_empty():
			continue
		var field_name := String((elem as Dictionary).get("name", ""))
		var control: Control = field["control"]
		root.add_child(control)
		fields[field_name] = field
	return state


func _make_form_button(kind: String, elem: Dictionary, form_id: String,
		movie, resolver: Callable) -> TextureButton:
	var button := TextureButton.new()
	button.name = "FormButton_" + kind
	button.texture_normal = _load_form_texture(movie, resolver,
			String(elem.get("file", "")))
	var button_size := Vector2(64.0, 44.0)
	if button.texture_normal != null:
		button_size = button.texture_normal.get_size()
	else:
		var fallback := maxf(64.0,
				float(TilBuciUtil.to_int(elem.get("width", 100), 100)))
		button_size = Vector2(fallback, 44.0)
	button.custom_minimum_size = button_size
	button.size = button_size
	button.position = Vector2(_elem_int(elem, "x"), _elem_int(elem, "y"))
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.set_meta("tilbuci_form_button", kind)
	if kind == "ok":
		button.pressed.connect(_on_form_ok_pressed.bind(form_id))
	else:
		button.pressed.connect(_on_form_cancel_pressed.bind(form_id))
	return button


func _build_form_field(elem: Dictionary) -> Dictionary:
	var kind := String(elem.get("type", ""))
	var control: Control = null
	match kind:
		"input":
			control = _make_line_edit("", "")
		"password":
			var edit := _make_line_edit("", "")
			edit.secret = true
			control = edit
		"textarea":
			var area := TextEdit.new()
			area.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			area.add_theme_font_size_override("font_size", FONT_SIZE_INPUT)
			_apply_text_color(area)
			control = area
		"select":
			var option := OptionButton.new()
			option.add_theme_font_size_override("font_size", FONT_SIZE_INPUT)
			_apply_option_theme(option)
			option.fit_to_longest_item = false
			option.clip_text = true
			var options_text := String(elem.get("options", ""))
			if options_text.strip_edges().is_empty():
				option.add_item("?")
			else:
				for option_text in options_text.split(";"):
					option.add_item(option_text)
			if option.item_count > 0:
				option.select(0)
			control = option
		"toggle":
			var check := CheckButton.new()
			check.add_theme_font_size_override("font_size", FONT_SIZE_INPUT)
			_apply_text_color(check)
			check.custom_minimum_size = TOGGLE_SIZE
			control = check
		"numeric":
			control = _make_spin_box(0.0, 0.0, 10000.0, 1.0, true)
		_:
			return {}
	control.set_meta("tilbuci_form_field", kind)
	var px := _elem_int(elem, "x")
	var py := _elem_int(elem, "y")
	var width := _elem_int(elem, "width")
	if kind == "toggle":
		control.position = Vector2(px, py)
		control.size = TOGGLE_SIZE
	else:
		var height := FORM_TEXTAREA_HEIGHT if kind == "textarea" \
			else INLINE_HEIGHT
		_place_control(control, px, py, maxf(1.0, width), height)
	return {"type": kind, "control": control}


func _on_form_ok_pressed(form_id: String) -> void:
	var callback := _form_callback(form_id, "on_ok")
	if callback.is_valid():
		callback.call()
	hide_form()


func _on_form_cancel_pressed(form_id: String) -> void:
	var callback := _form_callback(form_id, "on_cancel")
	if callback.is_valid():
		callback.call()
	hide_form()


func _form_callback(form_id: String, key: String) -> Callable:
	if not _forms.has(form_id):
		return Callable()
	var state := _forms[form_id] as Dictionary
	var callback: Callable = state.get(key, Callable())
	state["on_ok"] = Callable()
	state["on_cancel"] = Callable()
	return callback


func _destroy_forms() -> void:
	for state in _forms.values():
		if not (state is Dictionary):
			continue
		var root = (state as Dictionary).get("root", null)
		if root != null and is_instance_valid(root):
			if root.get_parent() != null:
				root.get_parent().remove_child(root)
			root.queue_free()
	_forms.clear()
	_form_current = ""
	if _form_layer != null and is_instance_valid(_form_layer):
		_form_layer.visible = false


func _load_form_texture(movie, resolver: Callable, file: String) -> Texture2D:
	if movie == null or file.is_empty():
		return null
	var path: String = movie.media_dir().path_join("picture").path_join(file)
	if resolver.is_valid():
		var resolved = resolver.call(path)
		if resolved is String and not String(resolved).is_empty():
			path = String(resolved)
	var texture := TilBuciMediaLoader.load_texture(path)
	if texture == null:
		TilBuciLog.warning("contraptions", "Form image unavailable",
				{"file": file})
	return texture


func _elem_int(elem: Dictionary, key: String) -> float:
	return float(TilBuciUtil.to_int(elem.get(key, 0), 0))


func _apply_option_theme(option: OptionButton) -> void:
	if option == null:
		return
	_apply_text_color(option)
	option.add_theme_color_override("font_hover_color", _theme_text_color)
	option.add_theme_color_override("font_pressed_color", _theme_text_color)
	var popup := option.get_popup()
	if popup != null:
		popup.add_theme_font_size_override("font_size", FONT_SIZE_INPUT)
		popup.add_theme_color_override("font_color", _theme_text_color)


## --- movie.theme colors -----------------------------------------------------
## Mirrors the simple colour entries PlayerTheme/PlayerInput read from
## movie.json.theme: rootFillColor (panel), headerFillColor/headerTextColor
## (title bar), textColor (labels and fields) and footerFillColor/themeColor
## (buttons). Unsupported visual details keep the native Godot defaults.

func set_theme_json(theme_json: String) -> void:
	_ensure_nodes()
	_theme_panel_color = PANEL_COLOR
	_theme_header_color = Color(0.0, 0.0, 0.0, 0.0)
	_theme_header_text = TEXT_COLOR
	_theme_text_color = TEXT_COLOR
	_theme_button_color = Color(0.0, 0.0, 0.0, 0.0)
	var trimmed := theme_json.strip_edges()
	if not trimmed.is_empty():
		var parsed = JSON.parse_string(trimmed)
		if parsed is Dictionary:
			var theme: Dictionary = parsed
			if theme.has("rootFillColor"):
				_theme_panel_color = _theme_color(
					theme["rootFillColor"], PANEL_COLOR)
			if theme.has("headerFillColor"):
				_theme_header_color = _theme_color(
					theme["headerFillColor"], _theme_header_color)
			if theme.has("headerTextColor"):
				_theme_header_text = _theme_color(
					theme["headerTextColor"], TEXT_COLOR)
			if theme.has("textColor"):
				_theme_text_color = _theme_color(
					theme["textColor"], TEXT_COLOR)
			if theme.has("footerFillColor"):
				_theme_button_color = _theme_color(
					theme["footerFillColor"], _theme_button_color)
			elif theme.has("themeColor"):
				_theme_button_color = _theme_color(
					theme["themeColor"], _theme_button_color)
	_apply_theme()


func theme_panel_color() -> Color:
	return _theme_panel_color


func theme_header_color() -> Color:
	return _theme_header_color


func theme_header_text_color() -> Color:
	return _theme_header_text


func theme_text_color() -> Color:
	return _theme_text_color


func theme_button_color() -> Color:
	return _theme_button_color


func _apply_theme() -> void:
	if _dialog_panel_style != null:
		_dialog_panel_style.bg_color = _theme_panel_color
		if _theme_button_color.a > 0.0:
			_dialog_panel_style.border_color = _theme_button_color
		else:
			_dialog_panel_style.border_color = PANEL_BORDER
	if _dialog_header != null:
		_dialog_header.add_theme_color_override(
			"font_color", _theme_header_text)
		if _theme_header_color.a > 0.0:
			var header_style := StyleBoxFlat.new()
			header_style.bg_color = _theme_header_color
			header_style.content_margin_left = 10.0
			header_style.content_margin_right = 10.0
			header_style.content_margin_top = 4.0
			header_style.content_margin_bottom = 4.0
			_dialog_header.add_theme_stylebox_override("normal", header_style)
		else:
			_dialog_header.remove_theme_stylebox_override("normal")
	_apply_button_theme(_dialog_cancel_button)
	_apply_button_theme(_dialog_ok_button)
	for button in _dialog_domain_buttons:
		_apply_button_theme(button)
	if _dialog_message_label != null:
		_apply_text_color(_dialog_message_label)
	if _dialog_text_field != null:
		_apply_text_color(_dialog_text_field)
	if _dialog_number_box != null:
		_apply_spin_theme(_dialog_number_box)
	if _dialog_list_box != null:
		_apply_text_color(_dialog_list_box)
	for node in _inputs.values():
		_apply_text_color(node as Control)
	for node in _tareas.values():
		_apply_text_color(node as Control)
	for node in _numerics.values():
		_apply_spin_theme(node as SpinBox)
	for node in _toggles.values():
		_apply_text_color(node as Control)
	for state in _forms.values():
		if state is Dictionary:
			_apply_form_theme(state as Dictionary)


func _apply_form_theme(state: Dictionary) -> void:
	var fields = state.get("fields", {})
	if not (fields is Dictionary):
		return
	for key in fields.keys():
		var field = fields[key]
		if not (field is Dictionary):
			continue
		var kind := String((field as Dictionary).get("type", ""))
		var control = (field as Dictionary).get("control", null)
		if control == null or not is_instance_valid(control):
			continue
		if kind == "numeric":
			_apply_spin_theme(control as SpinBox)
		elif kind == "select":
			_apply_option_theme(control as OptionButton)
		else:
			_apply_text_color(control as Control)


func _apply_text_color(control: Control) -> void:
	if control == null:
		return
	control.add_theme_color_override("font_color", _theme_text_color)


func _apply_spin_theme(spin: SpinBox) -> void:
	if spin == null:
		return
	spin.add_theme_color_override("font_color", _theme_text_color)
	var edit := spin.get_line_edit()
	if edit != null:
		_apply_text_color(edit)
		# Let the stepper shrink to the element width even with the larger
		# input font; the text scrolls inside the LineEdit if needed.
		edit.add_theme_constant_override("minimum_character_width", 1)


func _apply_button_theme(button: Button) -> void:
	if button == null:
		return
	var text_color := _button_text_color()
	button.add_theme_color_override("font_color", text_color)
	button.add_theme_color_override("font_hover_color", text_color)
	button.add_theme_color_override("font_pressed_color", text_color)
	if _theme_button_color.a <= 0.0:
		button.remove_theme_stylebox_override("normal")
		button.remove_theme_stylebox_override("hover")
		button.remove_theme_stylebox_override("pressed")
		button.remove_theme_stylebox_override("focus")
		return
	var normal := StyleBoxFlat.new()
	normal.bg_color = _theme_button_color
	normal.content_margin_left = 12.0
	normal.content_margin_right = 12.0
	normal.content_margin_top = 6.0
	normal.content_margin_bottom = 6.0
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = _theme_button_color.lightened(0.15)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = _theme_button_color.darkened(0.15)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", normal)


func _button_text_color() -> Color:
	if _theme_button_color.a > 0.0:
		var luminance := 0.299 * _theme_button_color.r \
			+ 0.587 * _theme_button_color.g \
			+ 0.114 * _theme_button_color.b
		if luminance > 0.6:
			return Color(0.05, 0.05, 0.05)
		return Color.WHITE
	return _theme_text_color


func _theme_color(value, fallback: Color) -> Color:
	var color := TilBuciUtil.parse_color(value, fallback)
	color.a = 1.0
	return color


## --- dialog internals -------------------------------------------------------

func _begin_dialog(kind: String, title: String, allow_cancel: bool,
		on_ok: Callable, on_cancel: Callable) -> void:
	_ensure_nodes()
	_dialog_kind = kind
	_dialog_can_cancel = allow_cancel
	_dialog_on_ok = on_ok
	_dialog_on_cancel = on_cancel
	_dialog_result = null
	_dialog_header.text = title
	_clear_dialog_widgets()
	_dialog_cancel_button.visible = allow_cancel
	_dialog_ok_button.visible = true


func _show_dialog(focus_target: Control) -> void:
	_dialog_root.visible = true
	_dialog_visible = true
	_layout_dialog()
	# A second pass after the container sorts its children measures the wrapped
	# text at the final width and shrinks the panel to the real minimum height.
	_layout_dialog.call_deferred()
	if is_inside_tree() and focus_target != null:
		_focus_later.call_deferred(focus_target)
	overlay_changed.emit()


func _focus_later(target) -> void:
	if target != null and is_instance_valid(target) and target.is_inside_tree():
		target.grab_focus()


func _close_dialog() -> void:
	_dialog_visible = false
	_dialog_kind = ""
	_dialog_can_cancel = false
	_dialog_on_ok = Callable()
	_dialog_on_cancel = Callable()
	if _dialog_root != null:
		_dialog_root.visible = false
	_clear_dialog_widgets()
	overlay_changed.emit()


func _clear_dialog_widgets() -> void:
	if _dialog_body != null:
		for child in _dialog_body.get_children():
			_dialog_body.remove_child(child)
			child.queue_free()
	_dialog_text_field = null
	_dialog_number_box = null
	_dialog_list_box = null
	_dialog_message_label = null
	_dialog_domains = null
	_dialog_domain_buttons.clear()


func _layout_dialog() -> void:
	if not _dialog_visible or _dialog_panel == null:
		return
	var area := size
	if area.x < 1.0 or area.y < 1.0:
		area = Vector2(1280.0, 720.0)
	var ratio := 0.67 if area.x >= area.y else 0.75
	var maximum := maxf(DIALOG_MIN_WIDTH, area.x - DIALOG_MARGIN * 2.0)
	var width := clampf(area.x * ratio, DIALOG_MIN_WIDTH, maximum)
	_dialog_panel.custom_minimum_size.x = width
	# Autowrap labels size their minimum height from the current width; set the
	# content width before measuring so the panel only gets the height it needs.
	var inner_width := maxf(1.0, width - 28.0)
	if _dialog_message_label != null:
		_dialog_message_label.custom_minimum_size.x = inner_width
		_dialog_message_label.size.x = inner_width
	_dialog_panel.size = Vector2(width, 0.0)
	var height := _dialog_panel.get_combined_minimum_size().y
	_dialog_panel.position = Vector2((area.x - width) * 0.5, DIALOG_TOP)
	_dialog_panel.size = Vector2(width, height)


func _on_ok_pressed() -> void:
	if not _dialog_visible:
		return
	match _dialog_kind:
		"text":
			_dialog_result = _dialog_text_field.text
		"email":
			var address := _dialog_text_field.text
			if _email_regex.search(address) == null:
				return
			_dialog_result = address
		"int":
			_dialog_result = int(round(_dialog_number_box.value))
		"float":
			_dialog_result = float(_dialog_number_box.value)
		"list":
			var selected := _dialog_list_box.get_selected_items()
			if selected.size() == 0:
				return
			_dialog_result = _dialog_list_box.get_item_text(selected[0])
		_:
			_dialog_result = null
	var callback := _dialog_on_ok
	var result = _dialog_result
	_close_dialog()
	if callback.is_valid():
		callback.call(result)


func _on_cancel_pressed() -> void:
	cancel_dialog()


func _on_domain_pressed(domain: String) -> void:
	if _dialog_text_field == null:
		return
	_dialog_text_field.text = _dialog_text_field.text + domain


func _make_line_edit(initial: String, placeholder: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.text = initial
	if not placeholder.is_empty():
		edit.placeholder_text = placeholder
	edit.add_theme_font_size_override("font_size", FONT_SIZE_INPUT)
	_apply_text_color(edit)
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.custom_minimum_size = Vector2(0.0, INLINE_HEIGHT)
	return edit


func _make_spin_box(initial: float, minimum: float, maximum: float,
		step: float, integer: bool) -> SpinBox:
	var spin := SpinBox.new()
	var low := minf(minimum, maximum)
	var high := maxf(minimum, maximum)
	spin.min_value = low
	spin.max_value = high
	spin.step = maxf(0.0001, absf(step))
	spin.rounded = integer
	spin.update_on_text_changed = true
	spin.allow_greater = false
	spin.allow_lesser = false
	spin.add_theme_font_size_override("font_size", FONT_SIZE_INPUT)
	spin.get_line_edit().add_theme_font_size_override(
		"font_size", FONT_SIZE_INPUT)
	_apply_spin_theme(spin)
	spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spin.custom_minimum_size = Vector2(0.0, INLINE_HEIGHT)
	spin.value = clampf(initial, low, high)
	return spin


func _make_button(label: String, width: float, height: float) -> Button:
	var button := Button.new()
	button.text = label
	button.add_theme_font_size_override("font_size", FONT_SIZE_INPUT)
	_apply_button_theme(button)
	if width > 0.0:
		button.custom_minimum_size.x = width
	button.custom_minimum_size.y = height
	return button


func _apply_numeric_bounds(spin: SpinBox, minimum: int, maximum: int,
		step: int) -> void:
	spin.min_value = float(mini(minimum, maximum))
	spin.max_value = float(maxi(minimum, maximum))
	spin.step = float(step if step > 0 else 1)


func _place_control(control: Control, px: float, py: float, width: float,
		height: float) -> void:
	var clean_width := maxf(1.0, width)
	var clean_height := maxf(1.0, height)
	control.custom_minimum_size = Vector2(clean_width, clean_height)
	control.position = Vector2(px, py)
	control.size = Vector2(clean_width, clean_height)


func _place_toggle(control: Control, px: float, py: float) -> void:
	control.position = Vector2(px, py)
	control.size = TOGGLE_SIZE


func _remove_inline(collection: Dictionary, input_name: String) -> bool:
	if not collection.has(input_name):
		return false
	var node = collection[input_name]
	collection.erase(input_name)
	if node != null and is_instance_valid(node):
		var control := node as Control
		if control.get_parent() != null:
			control.get_parent().remove_child(control)
		control.queue_free()
	overlay_changed.emit()
	return true


func _remove_all_inline(collection: Dictionary) -> void:
	for key in collection.keys():
		_remove_inline(collection, String(key))
