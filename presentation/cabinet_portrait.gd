class_name CabinetPortrait
extends Button

var cabinet_id: StringName
var portrait: TextureRect
var rarity: StringName
var rarity_text: String
var _base_tip: String
var _counter: Label
var _flash: Tween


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
	mouse_entered.connect(func() -> void:
		if not UiTheme.reduced_motion:
			create_tween().tween_property(self, "rotation", 0.0, 0.14)
	)
	mouse_exited.connect(func() -> void:
		if not UiTheme.reduced_motion:
			create_tween().tween_property(self, "rotation", tilt, 0.14)
	)
	_base_tip = cabinet.display_name + " · " + cabinet.specialty + "\n" + cabinet.rule_text
	tooltip_text = _base_tip
	portrait = TextureRect.new()
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait.offset_left = 6
	portrait.offset_top = 6
	portrait.offset_right = -6
	portrait.offset_bottom = -6
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.texture = ArtAssets.texture("res://assets/portraits/%s.webp" % cabinet.id)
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


func show_contribution(stats: Dictionary, pulse: bool) -> void:
	var count := int(stats.get("count", 0))
	tooltip_text = _base_tip + "\n\n本届生效 %d 次\n%s\n点击查看内阁贡献" % [count, CabinetRules.summary(stats)]
	if count < 1:
		return
	if not _counter:
		_counter = Label.new()
		_counter.name = "ContributionCount"
		_counter.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_counter.add_theme_font_size_override("font_size", 13)
		_counter.add_theme_color_override("font_color", Color.WHITE)
		_counter.add_theme_stylebox_override("normal", UiTheme.panel_style(UiTheme.VERDIGRIS, UiTheme.PARCHMENT, 2, 1, 0))
		_counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_counter.custom_minimum_size.x = 20
		add_child(_counter)
		_counter.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_counter.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_counter.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_counter.text = str(count)
	if pulse and not UiTheme.reduced_motion:
		if _flash and _flash.is_valid():
			_flash.kill()
		_flash = create_tween().set_parallel()
		portrait.modulate = Color(1.55, 1.45, 1.2)
		_flash.tween_property(portrait, "modulate", Color.WHITE, 0.52)
		_counter.pivot_offset = _counter.size / 2.0
		_counter.scale = Vector2.ONE * 1.38
		_flash.tween_property(_counter, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
