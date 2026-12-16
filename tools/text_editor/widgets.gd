extends VBoxContainer

const INK := Color("1c3040")
const SOFT := Color("55697b")
const ACCENT := Color("006c62")
const BLUE := Color("23598a")
const FAINT := Color("f2f5f7")
const LINE := Color("d9e1e7")
const PAPER := Color("ffffff")
const MINT := Color("e4f3ef")
const GOLD := Color("995b13")
const RED := Color("ad4333")
const FILL := Control.SIZE_EXPAND_FILL


static func surface(bg: Color, border: Color, pad: int = 0, radius: int = 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	if bg != border:
		s.set_border_width_all(1)
		s.border_color = border
	return s


static func configure() -> Theme:
	var t := Theme.new()
	t.default_font = UiTheme.ledger_font()
	t.default_font_size = 15
	for type in ["LineEdit", "TextEdit", "Tree", "Button", "OptionButton"]:
		t.set_color("font_color", type, INK)
		t.set_color("font_uneditable_color", type, SOFT)
		t.set_color("font_readonly_color", type, INK)
		t.set_color("font_selected_color", type, ACCENT)
		t.set_color("font_disabled_color", type, SOFT)
		t.set_color("font_hover_color", type, ACCENT)
		t.set_color("font_pressed_color", type, ACCENT)
		t.set_color("font_focus_color", type, INK)
		t.set_color("caret_color", type, ACCENT)
		t.set_color("selection_color", type, Color("addcd7"))
		t.set_color("font_placeholder_color", type, SOFT)
		for state in ["normal", "hover", "focus", "pressed", "disabled", "read_only"]:
			var bg := PAPER if state == "normal" else FAINT
			var box := surface(bg, LINE, 8)
			if state == "focus":
				box = surface(Color.TRANSPARENT, ACCENT, 8)
			t.set_stylebox(state, type, box)
	t.set_constant("line_spacing", "TextEdit", 5)
	t.set_constant("v_separation", "Tree", 9)
	t.set_constant("item_margin", "Tree", 14)
	t.set_constant("inner_item_margin_left", "Tree", 5)
	t.set_stylebox("panel", "Tree", surface(PAPER, PAPER, 0))
	for state in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus", "hovered"]:
		t.set_stylebox(state, "Tree", surface(MINT, MINT, 2, 4))
	t.set_stylebox("focus", "Tree", StyleBoxEmpty.new())
	for icon in ["arrow", "arrow_collapsed", "arrow_collapsed_mirrored"]:
		t.set_icon(icon, "Tree", _arrow(icon != "arrow"))
	t.set_color("arrow_color", "Tree", SOFT)
	t.set_color("guide_color", "Tree", LINE)
	t.set_color("relationship_line_color", "Tree", LINE)
	t.set_constant("draw_relationship_lines", "Tree", 1)
	t.set_constant("draw_guides", "Tree", 0)
	return t


static func _arrow(closed: bool) -> Texture2D:
	var im := Image.new()
	var path := "M4 2L9 7L4 12" if closed else "M2 4L7 9L12 4"
	im.load_svg_from_string('<svg width="14" height="14" xmlns="http://www.w3.org/2000/svg"><path d="%s" stroke="#5c778b" stroke-width="1.8" fill="none"/></svg>' % path)
	return ImageTexture.create_from_image(im)


static func box(parent: Node, horizontal := false, gap := 10) -> BoxContainer:
	var b: BoxContainer = HBoxContainer.new() if horizontal else VBoxContainer.new()
	b.add_theme_constant_override("separation", gap)
	parent.add_child(b)
	return b


static func panel(parent: Node, bg := PAPER, pad := 16, radius := 0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", surface(bg, bg, pad, radius))
	parent.add_child(p)
	return p


static func caption(parent: Node, value: String, color := INK, size := 15, wrap := true) -> Label:
	var l := Label.new()
	l.text = value
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_constant_override("line_spacing", 4)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = FILL
	parent.add_child(l)
	return l


static func paint(b: Button, bg: Color, fg: Color) -> void:
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var color := bg
		if state == "hover" or state == "pressed":
			color = bg.lerp(fg, 0.10)
		if state == "focus":
			b.add_theme_stylebox_override(state, surface(Color.TRANSPARENT, Color(fg, 0.35), 7))
		else:
			b.add_theme_stylebox_override(state, surface(color, color, 8))
		b.add_theme_color_override("font_" + ("" if state == "normal" else state + "_") + "color", Color(fg, 0.55 if state == "disabled" else 1.0))


static func action(parent: Node, value: String, callback: Callable, bg := FAINT, fg := BLUE, wrap := false) -> Button:
	var b := Button.new()
	b.text = value
	if wrap:
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.size_flags_horizontal = FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	paint(b, bg, fg)
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


static func viewport_box(parent: Node) -> BoxContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = FILL
	sc.size_flags_horizontal = FILL
	sc.follow_focus = true
	parent.add_child(sc)
	var content := box(sc, false, 13)
	content.size_flags_horizontal = FILL
	return content


static func clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
