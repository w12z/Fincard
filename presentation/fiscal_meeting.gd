class_name FiscalMeeting
extends Control

signal exit_requested

var content: VBoxContainer
var _flag := CountryFlag.new()
var _title: Label
var _country: Label
var _budget: Label
var _income: Label
var _opening_values := {}
var _current_values := {}
var _closing_values := {}
var _closing_year := false


class AnnualGDP extends Control:
	var points := PackedFloat64Array()

	func _init(history: Array[Dictionary], state: GameState, opening: float, closing: float) -> void:
		name = "AnnualGDP"
		custom_minimum_size = Vector2(360, 86)
		points.resize(state.turn_in_year + 1)
		points[0] = opening
		for entry in history:
			var i := int(entry.turn) - state.turn + state.turn_in_year
			if i > 0 and i < points.size():
				points[i] = entry.gdp
		for i in range(1, points.size()):
			if points[i] <= 0:
				points[i] = points[i - 1]
		points[-1] = closing
		tooltip_text = "年初至第 %d 回合末的 GDP" % state.turn

	func _draw() -> void:
		if points.size() < 2:
			return
		var low: float = Array(points).min()
		var high: float = Array(points).max()
		var span := maxf(high - low, maxf(1.0, high * 0.02))
		var mid := (high + low) * 0.5
		var ink := UiTheme.VERDIGRIS if points[-1] >= points[0] else UiTheme.CRIMSON
		draw_string(get_theme_default_font(), Vector2(6, 16), "年度 GDP 走势", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiTheme.MUTED)
		for y in [28.0, (size.y + 22) * 0.5, size.y - 6]:
			draw_line(Vector2(6, y), Vector2(size.x - 6, y), UiTheme.PANEL_BORDER)
		var previous := Vector2.ZERO
		for i in points.size():
			var x := 6 + i * (size.x - 12) / (points.size() - 1)
			var y := 28 + (0.5 - (points[i] - mid) / span) * (size.y - 34)
			var point := Vector2(x, y)
			if i > 0:
				draw_line(previous, point, ink, 2.5, true)
			draw_circle(point, 4 if i == points.size() - 1 else 2.5, ink, true, -1, true)
			previous = point


func observe(events: Array, sim: Simulation) -> void:
	for event: Event in events:
		match event.kind:
			Event.Kind.RUN_STARTED:
				_current_values = sim.scenario_db[event.params.scenario].indicators.duplicate()
				_opening_values = _current_values.duplicate()
				_closing_values.clear()
				_closing_year = false
			Event.Kind.YEAR_STARTED:
				_opening_values = _current_values.duplicate()
				_closing_values.clear()
				_closing_year = false
			Event.Kind.YEAR_ENDED:
				_closing_year = true
			Event.Kind.REWARD_OFFERED:
				# Freeze after annual triggers, before appointments change indicators.
				if _closing_year:
					_closing_values = _current_values.duplicate()
					_closing_year = false
			Event.Kind.INDICATOR_CHANGED:
				_current_values[event.params.indicator] = event.params.current


func show_agenda(controller: GameController, open_group: Callable, advance: Callable) -> void:
	var sim := controller.simulation
	content.add_child(rarity_strip(sim))
	content.add_child(_review(sim))
	var grid := GridContainer.new()
	grid.name = "Agenda"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 14)
	content.add_child(grid)
	var number := 0
	var groups := sim.state.pending_rewards
	for i in groups.size():
		if groups[i].type == Reward.Type.CARD:
			number += 1
		var item := _reward_tile(controller, groups[i], number)
		item.pressed.connect(open_group.bind(i))
		grid.add_child(item)
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 20)
	var hint := _label("未领取的提案可放弃并选一张牌移出牌组。" if number > 0 else "继续将放弃剩余选项。", 16, UiTheme.MUTED)
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(hint)
	var next := Button.new()
	next.text = "继续"
	next.theme_type_variation = "PrimaryButton"
	next.custom_minimum_size = Vector2(196, 46)
	next.pressed.connect(advance)
	footer.add_child(next)
	content.add_child(footer)


func _review(sim: Simulation) -> Control:
	var state := sim.state
	var opening := bool(state.flags.get("opening_setup", false))
	var bar := PanelContainer.new()
	bar.name = "AnnualReview"
	bar.add_theme_stylebox_override("panel", UiTheme.panel_style(Color("fffdf8ba"), UiTheme.PANEL_BORDER, 6, 1, 16))
	var summary := HBoxContainer.new()
	summary.add_theme_constant_override("separation", 20)
	bar.add_child(summary)
	var lead := VBoxContainer.new()
	lead.alignment = BoxContainer.ALIGNMENT_CENTER
	lead.custom_minimum_size.x = 184
	lead.add_child(_label("就职简报" if opening else "第 %d 财年回顾" % state.year, 22, UiTheme.INK))
	lead.add_child(_label("当前经济指标" if opening else "与年初相比", 15, UiTheme.MUTED))
	summary.add_child(lead)
	for id: StringName in [&"gdp", &"inflation", &"unemployment", &"confidence"]:
		if not state.indicators.has(id):
			continue
		summary.add_child(UiTheme.hairline(true, UiTheme.PANEL_BORDER))
		var item := VBoxContainer.new()
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var value := float(_closing_values.get(id, state.indicators[id]))
		item.add_child(_label(EconomyCalculation.short_name(id), 16, UiTheme.MUTED))
		item.add_child(_label(TextFormatter.fmt(snappedf(value, 0.01)) + EconomyCalculation.suffix(id), 24, UiTheme.INK))
		if not opening and _opening_values.has(id):
			var base := float(_opening_values[id])
			var delta := value - base
			var change := TextFormatter.signed(snappedf(delta, 0.01))
			if id in [&"inflation", &"unemployment"]:
				change += " 个百分点"
			item.add_child(_label(change, 15, EconomyForecast.change_color(sim, id, base, value)))
		summary.add_child(item)
	if not opening and _opening_values.has(&"gdp") and state.turn_in_year > 0:
		summary.add_child(AnnualGDP.new(state.gdp_history, state, _opening_values.gdp, _closing_values.get(&"gdp", state.indicators.gdp)))
	return bar


