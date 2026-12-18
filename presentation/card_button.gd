class_name CardButton
extends Button

const LIFT := 14.0
const PRESS_SINK := 4.0
var preview_budget := "0"
var preview_political := "0"
var preview_card: CardDef
var preview_labels := {}
var preview_aid: bool = false
var preview_enabled: bool = true
var rest_rotation: float = 0.0
var rest_z: int = 0
var _face: Control
var _frame: Panel
var _sheet: CardFace.CardSheet
var _styles := {}
var _lift_tween: Tween
var _lifted := false
var _lift_enabled := false
var _hovered := false
var _down := false


func _make_custom_tooltip(for_text: String) -> Object:
	if not preview_enabled:
		return null
	return CardPreview.build(for_text, preview_budget, preview_political, preview_card, preview_labels, preview_aid, not _lift_enabled)


func _has_point(point: Vector2) -> bool:
	var extra := LIFT if _lifted else 0.0
	return Rect2(Vector2(0, -extra), size + Vector2(0, extra)).has_point(point)


func set_face_styles(styles: Dictionary) -> void:
	_styles = styles
	for state in styles:
		add_theme_stylebox_override(state, StyleBoxEmpty.new() if _frame != null else styles[state])
	_update_face()


func set_rest_pose(angle_rad: float, z: int = 0) -> void:
	rest_rotation = angle_rad
	rest_z = z
	if _face != null and not _lifted:
		_sync_face_pivot()
		_frame.rotation = rest_rotation
	if not _hovered:
		z_index = rest_z


func attach_face(face: Control) -> void:
	if _face == face:
		return
	_face = face
	_frame = face.get_node("CardFrame") as Panel
	_sheet = _frame.get_node_or_null("CardSheet") as CardFace.CardSheet
	_sync_face_pivot()
	_frame.rotation = rest_rotation
	_face.resized.connect(_sync_face_pivot)
	# The card face owns the visual sheet, rotation, and lift; the button slot stays fixed.
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		if not _styles.has(state):
			_styles[state] = get_theme_stylebox(state)
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	mouse_entered.connect(func() -> void:
		_hovered = true
		_animate_lift(_lift_enabled and not disabled)
	)
	mouse_exited.connect(func() -> void:
		_hovered = false
		_animate_lift(false)
	)
	button_down.connect(func() -> void:
		_down = true
		_animate_lift(_lifted)
	)
	button_up.connect(func() -> void:
		_down = false
		_animate_lift(_lifted)
	)
	focus_entered.connect(_update_face)
	focus_exited.connect(_update_face)
	_update_face()


func _sync_face_pivot() -> void:
	if _face == null:
		return
	var target_size := _face.size if _face.size.x > 0.0 else custom_minimum_size
	_face.pivot_offset = target_size * 0.5
	_frame.pivot_offset = _face.pivot_offset


func enable_lift(face: Control) -> void:
	attach_face(face)
	_lift_enabled = true


func cancel_lift() -> void:
	if _lift_tween != null:
		if _lift_tween.is_valid():
			_lift_tween.kill()
		_lift_tween = null
	_lifted = false
	_down = false
	z_index = rest_z
	if _face != null:
		_face.offset_top = 0.0
		_face.offset_bottom = 0.0
		_frame.rotation = rest_rotation
		_face.scale = Vector2.ONE
		if _sheet != null:
			_sheet.set_hover_amount(0.0)
		_update_face()


func visual_global_rect() -> Rect2:
	if _face != null and _face.is_inside_tree():
		return _face.get_global_rect()
	return get_global_rect()


func chain_pulse(impact: bool) -> void:
	if _face == null or _lift_enabled or UiTheme.reduced_motion:
		return
	if _lift_tween != null:
		_lift_tween.kill()
	_lift_tween = create_tween()
	_lift_tween.tween_property(_face, "scale", Vector2.ONE * (1.08 if impact else 1.045), 0.07)
	_lift_tween.tween_property(_face, "scale", Vector2.ONE, 0.21).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _animate_lift(raised: bool) -> void:
	_update_face()
	if _face == null:
		return
	if UiTheme.reduced_motion:
		cancel_lift()
		return
	if not _lift_enabled:
		if _sheet != null:
			_sheet.set_hover_amount(1.0 if (_hovered and not disabled) else 0.0)
		return
	_lifted = raised and not disabled
	if _lift_tween != null:
		_lift_tween.kill()
	_sync_face_pivot()
	z_index = 40 if (_hovered and not disabled) else rest_z
	_lift_tween = create_tween().set_parallel(true)
	var offset := -LIFT if _lifted else 0.0
	if _down and _lifted:
		offset += PRESS_SINK
	var target_scale := Vector2.ONE
	if _down and _lifted:
		target_scale = Vector2.ONE * 0.975
	elif _lifted:
		target_scale = Vector2.ONE * 1.032
	_lift_tween.tween_property(_face, "offset_top", offset, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_lift_tween.tween_property(_face, "offset_bottom", offset, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# Only the paper tilts. Keep the printed text on the pixel grid, even at hover rest.
	_lift_tween.tween_property(_frame, "rotation", 0.0 if _lifted else rest_rotation, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var scale_duration := 0.06 if _down else (0.15 if _lifted else 0.14)
	var scale_trans := Tween.TRANS_QUAD if _down else (Tween.TRANS_BACK if _lifted else Tween.TRANS_CUBIC)
	_lift_tween.tween_property(_face, "scale", target_scale, scale_duration).set_trans(scale_trans).set_ease(Tween.EASE_OUT)
	if _sheet != null:
		_lift_tween.tween_method(_sheet.set_hover_amount, _sheet._hover_amount, 1.0 if _lifted else 0.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	_update_face()


func _update_face() -> void:
	if not is_instance_valid(_frame) or _styles.is_empty():
		return
	var state := "disabled" if disabled else ("pressed" if _down or is_pressed() else ("hover" if _hovered else ("focus" if has_focus() else "normal")))
	var style: StyleBox = _styles.get(state, _styles.get("normal"))
	if style != null and _frame.get_theme_stylebox("panel") != style:
		_frame.add_theme_stylebox_override("panel", style)
	if is_instance_valid(_sheet):
		_sheet.set_visual_state(_hovered and not disabled, disabled)
