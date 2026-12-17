class_name ScenarioMenu
extends Control

signal country_selected(scenario_id: StringName)
signal resume_requested

var controller: GameController
var _country_buttons: Dictionary = {}
var _primary_button: Button
var _tutorial_button: Button
var _resume_button: Button
var _primary_flag: AspectRatioContainer
var _opening: Label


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
	brand.add_theme_font_override("font", UiTheme.brand_font())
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
	if controller.has_save():
		_resume_button = _resume_card(controller.save_info())
		add_child(_resume_button)


func _resume_card(info: Dictionary) -> Button:
	var button := Button.new()
	button.name = "ResumeRun"
	button.theme_type_variation = "CountryButton"
	var dossier := Control.new()
	dossier.set_anchors_preset(Control.PRESET_FULL_RECT)
	button.add_child(dossier)
	var sheet := UiTheme.sheet(dossier, "paper", 20, UiTheme.VERDIGRIS, Color(0.11, 0.14, 0.19, 0.20))
	sheet.base = Color("f9f7ee")
	var content := VBoxContainer.new()
	dossier.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 19)
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 7)
	if info.is_empty():
		button.disabled = true
		content.add_child(_label("无法继续游戏", 19, UiTheme.CRIMSON))
		var reason := _label(controller.save_error, 15, UiTheme.MUTED)
		reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(reason)
	else:
		var scenario: ScenarioDef = controller.scenarios[info.scenario]
		var stamp := "开局会议" if info.turn == 0 else "第 %d 财年  ·  第 %d 回合" % [info.year, info.turn]
		content.add_child(_label("自动存档  /  " + stamp, 15, UiTheme.MUTED))
		var title := _label(scenario.display_name.split(" · ")[0], 22, UiTheme.TEXT)
		title.add_theme_font_override("font", UiTheme.card_title_font())
		content.add_child(title)
		content.add_child(_label("继续游戏  →", 17, UiTheme.VERDIGRIS))
		button.pressed.connect(func(): resume_requested.emit())
		_attach_dossier_motion(button, dossier, sheet, -0.012)
	UiTheme.ignore_mouse(dossier)
	return button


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
	sheet.base = Color("fefcf6")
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
	var badge := _label("白鹭湾  /  蓝单往事", 14, UiTheme.CRIMSON)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	content.add_child(badge)
	var title := _label(scenario.display_name, 28, UiTheme.TEXT)
	title.add_theme_font_override("font", UiTheme.display_font())
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(title)
	_opening = NarrativeText.create(scenario.description, UiTheme.TEXT, 16)
	_opening.add_theme_constant_override("line_spacing", 7)
	_opening.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_opening.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(_opening)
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
	var tutorial_title := _label(scenario.display_name.split(" · ")[0], 21, UiTheme.TEXT)
	tutorial_title.add_theme_font_override("font", UiTheme.card_title_font())
	content.add_child(tutorial_title)
	content.add_child(_label("查看档案  →", 14, UiTheme.MUTED))
	UiTheme.ignore_mouse(dossier)
	_attach_dossier_motion(button, dossier, sheet, 0.016)
	button.pressed.connect(func() -> void: country_selected.emit(scenario.id))
	return button


func _update_layout() -> void:
	var edge := 40.0 if size.x >= 1050 else 24.0
	var entry_width := minf(360, (size.x - edge * 3) / 2.0) if _resume_button != null else minf(360, size.x - edge * 2)
	if _resume_button != null:
		_resume_button.size = Vector2(entry_width, 140)
		_resume_button.position = Vector2(edge, size.y - edge - _resume_button.size.y)
	if _tutorial_button != null:
		_tutorial_button.size = Vector2(entry_width, 140)
		_tutorial_button.position = size - _tutorial_button.size - Vector2(edge, edge)
	if _primary_button != null:
		_primary_button.size = Vector2(minf(620, size.x - edge * 2), clampf(size.y - 340, 240, 480))
		_primary_button.position = (size - _primary_button.size) / 2
		if _tutorial_button != null and _primary_button.get_rect().intersects(_tutorial_button.get_rect().grow(24)):
			_primary_button.position.y = _tutorial_button.position.y - 24 - _primary_button.size.y
		_primary_flag.custom_minimum_size.y = clampf(size.y - 640, 48, 140)
		_opening.visible = size.y >= 760


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
