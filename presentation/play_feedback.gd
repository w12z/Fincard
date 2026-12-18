extends Control
## Short-lived approval marks and gained effects. Never blocks input.
## Loaded by path from GameUI so no editor re-scan is required.

const GAIN_SECONDS := 0.30


class Approval extends Control:
	var glyph := "准"

	func _draw() -> void:
		var ink := UiTheme.CRIMSON
		draw_circle(Vector2.ZERO, 24, Color(UiTheme.PARCHMENT, 0.95), true, -1, true)
		draw_circle(Vector2.ZERO, 23, ink, false, 2.5, true)
		draw_circle(Vector2.ZERO, 19, ink, false, 1.0, true)
		var font := UiTheme.display_font()
		var font_size := 22
		var baseline_y := font.get_ascent(font_size) - font.get_height(font_size) * 0.5
		draw_string(font, Vector2(-18, baseline_y), glyph, HORIZONTAL_ALIGNMENT_CENTER, 36, font_size, ink)


func _init() -> void:
	name = "PlayFeedback"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func clear() -> void:
	UiTheme.clear_children(self)


func land(card: Control, automatic: bool = false) -> void:
	if not is_inside_tree() or UiTheme.reduced_motion:
		return
	if card is CardButton and is_instance_valid(card._face):
		if card.preview_card != null and card.preview_card.rarity == &"legendary":
			_gild(card)
		var face: Control = card._face
		face.pivot_offset = face.size * 0.5
		var settle := face.create_tween()
		settle.tween_property(face, "scale", Vector2.ONE * 1.035, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		settle.tween_property(face, "scale", Vector2.ONE * 0.985, 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		settle.tween_property(face, "scale", Vector2.ONE, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Parent to the actual destination so scrolling or rebuilding cannot leave a floating stamp.
	var stamp := Approval.new()
	stamp.glyph = "联" if automatic else "准"
	stamp.name = "ApprovalStamp"
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Seal the illustration so even a short printed effect remains readable.
	var art := card.find_child("ArtWindow", true, false) as Control
	stamp.position = Vector2(card.size.x - 31, 54)
	if art != null and art.size.y > 0 and art.size.x > 40:
		var point := art.get_global_transform() * Vector2(art.size.x - 20, art.size.y * 0.5)
		stamp.position = card.get_global_transform().affine_inverse() * point
	stamp.rotation = -0.19
	stamp.scale = Vector2.ONE * 0.82
	card.add_child(stamp)
	var tween := stamp.create_tween()
	tween.tween_property(stamp, "scale", Vector2.ONE * 0.53, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(stamp, "scale", Vector2.ONE * 0.62, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.32)
	tween.tween_property(stamp, "modulate:a", 0.0, 0.35)
	tween.tween_callback(stamp.queue_free)


func _gild(card: CardButton) -> void:
	# A non-blocking edge highlight follows the card even when the board shifts.
	var foil := Panel.new()
	foil.name = "LegendaryEdge"
	foil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color.TRANSPARENT
	style.set_border_width_all(3)
	style.border_color = Color("ffe1a0")
	style.set_corner_radius_all(6)
	style.shadow_color = Color(UiTheme.BRASS, 0.55)
	style.shadow_size = 10
	foil.add_theme_stylebox_override("panel", style)
	card.add_child(foil)
	foil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	foil.modulate.a = 0.0
	var tween := foil.create_tween()
	tween.tween_property(foil, "modulate:a", 1.0, 0.11)
	tween.tween_property(foil, "modulate:a", 0.0, 0.64).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tween.tween_callback(foil.queue_free)


## A gained effect arrives: one outline that expands from the target centre.
func gain(rect: Rect2, color: Color) -> void:
	if not is_inside_tree() or UiTheme.reduced_motion:
		return
	var frame := _frame(color, 0.14, 0.85)
	var local := _local(rect)
	frame.position = local.position
	frame.size = local.size
	frame.pivot_offset = local.size * 0.5
	frame.scale = Vector2(0.75, 0.75)
	var tween := frame.create_tween().set_parallel(true)
	tween.tween_property(frame, "scale", Vector2(1.3, 1.3), GAIN_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(frame, "modulate:a", 0.0, GAIN_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(frame.queue_free)


func _frame(color: Color, fill_alpha: float, border_alpha: float) -> Panel:
	var frame := Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color, fill_alpha)
	style.border_color = Color(color, border_alpha)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	frame.add_theme_stylebox_override("panel", style)
	add_child(frame)
	return frame


func _local(rect: Rect2) -> Rect2:
	return Rect2(rect.position - global_position, rect.size)
