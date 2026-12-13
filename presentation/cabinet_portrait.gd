class_name CabinetPortrait
extends Button

var cabinet_id: StringName
var portrait: TextureRect
var rarity: StringName
var rarity_text: String


func setup(cabinet: CabinetDef, labels: Dictionary) -> void:
	cabinet_id = cabinet.id
	rarity = cabinet.rarity
	rarity_text = "［%s］" % TextFormatter.rarity_name(labels, rarity)
	theme_type_variation = "CabinetPortrait"
	custom_minimum_size = Vector2(54, 54)
	mouse_default_cursor_shape = Control.CURSOR_HELP
	var backgrounds := {
		"normal": Color("faf5ea"),
		"hover": Color("ffffff"),
		"pressed": Color("f2e8d6"),
		"focus": Color(0, 0, 0, 0),
	}
	for state in backgrounds:
		var color := UiTheme.rarity_color(rarity).lightened(0.22 if state == "normal" else 0.36)
		var style := UiTheme.asymmetric_panel_style(backgrounds[state], color, 5 if state == "normal" else 6, 0, 0)
		style.corner_radius_top_left = 4
		style.corner_radius_top_right = 12
		style.corner_radius_bottom_right = 5
		style.corner_radius_bottom_left = 10
		style.shadow_color = Color(color, 0.45 if state == "normal" else 0.65)
		style.shadow_size = 5 if state == "normal" else 7
		style.shadow_offset = Vector2(1, 2)
		add_theme_stylebox_override(state, style)
	pivot_offset = Vector2(27, 27)
	var tilt := -0.032 if (abs(hash(String(cabinet.id))) % 2 == 0) else 0.028
	rotation = tilt
	mouse_entered.connect(func() -> void: create_tween().tween_property(self, "rotation", 0.0, 0.14))
	mouse_exited.connect(func() -> void: create_tween().tween_property(self, "rotation", tilt, 0.14))
	var lines := PackedStringArray([cabinet.display_name])
	for effect in cabinet.modifiers:
		lines.append("· " + TextFormatter.effect_text(labels, effect))
	for trigger in cabinet.triggers:
		lines.append("· " + TextFormatter.trigger_text(labels, trigger))
	tooltip_text = "\n".join(lines)
	portrait = TextureRect.new()
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait.offset_left = 6
	portrait.offset_top = 6
	portrait.offset_right = -6
	portrait.offset_bottom = -6
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var path := "res://assets/portraits/%s.png" % cabinet.id
	if ResourceLoader.exists(path):
		portrait.texture = load(path)
	add_child(portrait)
	if portrait.texture == null:
		var placeholder := Label.new()
		placeholder.name = "NamePlaceholder"
		placeholder.text = cabinet.display_name
		placeholder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		placeholder.add_theme_font_size_override("font_size", 18)
		placeholder.add_theme_color_override("font_color", Color.WHITE)
		placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait.add_child(placeholder)


func _make_custom_tooltip(for_text: String) -> Object:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.panel_style(UiTheme.PANEL_BG, UiTheme.PANEL_BORDER, 18, 1, 24))
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	panel.add_child(content)
	var lines := for_text.split("\n", true, 1)
	var title := Label.new()
	title.text = lines[0]
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", UiTheme.ACCENT_DARK)
	content.add_child(title)
	var tier := Label.new()
	tier.text = rarity_text
	tier.add_theme_color_override("font_color", UiTheme.rarity_color(rarity))
	content.add_child(tier)
	if lines.size() > 1:
		var body := ImpactText.create(lines[1])
		body.custom_minimum_size.x = 320
		content.add_child(body)
	return panel
