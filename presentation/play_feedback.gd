extends Control
## Short-lived approval marks and gained effects. Never blocks input.
## Loaded by path from GameUI so no editor re-scan is required.

const GAIN_SECONDS := 0.30


class Approval extends Control:
	func _draw() -> void:
		var ink := UiTheme.CRIMSON
		draw_circle(Vector2.ZERO, 24, Color(UiTheme.PARCHMENT, 0.95), true, -1, true)
		draw_circle(Vector2.ZERO, 23, ink, false, 2.5, true)
		draw_circle(Vector2.ZERO, 19, ink, false, 1.0, true)
		draw_polyline(PackedVector2Array([Vector2(-11, 0), Vector2(-3, 8), Vector2(12, -7)]), ink, 4, true)


func _init() -> void:
	name = "PlayFeedback"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func clear() -> void:
	UiTheme.clear_children(self)


func land(card: Control) -> void:
	if not is_inside_tree():
		return
	# Parent to the actual destination so scrolling or rebuilding cannot leave a floating stamp.
	var stamp := Approval.new()
	stamp.name = "ApprovalStamp"
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamp.position = card.size - Vector2(35, 35)
	var effects := card.find_child("Effects", true, false) as ImpactText
	# A just-revealed target has not yet wrapped its text or laid out its children.
	if effects != null and effects.plain_text.count("\n") >= 3:
		stamp.position.y = card.size.y * 0.30
	stamp.rotation = -0.19
	stamp.scale = Vector2.ONE * 1.55
	card.add_child(stamp)
	var tween := stamp.create_tween()
	tween.tween_property(stamp, "scale", Vector2.ONE * 0.9, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(stamp, "scale", Vector2.ONE, 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.32)
	tween.tween_property(stamp, "modulate:a", 0.0, 0.35)
	tween.tween_callback(stamp.queue_free)


## A gained effect arrives: one outline that expands from the target centre.
func gain(rect: Rect2, color: Color) -> void:
	if not is_inside_tree():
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
