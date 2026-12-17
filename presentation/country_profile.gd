class_name CountryProfile
extends Control

signal start_requested(scenario_id: StringName)
signal back_requested

const GoalBar := preload("res://presentation/goal_bar.gd")
const ROUTINE_REWARD_EVENTS: Array[StringName] = [
	&"arcadia_ev_recovery_institutions",
	&"arcadia_ev_recovery_support",
	&"arcadia_ev_recovery_mobilization",
]

var controller: GameController
var scenario: ScenarioDef
var _confirm_button: Button
var _back_button: Button
var _guide_button: Button
var _columns: BoxContainer
var _guide: VBoxContainer
var _sheet: Control
var _scroll: ScrollContainer
var _confirmed := false


func setup(p_controller: GameController, scenario_id: StringName) -> void:
	controller = p_controller
	scenario = controller.scenarios.get(scenario_id)
	if scenario == null:
		back_requested.emit()
		return
	_build()
	resized.connect(_update_columns)
	_update_columns()
	_back_button.grab_focus()


func _build() -> void:
	_sheet = Control.new()
	add_child(_sheet)
	var paper := UiTheme.sheet(_sheet, "paper", 38, UiTheme.BRASS)
	paper.base = Color("fffdf8")
	paper.texture = null
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 40)
	_sheet.add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 24)
	margin.add_child(root)
	var mast := HBoxContainer.new()
	mast.add_theme_constant_override("separation", 20)
	root.add_child(mast)
	var flag := CountryFlag.create(scenario.id, 74)
	flag.custom_minimum_size.x = 120
	flag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	mast.add_child(flag)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mast.add_child(titles)
	titles.add_child(_text("FINCARD   /   国家概况", 16, UiTheme.BRASS_INK))
	var heading := _text(scenario.display_name, 36, UiTheme.INK)
	heading.add_theme_font_override("font", UiTheme.display_font())
	titles.add_child(heading)
	var term := _text("%d 年任期" % scenario.goal.deadline_years, 20, UiTheme.MUTED)
	term.autowrap_mode = TextServer.AUTOWRAP_OFF
	term.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	mast.add_child(term)
	root.add_child(UiTheme.hairline(false, Color(UiTheme.INK, 0.2)))
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_scroll)
	_columns = BoxContainer.new()
	_columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_columns.add_theme_constant_override("separation", 42)
	_scroll.add_child(_columns)
	var left := _column(_columns)
	left.size_flags_stretch_ratio = 0.92
	var art_id := &"arcadia_ev_market_flourish" if scenario.id == &"arcadia" else &"starter_export"
	var illustration := ArtAssets.event_picture(art_id, 220)
	if illustration != null:
		illustration.modulate.a = 0.78
		left.add_child(illustration)
	var story := NarrativeText.create(scenario.description, UiTheme.TEXT, 21)
	story.add_theme_constant_override("line_spacing", 9)
	left.add_child(story)
	_build_targets(_column(_columns))
	root.add_child(UiTheme.hairline(false, Color(UiTheme.INK, 0.18)))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 16)
	root.add_child(actions)
	_back_button = Button.new()
	_back_button.text = "←  返回主界面"
	_back_button.tooltip_text = "Esc"
	_back_button.pressed.connect(func(): back_requested.emit())
	actions.add_child(_back_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(spacer)
	_guide_button = Button.new()
	_guide_button.name = "RouteGuide"
	_guide_button.text = "路线指导  ·  含剧透"
	_guide_button.toggle_mode = true
	_guide_button.toggled.connect(_toggle_guide)
	actions.add_child(_guide_button)
	_confirm_button = Button.new()
	_confirm_button.text = "开始执政  →"
	_confirm_button.theme_type_variation = "PrimaryButton"
	_confirm_button.material = UiTheme.button_sheen_material()
	_confirm_button.custom_minimum_size = Vector2(212, 54)
	_confirm_button.pressed.connect(_confirm)
	actions.add_child(_confirm_button)


func _build_targets(parent: VBoxContainer) -> void:
	var goal := scenario.goal
	var headline := HBoxContainer.new()
	parent.add_child(headline)
	var title := _text("阶段目标" if not goal.review.is_empty() else "任期目标", 25, UiTheme.INK)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	headline.add_child(title)
	var deadline := "第 %d 回合末" % int(goal.review.turn) if not goal.review.is_empty() else "第 %d 回合起" % (goal.after_turn + 1)
	var time := _text(deadline, 18, UiTheme.BRASS_INK)
	time.autowrap_mode = TextServer.AUTOWRAP_OFF
	time.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	headline.add_child(time)

	# Use the same goals, tolerances and bar scale as the live table. No run or
	# annual reward is created just to look at a country.
	var opening := GameState.new()
	opening.indicators = scenario.indicators.duplicate()
	var marks := GoalBar.marks_for(goal, controller.labels, opening, controller.simulation.economy)
	for id in [&"gdp", &"unemployment", &"confidence", &"inflation"]:
		var mark: Dictionary = marks.get(id, {})
		if mark.get("goals", []).is_empty():
			continue
		var value := float(scenario.indicators[id])
		var group := VBoxContainer.new()
		group.name = "Target_" + String(id)
		group.add_theme_constant_override("separation", 11)
		parent.add_child(group)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 14)
		group.add_child(line)
		var name_label := _text(EconomyCalculation.SHORT_NAMES[id], 21, UiTheme.INK)
		name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		line.add_child(name_label)
		var met := bool(mark.met)
		var number := _text(TextFormatter.fmt(value) + EconomyCalculation.suffix(String(id)), 22, UiTheme.POSITIVE if met else UiTheme.ACCENT_DARK)
		number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(number)
		var threshold: Dictionary = mark.goals[0]
		var rule := "%s %s%s" % ["≥" if threshold.above else "≤", TextFormatter.fmt(threshold.value), EconomyCalculation.suffix(String(id))]
		var badge := _text(("✓  " if met else "目标  ") + rule, 17, UiTheme.POSITIVE if met else UiTheme.MUTED)
		badge.autowrap_mode = TextServer.AUTOWRAP_OFF
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.add_child(badge)
		var bar := GoalBar.new()
		bar.custom_minimum_size.y = 16
		group.add_child(bar)
		bar.display(id, value, mark)
		group.mouse_filter = Control.MOUSE_FILTER_PASS
		group.tooltip_text = threshold.text
		for loss in mark.losses:
			group.tooltip_text += "\n危机线  " + loss.text
	var key := HBoxContainer.new()
	key.add_theme_constant_override("separation", 26)
	parent.add_child(key)
	for item in [["待达标", UiTheme.ACCENT_DARK], ["已达标", UiTheme.POSITIVE], ["危机线", UiTheme.NEGATIVE]]:
		var text := _text("●  " + item[0], 16, item[1])
		text.autowrap_mode = TextServer.AUTOWRAP_OFF
		key.add_child(text)


