class_name FiscalMeeting
extends Control

signal exit_requested

var content: VBoxContainer
var _title: Label
var _country: Label
var _budget: Label
var _income: Label


func _init() -> void:
	name = "FiscalMeeting"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	UiTheme.add_living_backdrop(self)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 36)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 20)
	margin.add_child(page)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	page.add_child(header)
	var heading := VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	_country = _label("", 15, UiTheme.BRASS_INK)
	heading.add_child(_country)
	_title = _label("", 34, UiTheme.INK)
	_title.add_theme_font_override("font", UiTheme.display_font())
	heading.add_child(_title)
	var back := Button.new()
	back.text = "返回菜单"
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func() -> void: exit_requested.emit())
	header.add_child(back)
	var resources := HBoxContainer.new()
	resources.add_theme_constant_override("separation", 28)
	page.add_child(resources)
	_budget = _label("", 17, UiTheme.WARNING)
	_income = _label("", 17, UiTheme.POSITIVE)
	resources.add_child(_budget)
	resources.add_child(_income)
	page.add_child(UiTheme.hairline(false, Color(0.11, 0.14, 0.19, 0.16)))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var padding := MarginContainer.new()
	padding.add_theme_constant_override("margin_top", 16)
	padding.add_theme_constant_override("margin_bottom", 16)
	center.add_child(padding)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.empty_style())
	padding.add_child(panel)
	content = VBoxContainer.new()
	content.name = "Rewards"
	content.custom_minimum_size.x = 960
	content.add_theme_constant_override("separation", 16)
	panel.add_child(content)
	resized.connect(_update_content_width)
	_update_content_width()


func _update_content_width() -> void:
	if content == null:
		return
	var target := clampf(size.x - 96.0, 640.0, 960.0) if size.x > 0.0 else 960.0
	if not is_equal_approx(content.custom_minimum_size.x, target):
		content.custom_minimum_size.x = target


func update_context(controller: GameController) -> void:
	var state := controller.simulation.state
	var year := state.year if state.flags.get("opening_setup", false) else state.year + 1
	var scenario: ScenarioDef = controller.scenarios.get(state.scenario_id)
	_country.text = scenario.display_name if scenario != null else "Fincard"
	_title.text = "第 %d 财年 · 财年会议" % year
	_budget.text = "预算余额 %d" % state.budget
	_income.text = "年度收入 %d" % controller.simulation.annual_income()


static func rarity_strip(sim: Simulation) -> Control:
	var strip := VBoxContainer.new()
	strip.add_theme_constant_override("separation", 8)
	var legend := HBoxContainer.new()
	legend.add_theme_constant_override("separation", 18)
	legend.add_child(_label("稀有度权重", 16, UiTheme.INK))
	strip.add_child(legend)
	var bar := HBoxContainer.new()
	bar.custom_minimum_size.y = 9
	bar.add_theme_constant_override("separation", 2)
	strip.add_child(bar)
	var weights := PackedStringArray()
	for tier: StringName in [&"common", &"rare", &"legendary"]:
		var title: String = {&"common": "普通", &"rare": "稀有", &"legendary": "传奇"}[tier]
		var weight := sim.rarity_weight(tier)
		var color := UiTheme.rarity_color(tier)
		weights.append("%s %s" % [title, TextFormatter.fmt(weight)])
		var key := HBoxContainer.new()
		key.add_child(_label("●", 14, color))
		key.add_child(_label(title, 15, UiTheme.TEXT))
		legend.add_child(key)
		if weight > 0:
			var segment := ColorRect.new()
			segment.color = color
			segment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			segment.size_flags_stretch_ratio = weight
			bar.add_child(segment)
	UiTheme.ignore_mouse(strip)
	strip.mouse_filter = Control.MOUSE_FILTER_PASS
	strip.tooltip_text = "稀有度权重  " + "  ·  ".join(weights)
	return strip


static func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
