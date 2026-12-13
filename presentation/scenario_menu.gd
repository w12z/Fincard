class_name ScenarioMenu
extends Control

signal country_selected(scenario_id: StringName)

var controller: GameController
var _country_buttons: Dictionary = {}
var _primary_button: Button
var _tutorial_button: Button
var _primary_flag: AspectRatioContainer
var _primary_goal: RichTextLabel


func setup(p_controller: GameController) -> void:
	controller = p_controller
	_build()
	resized.connect(_update_layout)
	_update_layout()


func _build() -> void:
	var heading := VBoxContainer.new()
	heading.position = Vector2(44, 34)
	heading.add_theme_constant_override("separation", 6)
	add_child(heading)
	var brand_row := HBoxContainer.new()
	brand_row.add_theme_constant_override("separation", 12)
	heading.add_child(brand_row)
	var accent := Panel.new()
	accent.custom_minimum_size = Vector2(6, 36)
	accent.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	accent.add_theme_stylebox_override("panel", UiTheme.asymmetric_panel_style(UiTheme.BRASS, UiTheme.BRASS, 0, 0, 0))
	brand_row.add_child(accent)
	var brand := _label("FINCARD", 40, UiTheme.INK)
	brand.add_theme_font_override("font", NarrativeText.FONT)
	brand_row.add_child(brand)
	heading.add_child(_label("国家经济档案", 16, UiTheme.MUTED))
	var primary: ScenarioDef = controller.scenarios.get(&"arcadia")
	if primary != null:
		_primary_button = _country_card(primary)
		add_child(_primary_button)
		_country_buttons[primary.id] = _primary_button
	var tutorial: ScenarioDef = controller.scenarios.get(&"example_country")
	if tutorial != null:
		_tutorial_button = _tutorial_card(tutorial)
		add_child(_tutorial_button)
		_country_buttons[tutorial.id] = _tutorial_button


func _attach_dossier_motion(button: Button, dossier: Control, sheet: UiTheme.Sheet, rest_angle: float) -> void:
	dossier.rotation = rest_angle
	button.resized.connect(func() -> void: dossier.pivot_offset = button.size * 0.5)
	button.mouse_entered.connect(func() -> void:
		sheet.hovered = true
		sheet.queue_redraw()
		dossier.pivot_offset = button.size * 0.5
		var tween := dossier.create_tween().set_parallel(true)
		tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(dossier, "rotation", 0.0, 0.18)
		tween.tween_property(dossier, "scale", Vector2(1.02, 1.02), 0.18)
	)
	button.mouse_exited.connect(func() -> void:
		sheet.hovered = false
		sheet.queue_redraw()
		var tween := dossier.create_tween().set_parallel(true)
		tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(dossier, "rotation", rest_angle, 0.18)
		tween.tween_property(dossier, "scale", Vector2.ONE, 0.18)
	)


func _country_card(scenario: ScenarioDef) -> Button:
	var button := Button.new()
	button.theme_type_variation = "CountryButton"
	button.name = "ArcadiaEntry"
	button.set_meta("scenario_id", scenario.id)
	var dossier := Control.new()
	dossier.set_anchors_preset(Control.PRESET_FULL_RECT)
	button.add_child(dossier)
	var sheet := UiTheme.sheet(dossier, "paper", 30.0, UiTheme.BRASS, Color(0.11, 0.14, 0.19, 0.28))
	sheet.base = Color("fdf9f1")
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	dossier.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	margin.add_child(content)
	_primary_flag = CountryFlag.create(scenario.id, 136)
	content.add_child(_primary_flag)
	var badge := _label("危机  /  逆境复苏", 14, UiTheme.CRIMSON)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	content.add_child(badge)
	var title := _label(scenario.display_name, 28, UiTheme.TEXT)
	title.add_theme_font_override("font", NarrativeText.FONT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(title)
	_primary_goal = ImpactText.create(scenario.goal.description, UiTheme.MUTED, 16)
	_primary_goal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_primary_goal.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(_primary_goal)
	var footer_row := HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 12)
	content.add_child(footer_row)
	var details := _label("%d 年任期  ·  %d 张初始牌" % [scenario.goal.deadline_years, scenario.starting_deck.size()], 14, UiTheme.MUTED)
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_row.add_child(details)
	var enter := _label("查看国家档案  →", 17, UiTheme.PRUSSIAN)
	footer_row.add_child(enter)
	UiTheme.ignore_mouse(dossier)
	_attach_dossier_motion(button, dossier, sheet, -0.012)
	button.pressed.connect(func() -> void: country_selected.emit(scenario.id))
	return button


func _tutorial_card(scenario: ScenarioDef) -> Button:
	var button := Button.new()
	button.name = "TutorialEntry"
	button.set_meta("scenario_id", scenario.id)
	button.theme_type_variation = "CountryButton"
	var dossier := Control.new()
	dossier.set_anchors_preset(Control.PRESET_FULL_RECT)
	button.add_child(dossier)
	var sheet := UiTheme.sheet(dossier, "paper", 20.0, UiTheme.PRUSSIAN, Color(0.11, 0.14, 0.19, 0.24))
	sheet.base = Color("faf7ef")
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 18)
	dossier.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	margin.add_child(row)
	var flag := CountryFlag.create(scenario.id, 64)
	flag.custom_minimum_size.x = 90
	flag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(flag)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 6)
	row.add_child(content)
	content.add_child(_label("新手体验关卡", 15, UiTheme.PRUSSIAN))
	content.add_child(_label(scenario.display_name.split(" · ")[0], 21, UiTheme.TEXT))
	content.add_child(_label("查看档案  →", 14, UiTheme.MUTED))
	UiTheme.ignore_mouse(dossier)
	_attach_dossier_motion(button, dossier, sheet, 0.016)
	button.pressed.connect(func() -> void: country_selected.emit(scenario.id))
	return button


func _update_layout() -> void:
	var edge := 40.0 if size.x >= 1050 else 24.0
	if _tutorial_button != null:
		_tutorial_button.size = Vector2(minf(360, size.x - edge * 2), 140)
		_tutorial_button.position = size - _tutorial_button.size - Vector2(edge, edge)
	if _primary_button != null:
		_primary_button.size = Vector2(minf(620, size.x - edge * 2), clampf(size.y - 340, 240, 480))
		_primary_button.position = (size - _primary_button.size) / 2
		if _tutorial_button != null and _primary_button.get_rect().intersects(_tutorial_button.get_rect().grow(24)):
			_primary_button.position.y = _tutorial_button.position.y - 24 - _primary_button.size.y
		_primary_flag.custom_minimum_size.y = clampf(size.y - 640, 48, 140)
		_primary_goal.visible = size.y >= 760


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
