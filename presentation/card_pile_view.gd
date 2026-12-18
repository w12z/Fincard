class_name CardPileView
extends VBoxContainer

var _count: Label
var _prop: TextureRect
var _bump: Tween
var draw_pile := false


func setup(is_draw_pile: bool) -> void:
	draw_pile = is_draw_pile
	name = "DrawPile" if draw_pile else "DiscardPile"
	custom_minimum_size.x = 128
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	alignment = BoxContainer.ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_HELP
	tooltip_text = "抽牌堆 · 新提案从公文包中取出。" if draw_pile else "弃牌堆 · 本回合已签发的提案，下回合起才能洗回公文包。"
	add_theme_constant_override("separation", 8)

	_prop = TextureRect.new()
	_prop.name = "Briefcase" if draw_pile else "ArchiveTray"
	_prop.texture = UiTheme.texture_of("briefcase" if draw_pile else "archive_tray")
	_prop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_prop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_prop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_prop.custom_minimum_size = Vector2(128, 128)
	_prop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_prop)

	_count = Label.new()
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_count.add_theme_color_override("font_color", UiTheme.MUTED)
	_count.add_theme_font_size_override("font_size", 17)
	var tag := UiTheme.button_style(Color(1.0, 0.995, 0.97, 0.83), Color(UiTheme.INK, 0.16), 4, 10, 4)
	tag.shadow_size = 0
	_count.add_theme_stylebox_override("normal", tag)
	_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_count)
	set_count(0)


func set_compact(compact: bool) -> void:
	var width := 80.0 if compact else 128.0
	custom_minimum_size.x = width
	_prop.custom_minimum_size = Vector2(width, width)
	_count.add_theme_font_size_override("font_size", 14 if compact else 17)


func set_count(count: int) -> void:
	var text := "%s  %d" % ["公文包" if draw_pile else "归档盘", count]
	_prop.modulate = Color.WHITE if count > 0 else Color(1, 1, 1, 0.60)
	if _count.text == text:
		return
	_count.text = text
	if UiTheme.reduced_motion or not is_inside_tree() or _count.size.x <= 0.0:
		return
	if _bump != null and _bump.is_valid():
		_bump.kill()
	_count.pivot_offset = _count.size * 0.5
	_count.scale = Vector2(1.16, 1.16)
	_bump = _count.create_tween()
	_bump.tween_property(_count, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func card_rect() -> Rect2:
	# The animation targets the opening between folders, never the count tag.
	var prop := _prop.get_global_rect()
	var center := prop.position + prop.size * Vector2(0.49, 0.36 if draw_pile else 0.48)
	var document := Vector2(54, 74)
	return Rect2(center - document * 0.5, document)
