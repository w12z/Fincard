class_name CardPileView
extends VBoxContainer

var _count: Label
var _back: Panel
var _bump: Tween
var draw_pile := false


func setup(is_draw_pile: bool) -> void:
	draw_pile = is_draw_pile
	name = "DrawPile" if draw_pile else "DiscardPile"
	custom_minimum_size.x = 84
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	alignment = BoxContainer.ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)

	var stack := Control.new()
	stack.custom_minimum_size = Vector2(74, 102)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stack)

	# Tactile stacked sheets subtly fanned underneath the top card.
	for layer in [-0.075, 0.052]:
		var sheet := Panel.new()
		sheet.custom_minimum_size = Vector2(68, 96)
		sheet.position = Vector2(3.0, 3.0)
		sheet.pivot_offset = Vector2(34.0, 48.0)
		sheet.rotation = layer
		sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bg := Color("1d324d") if draw_pile else Color("d6cfc2")
		var bdr := Color(UiTheme.BRASS.r, UiTheme.BRASS.g, UiTheme.BRASS.b, 0.45) if draw_pile else Color(0.11, 0.14, 0.19, 0.18)
		var st := UiTheme.asymmetric_panel_style(bg, bdr, 1, 0, 2)
		sheet.add_theme_stylebox_override("panel", st)
		stack.add_child(sheet)

	_back = Panel.new()
	_back.custom_minimum_size = Vector2(68, 96)
	_back.position = Vector2(3.0, 2.0)
	_back.pivot_offset = Vector2(34.0, 48.0)
	_back.rotation = -0.022 if draw_pile else 0.024
	var style := UiTheme.asymmetric_panel_style(
		Color("223c5e") if draw_pile else Color("ebe5d8"),
		UiTheme.BRASS if draw_pile else Color(0.11, 0.14, 0.19, 0.28),
		2 if draw_pile else 1,
		0,
		6
	)
	_back.add_theme_stylebox_override("panel", style)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_back)
	var mark := Label.new()
	mark.text = "FIN\nCARD" if draw_pile else "弃牌"
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mark.add_theme_color_override("font_color", Color("f4c150") if draw_pile else UiTheme.MUTED)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.add_child(mark)
	_count = Label.new()
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.add_theme_color_override("font_color", UiTheme.INK)
	_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_count)
	set_count(0)


func set_count(count: int) -> void:
	var text := "%s %d" % ["牌库" if draw_pile else "弃牌", count]
	_back.modulate.a = 0.55 if count == 0 else 1.0
	if _count.text == text:
		return
	_count.text = text
	_bump_count()


func _bump_count() -> void:
	if not is_inside_tree() or _count.size.x <= 0.0:
		return
	if _bump != null and _bump.is_valid():
		_bump.kill()
	_count.pivot_offset = _count.size * 0.5
	_count.scale = Vector2(1.16, 1.16)
	_bump = _count.create_tween()
	_bump.tween_property(_count, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func card_rect() -> Rect2:
	return _back.get_global_rect()