static func _reward_tile(controller: GameController, group: Dictionary, number: int) -> Button:
	var button := Button.new()
	var accent := UiTheme.ACCENT_DARK
	match group.type:
		Reward.Type.CARD:
			button.text = "领取卡牌奖励 %d" % number
		Reward.Type.AID:
			button.text = "领取援助奖励"
			accent = UiTheme.VERDIGRIS
		Reward.Type.CABINET:
			button.text = "任命内阁"
			accent = UiTheme.BRASS_INK
	button.custom_minimum_size = Vector2(0, 182)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 21)
	button.add_theme_font_override("font", UiTheme.card_title_font())
	for mode in ["normal", "hover", "pressed", "focus"]:
		var style := UiTheme.asymmetric_panel_style(UiTheme.BONE if mode == "normal" else Color("fff8e6"), UiTheme.PANEL_BORDER if mode == "normal" else accent, 1, 16, 2)
		style.border_width_left = 4
		style.content_margin_bottom = 145
		style.content_margin_top = 10
		button.add_theme_stylebox_override(mode, style)
	for color in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		button.add_theme_color_override(color, accent)
	var count := _label("%d 选 1   ›" % group.options.size(), 16, UiTheme.MUTED)
	button.add_child(count)
	count.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	count.position += Vector2(-18, 14)
	var options := HBoxContainer.new()
	options.add_theme_constant_override("separation", 12)
	button.add_child(options)
	options.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	options.offset_left = 18
	options.offset_right = -18
	options.offset_top = 48
	options.offset_bottom = -10
	for reward: Reward in group.options:
		var title := ""
		var picture: TextureRect
		var rarity := &""
		if reward.type == Reward.Type.CABINET:
			var cabinet: CabinetDef = controller.cabinets[reward.id]
			title = cabinet.display_name + " · " + cabinet.specialty
			rarity = cabinet.rarity
			picture = TextureRect.new()
			picture.texture = ArtAssets.texture("res://assets/portraits/%s.webp" % reward.id)
			picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		elif reward.type == Reward.Type.AID:
			title = controller.aids[reward.id].display_name
			picture = ArtAssets.card_picture(reward.id, 80)
		else:
			var card: CardDef = controller.cards[reward.id]
			title = card.display_name
			rarity = card.rarity
			picture = ArtAssets.card_picture(card.art_id if card.art_id != &"" else card.id, 80)
		var option := VBoxContainer.new()
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		options.add_child(option)
		picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
		option.add_child(picture)
		var caption := _label(title, 16, UiTheme.INK)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		option.add_child(caption)
		var line := ColorRect.new()
		line.custom_minimum_size.y = 3
		line.color = UiTheme.rarity_color(rarity) if rarity != &"" else accent
		option.add_child(line)
	UiTheme.ignore_mouse(count)
	UiTheme.ignore_mouse(options)
	return button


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
	_flag.custom_minimum_size = Vector2(100, 64)
	_flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_flag)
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

	var resources := HBoxContainer.new()
	resources.add_theme_constant_override("separation", 28)
	header.add_child(resources)
	resources.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(back)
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
	content.custom_minimum_size.x = 1160
	content.add_theme_constant_override("separation", 16)
	panel.add_child(content)
	resized.connect(_update_content_width)
	_update_content_width()


func _update_content_width() -> void:
	if content == null:
		return
	var target := clampf(size.x - 96.0, 640.0, 1160.0) if size.x > 0.0 else 1160.0
	if not is_equal_approx(content.custom_minimum_size.x, target):
		content.custom_minimum_size.x = target


func update_context(controller: GameController) -> void:
	var state := controller.simulation.state
	var year := state.year if state.flags.get("opening_setup", false) else state.year + 1
	var scenario: ScenarioDef = controller.scenarios.get(state.scenario_id)
	_country.text = scenario.display_name if scenario != null else "Fincard"
	_flag.setup(state.scenario_id)
	_title.text = "第 %d 财年会议" % year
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
	bar.custom_minimum_size.y = 30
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
		key.add_child(_label("%s %s" % [title, TextFormatter.fmt(weight)], 15, UiTheme.TEXT))
		legend.add_child(key)
		if weight > 0:
			var segment := ColorRect.new()
			segment.color = color
			segment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			segment.size_flags_stretch_ratio = weight
			bar.add_child(segment)
			var value := _label(TextFormatter.fmt(weight), 16, Color.WHITE if tier != &"legendary" else UiTheme.INK)
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			value.clip_text = true
			segment.add_child(value)
			value.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