func _toggle_guide(open: bool) -> void:
	_scroll.scroll_vertical = 0
	_columns.visible = not open
	_guide_button.text = "收起路线指导" if open else "路线指导  ·  含剧透"
	if open:
		_guide = _column(_scroll)
		_guide.name = "GuideContent"
		_build_guide(_guide)
	else:
		_scroll.remove_child(_guide)
		_guide.queue_free()
		_guide = null
		_guide_button.grab_focus()


func _build_guide(parent: VBoxContainer) -> void:
	var goal := scenario.goal
	var review := goal.review
	var labels := controller.labels
	parent.add_child(_text("路线指导", 25, UiTheme.ACCENT_DARK))
	parent.add_child(_text(goal.description, 18, UiTheme.TEXT))
	if not review.is_empty():
		var plans := {"construction": "铺开在建项目，集中验收", "employment": "改善就业和信心，带动消费", "fiscal": "交替推进政策与投资，完成清算"}
		for route in scenario.recovery_routes:
			parent.add_child(_text("%s    ·    %s" % [scenario.recovery_routes[route], plans.get(route, "")], 18, UiTheme.TEXT))
		parent.add_child(_text("评审后保留原有牌组、内阁与财政状态。选定路线后至评审前，首次触及危机线由议会托管，评审后必须改革。", 17, UiTheme.MUTED))
		for key in ["arc_boom", "arc_reform"]:
			var branch: Dictionary = review[key]
			var targets := PackedStringArray()
			if branch.has("gdp_multiplier"):
				targets.append("GDP ≥ 评审时的 %s 倍（向上取整）" % TextFormatter.fmt(branch.gdp_multiplier))
			for raw in branch.conditions:
				targets.append(TextFormatter.condition_text(labels, Condition.from_dict(raw)))
			parent.add_child(_text("%s    ·    %s" % [branch.description, "、".join(targets)], 18, UiTheme.POSITIVE))
	parent.add_child(_text("关键日程", 22, UiTheme.BRASS_INK))
	var dates := scenario.scheduled_events.keys()
	dates.sort()
	for turn in dates:
		if not review.is_empty() and turn >= int(review.turn):
			break
		var id: StringName = scenario.scheduled_events[turn]
		if id in ROUTINE_REWARD_EVENTS:
			continue
		var event: EconomyEventDef = controller.events.get(id)
		if event:
			var phase := "末" if scenario.scheduled_event_phases.get(turn) == &"turn_end" else "初"
			parent.add_child(_text("第 %d 回合%s    /    %s" % [turn, phase, event.title], 17, UiTheme.TEXT))
	if not review.is_empty():
		parent.add_child(_text("第 %d 回合末    /    议会评审\n第 %d 回合末    /    联邦终审" % [int(review.turn), goal.after_turn + 1], 17, UiTheme.TEXT))
	parent.add_child(_text("危机线与开局资料", 22, UiTheme.BRASS_INK))
	var risks := PackedStringArray()
	for condition in goal.loss_conditions:
		risks.append(TextFormatter.condition_text(labels, condition))
	parent.add_child(_text("、".join(risks), 17, UiTheme.NEGATIVE))
	parent.add_child(_text("除临时托管外，触线立即下台。任期届满仍未达标也会失败。" if not review.is_empty() else "触线立即下台，任期届满仍未达标也会失败。", 17, UiTheme.MUTED))
	var values := PackedStringArray()
	for id in scenario.indicators:
		values.append("%s %s%s" % [TextFormatter.indicator(labels, id), TextFormatter.fmt(scenario.indicators[id]), EconomyCalculation.suffix(String(id))])
	parent.add_child(_text("  ·  ".join(values), 17, UiTheme.TEXT))
	parent.add_child(_text("每年预算 %d  ·  预算结转 %d%%  ·  初始提案 %d 份" % [scenario.annual_income, roundi(float(controller.rules.get("budget_retention", 0.5)) * 100), scenario.starting_deck.size()], 17, UiTheme.MUTED))


func _confirm() -> void:
	if _confirmed:
		return
	_confirmed = true
	_confirm_button.disabled = true
	start_requested.emit(scenario.id)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not _confirmed:
		get_viewport().set_input_as_handled()
		if _guide_button.button_pressed:
			_guide_button.button_pressed = false
		else:
			back_requested.emit()


func _update_columns() -> void:
	if _columns != null:
		_sheet.size = Vector2(minf(1380, size.x - 64), minf(750, size.y - 116))
		_sheet.position = (size - _sheet.size) * 0.5
		_columns.vertical = _sheet.size.x < 1000


func _column(parent: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 24)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	return column


func _text(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
