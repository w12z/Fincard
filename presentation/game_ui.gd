class_name GameUI
extends Control

signal exit_requested

const LOG_LIMIT := 1000
const PACE_PATH := "user://pace.cfg"
const UNSET_SIGNATURE := "__unset__"
const CARD_FLIGHT_DURATION := 0.2
const CARD_FLIGHT_SETTLE_FRAMES := 4
const CARD_FLIGHT_TILT := 0.05
const CHIP_HOLD_SECONDS := 1.4
const CHIP_FADE_SECONDS := 0.5
const STUCK_TIMEOUT_MS := 8000
const MOTION_Z := 100
const MODAL_Z := 200
const PlayFeedbackScript := preload("res://presentation/play_feedback.gd")
const ChainFeedbackScript := preload("res://presentation/chain_feedback.gd")
const ComboBar := preload("res://presentation/combo_bar.gd")
const OfficeSurface := preload("res://presentation/office_surface.gd")
const GoalBar := preload("res://presentation/goal_bar.gd")
const InterludeOverlayScript := preload("res://presentation/interlude_overlay.gd")


## Each driver has its own row. The common zero and scale compare opposing effects.
class TermBar extends Control:
	signal activated
	const ROW := 24.0
	var terms: Array = []
	var total := 0.0
	var _hover := -1

	func _init() -> void:
		custom_minimum_size = Vector2(0, 32)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tooltip_text = "增长构成"
		mouse_exited.connect(func() -> void:
			_hover = -1
			queue_redraw()
		)

	func set_terms(p_terms: Array, p_total: float) -> void:
		terms = p_terms
		total = p_total
		custom_minimum_size.y = ROW * (terms.size() + 1)
		tooltip_text = _tooltip_for(-1)
		_hover = -1
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			var index := floori(event.position.y / ROW)
			if index != _hover:
				_hover = index
				tooltip_text = _tooltip_for(index)
				queue_redraw()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			activated.emit()
			accept_event()

	func _tooltip_for(index: int) -> String:
		if index < 0 or index >= terms.size():
			return "增长率 %s%%" % TextFormatter.signed(total)
		var term: Dictionary = terms[index]
		return "%s %s\n%s" % [term["title"], TextFormatter.signed(float(term["value"])), str(term.get("detail", ""))]

	func _draw() -> void:
		var span := maxf(absf(total), 0.001)
		for term: Dictionary in terms:
			span = maxf(span, absf(term["value"]))
		var half := (size.x - 104.0) * 0.5
		var zero := size.x - half - 5.0
		for i in terms.size() + 1:
			var sum_row := i == terms.size()
			var y := (i + 0.5) * ROW
			var amount := total if sum_row else float(terms[i]["value"])
			var title := "净增长" if sum_row else String(terms[i]["title"])
			if sum_row:
				draw_line(Vector2(0, i * ROW), Vector2(size.x, i * ROW), UiTheme.PANEL_BORDER)
			if i == _hover:
				draw_rect(Rect2(0, i * ROW, size.x, ROW), Color(UiTheme.BRASS, 0.12))
			draw_string(get_theme_default_font(), Vector2(0, y + 5), title, HORIZONTAL_ALIGNMENT_LEFT, 96, 15, UiTheme.INK)
			draw_line(Vector2(zero - half, y), Vector2(zero + half, y), UiTheme.PANEL_BORDER, 1)
			var width := half * amount / span
			var color := UiTheme.POSITIVE if amount >= 0 else UiTheme.NEGATIVE
			draw_rect(Rect2(zero + minf(width, 0), y - 5, absf(width), 10), color)
		draw_line(Vector2(zero, 2), Vector2(zero, size.y - 2), UiTheme.MUTED, 1.5)


class TurnTrack extends Control:
	var turn: int
	var count: int

	func update_turn(current: int, turns: int) -> void:
		turn = current
		count = turns
		tooltip_text = "回合 %d/%d" % [current, turns]
		queue_redraw()

	func _draw() -> void:
		var width := size.x / maxf(1, count)
		for i in count:
			var p := Vector2((i + 0.5) * width, size.y * 0.5)
			var radius := minf(width * 0.32, 5.0)
			draw_circle(p, radius, UiTheme.BRASS_INK if i < turn else UiTheme.MUTED, i < turn, -1.0 if i < turn else 1.2, true)
			if i == turn - 1:
				draw_circle(p, radius + 2.5, UiTheme.BRASS, false, 1.5, true)


## Brass pressure dial for the ledger strip.
class Dial extends Control:
	var value := 0.0
	var color := Color("c6923a")

	func _init() -> void:
		custom_minimum_size = Vector2(34, 20)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_value(p_value: float, p_color: Color) -> void:
		value = clampf(p_value, 0.0, 1.0)
		color = p_color
		queue_redraw()

	func _draw() -> void:
		var center := Vector2(size.x * 0.5, size.y - 2.0)
		var radius := minf(size.x * 0.5, size.y) - 3.0
		draw_arc(center, radius, PI, TAU, 24, UiTheme.MUTED, 1.5, true)
		draw_arc(center, radius, PI * 1.375, PI * 1.625, 12, UiTheme.POSITIVE, 3.0, true)
		var angle := PI + value * PI
		draw_line(center, center + Vector2(cos(angle), sin(angle)) * (radius - 1.0), color, 2.0, true)
		draw_circle(center, 2.0, color)


## Balance beam for political stability.
class Balance extends Control:
	var tilt := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(34, 20)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_tilt(p_tilt: float) -> void:
		tilt = clampf(p_tilt, -1.0, 1.0)
		queue_redraw()

	func _draw() -> void:
		var base := Vector2(size.x * 0.5, size.y - 2.0)
		var top := Vector2(size.x * 0.5, 4.0)
		draw_line(base, top, UiTheme.MUTED, 2.0, true)
		draw_line(base - Vector2(7, 0), base + Vector2(7, 0), UiTheme.MUTED, 2.0, true)
		var arm := Vector2(size.x * 0.42, 0.0).rotated(tilt * 0.35)
		draw_line(top - arm, top + arm, UiTheme.BRASS, 2.0, true)
		draw_circle(top - arm, 2.5, UiTheme.BRASS)
		draw_circle(top + arm, 2.5, UiTheme.BRASS)


const TYPE_LABELS := {
	Reward.Type.CARD: "新卡牌",
	Reward.Type.CABINET: "任命内阁",
	Reward.Type.AID: "申请援助",
}

var controller: GameController
var _state: GameState
var _game_page: MarginContainer
var _meeting_page: FiscalMeeting

var _header: HBoxContainer
var _goal_box: VBoxContainer
var _goal_section: Control
var _goal_button: Button
var _statuses_box: VBoxContainer
var _indicators_box: VBoxContainer
var _effect_icons: Container
var _cabinets_box: HBoxContainer
var _cabinet_bar: PanelContainer
var _aids_box: HBoxContainer
var _aids_title: Label
var _desk_inset: MarginContainer
var _hand_box: Control
var _hand_scroll: ScrollContainer
var _draw_pile: CardPileView
var _discard_pile: CardPileView
var _pile_motion: CardPileMotion
var _pile_motion_active := false
var _pending_pile_batch: Dictionary = {}
var _manual_play_orders: Array[int] = []
var _played_table: CardTable
var _gdp_timeline: GdpTimeline
var remember_pace := false
var _fast_play := false
var _fast_settlement := false
var _save_notice: Label
var _cabinet_report: CabinetLedger
var _ledger_button: Button
var _cabinet_counts := {}
var _decree_board: OfficeSurface
var _combo_bar: ComboBar
var _deck_label: Label
var _end_turn_button: Button
var _log: RichTextLabel
var _sidebar: VBoxContainer
var _sidebar_button: Button
var _forecast: RichTextLabel
var _forecast_next: GameState
var _growth_bar: TermBar
var _forecast_change: ForecastChangePanel
var _pending_forecast_change: Dictionary = {}
var _calculation_map: CalculationMap
var _parameters: RichTextLabel
var _overlay_root: CenterContainer
var _overlay_scrim: ColorRect
var _overlay_was_visible := false
var _overlay_tween: Tween
var enable_interludes: bool = false
var _interlude_overlay: InterludeOverlay
var _interlude_active: bool = false
var _shown_interludes: Dictionary = {}
var _overlay_scroll: ScrollContainer
var _overlay_box: VBoxContainer
var _overlay_panel: PanelContainer
var _flight_layer: Control
var _effect_feedback: EffectFeedback
var _impact_layer: PlayFeedbackScript
var _announced_effects := {}
var _announced_cabinets := {}
var _announced_aids := {}
var _amount_tweens := {}
var _last_budget := NAN
var _last_political := NAN
var _busy_since := -1
var _pending_effect_feedback: Array[Dictionary] = []
var _turn_settlement: TurnSettlement
var _settlement_active := false
var _presentation_generation := 0
var _cleared_turn := -1

var _flight_card: CardButton
var _flight_target: Control
var _flight_tween: Tween
var _flight_active: bool = false
var _flight_generation: int = 0
var _automatic_flights: Array[Dictionary] = []

var _log_lines: Array[String] = []
var _number_choices: Array[Button] = []
var _reward_group_index: int = -1

var _year_label: Label
var _turn_track: TurnTrack
var _budget_amount: ResourceAmount
var _political_amount: ResourceAmount
var _cashflow_cell: Control
var _cashflow_value: Label
var _inflation_cell: Control
var _inflation_value: Label
var _inflation_gauge: Dial
var _stability_cell: Control
var _stability_value: Label
var _stability_gauge: Balance
var _hover_cache := {}
var _hover_cache_sig := ""
var _hover_next: GameState = null
var _hover_immediate: GameState = null
var _formula_details: VBoxContainer
var _indicator_rows: Array[Dictionary] = []
var _log_rendered_lines: int = 0
var _log_first := 0
var _turn_start_line := 0
var _turn_filter: CheckBox
var _chronicle: RichTextLabel
var _chronicle_size := -1
var _built: bool = false

var _goal_signature: String = UNSET_SIGNATURE
var _indicator_structure: String = UNSET_SIGNATURE
var _status_signature: String = UNSET_SIGNATURE
var _cabinet_signature: String = UNSET_SIGNATURE
var _aids_signature: String = UNSET_SIGNATURE
var _hand_signature: String = UNSET_SIGNATURE
var _overlay_signature: String = UNSET_SIGNATURE
var _forecast_signature: String = UNSET_SIGNATURE
var _forecast_dirty: bool = true
var _forecast_build_count: int = 0
var _modifier_recency := ModifierRecency.new()


func setup(p_controller: GameController, scenario_id: StringName, resuming: bool = false) -> void:
	_presentation_generation += 1
	_pile_motion_active = false
	_pending_pile_batch.clear()
	_manual_play_orders.clear()
	if is_instance_valid(_pile_motion):
		_pile_motion.clear()
	_settlement_active = false
	_cleared_turn = -1
	if is_instance_valid(_turn_settlement):
		_turn_settlement.clear()
	if is_instance_valid(_impact_layer):
		_impact_layer.clear()
	_announced_effects.clear()
	_announced_cabinets.clear()
	_cabinet_counts.clear()
	_announced_aids.clear()
	_amount_tweens.clear()
	_last_budget = NAN
	_last_political = NAN
	_cancel_flight(false)
	_pending_effect_feedback.clear()
	if _built:
		for child in get_children():
			remove_child(child)
			child.queue_free()
	controller = p_controller
	_log_lines.clear()
	_log_rendered_lines = 0
	_log_first = 0
	_turn_start_line = 0
	_reward_group_index = -1
	_effect_icons = null
	_indicator_rows.clear()
	_forecast_build_count = 0
	_pending_forecast_change.clear()
	_hover_cache.clear()
	_hover_cache_sig = ""
	_hover_next = null
	_hover_immediate = null
	_interlude_active = false
	_shown_interludes.clear()
	if is_instance_valid(_interlude_overlay):
		_interlude_overlay.stop()
	_build()
	_reset_section_signatures()
	if resuming:
		_restore_presentation()
	else:
		_play_events(controller.start_run(scenario_id))
		if enable_interludes:
			_try_start_interlude(&"run_start")
	_render()


func _restore_presentation() -> void:
	_state = controller.simulation.state
	_meeting_page.observe(controller.replayed_events, controller.simulation)
	for event: Event in controller.replayed_events:
		if event.kind == Event.Kind.TURN_ENDED:
			_cleared_turn = event.params.turn
		elif event.kind == Event.Kind.TURN_STARTED:
			_manual_play_orders.clear()
		elif event.kind == Event.Kind.CARD_PLAYED and not event.params.get("automatic", false):
			_manual_play_orders.append(int(event.params.play_order))
	_log_events(controller.replayed_events)
	controller.replayed_events.clear()
	for member in _state.cabinets:
		_announced_cabinets[member.id] = true


func _reset_section_signatures() -> void:
	_modifier_recency.clear()
	_goal_signature = UNSET_SIGNATURE
	_indicator_structure = UNSET_SIGNATURE
	_status_signature = UNSET_SIGNATURE
	_cabinet_signature = UNSET_SIGNATURE
	_aids_signature = UNSET_SIGNATURE
	_hand_signature = UNSET_SIGNATURE
	_overlay_signature = UNSET_SIGNATURE
	_forecast_signature = UNSET_SIGNATURE
	_forecast_dirty = true


func _build() -> void:
	var margin := MarginContainer.new()
	_game_page = margin
	_game_page.name = "GamePage"
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	add_child(margin)

	var root := VBoxContainer.new()
	margin.add_child(root)

	var header_host := Control.new()
	header_host.custom_minimum_size.y = 40
	root.add_child(header_host)
	var backing := UiTheme.soft_wash(Color(1.0, 0.985, 0.955, 0.56), Color(1.0, 0.985, 0.955, 0.10), false)
	header_host.add_child(backing)
	var edge := UiTheme.hairline(false, Color(0.11, 0.14, 0.19, 0.16))
	edge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	edge.offset_top = -1.0
	header_host.add_child(edge)
	_header = HBoxContainer.new()
	_header.set_anchors_preset(Control.PRESET_FULL_RECT)
	_header.add_theme_constant_override("separation", 14)
	header_host.add_child(_header)
	_build_header_contents()
	_build_cabinet_bar(root)

	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 12)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(split)

	var left_wrap := Control.new()
	left_wrap.custom_minimum_size = Vector2(314, 0)
	split.add_child(left_wrap)
	var left_wash := UiTheme.soft_wash(Color(1.0, 0.985, 0.955, 0.34), Color(1.0, 0.985, 0.955, 0.0), true)
	left_wrap.add_child(left_wash)
	var left_scroll := ScrollContainer.new()
	left_scroll.name = "EconomySidebar"
	left_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_wrap.add_child(left_scroll)
	split.add_child(UiTheme.hairline(true, Color(0.11, 0.14, 0.19, 0.14)))
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 5)
	left_scroll.add_child(left)
	_indicators_box = _make_section(left, "经济指标")
	_indicators_box.add_theme_constant_override("separation", 6)
	var forecast_parts := _make_section_parts(left, "增长构成")
	var forecast_section: VBoxContainer = forecast_parts["content"]
	_growth_bar = TermBar.new()
	_growth_bar.activated.connect(func() -> void: _calculation_map.open_overview())
	forecast_section.add_child(_growth_bar)
	var formula_button := Button.new()
	formula_button.name = "ForecastDetails"
	formula_button.text = "精确预测与公式 ▶"
	formula_button.toggle_mode = true
	formula_button.flat = true
	formula_button.add_theme_font_size_override("font_size", 15)
	formula_button.add_theme_color_override("font_color", UiTheme.ACCENT_DARK)
	formula_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	forecast_parts["header"].add_child(formula_button)
	_formula_details = VBoxContainer.new()
	_formula_details.visible = false
	_formula_details.add_theme_constant_override("separation", 6)
	forecast_section.add_child(_formula_details)
	_forecast = RichTextLabel.new()
	_forecast.bbcode_enabled = true
	_forecast.fit_content = true
	_forecast.scroll_active = false
	_forecast.custom_minimum_size.x = 240
	_forecast.meta_underlined = false
	_forecast.meta_clicked.connect(_forecast_indicator_clicked)
	_formula_details.add_child(_forecast)
	_parameters = RichTextLabel.new()
	_parameters.bbcode_enabled = true
	_parameters.fit_content = true
	_parameters.scroll_active = false
	ImpactText.configure(_parameters)
	_formula_details.add_child(_parameters)
	formula_button.toggled.connect(func(pressed: bool) -> void:
		_formula_details.visible = pressed
		formula_button.text = "精确预测与公式 ▼" if pressed else "精确预测与公式 ▶"
	)
	_calculation_map = CalculationMap.new()
	_calculation_map.open_button.custom_minimum_size = Vector2(278, 148)
	forecast_section.add_child(_calculation_map)
	_calculation_map.attach(self)
	_forecast_change = ForecastChangePanel.new()
	forecast_section.add_child(_forecast_change)
	_goal_button = Button.new()
	_goal_button.text = "最终目标 ▶"
	_goal_button.toggle_mode = true
	left.add_child(_goal_button)
	var goal_parts := _make_section_parts(left, "执政目标")
	_goal_box = goal_parts["content"]
	_goal_section = goal_parts["panel"]
	_goal_section.visible = false
	_goal_button.toggled.connect(func(pressed: bool) -> void:
		_goal_section.visible = pressed
		_goal_button.text = _goal_caption() + (" ▼" if pressed else " ▶")
		if pressed:
			# The added graph puts this disclosure at the foot of the sidebar.
			left.sort_children.connect(left_scroll.ensure_control_visible.bind(_goal_section), CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	)

	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 6)
	split.add_child(center)
	var table_parts := _make_section_parts(center, "政令板", true, 0, true, UiTheme.VERDIGRIS)
	var table_section: VBoxContainer = table_parts["content"]
	_combo_bar = ComboBar.new(controller.cards)
	table_parts["header"].add_child(_combo_bar)
	table_section.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table_section.add_theme_constant_override("separation", 8)
	var board := _office_panel(table_section, true)
	var table_scroll := ScrollContainer.new()
	table_scroll.custom_minimum_size = Vector2(CardTable.CARD_SIZE.x, 196)
	table_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	table_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board.add_child(table_scroll)
	_played_table = CardTable.new()
	_played_table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_played_table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table_scroll.add_child(_played_table)
	_gdp_timeline = GdpTimeline.new()
	table_section.add_child(_gdp_timeline)
	table_section.resized.connect(func() -> void:
		# Share vertical space without letting the graph push the hand off-screen.
		_gdp_timeline.custom_minimum_size.y = clampf(roundf(table_section.size.y * 0.30), 84, 146)
	)
	var hand_section := _make_section(center, "桌上提案", false, 0, true)
	var desk := _office_panel(hand_section, false)
	_desk_inset = desk
	var hand_lane := HBoxContainer.new()
	hand_lane.add_theme_constant_override("separation", 6)
	desk.add_child(hand_lane)
	_discard_pile = CardPileView.new()
	_discard_pile.setup(false)
	hand_lane.add_child(_discard_pile)
	_hand_scroll = ScrollContainer.new()
	_hand_scroll.custom_minimum_size.y = 340
	_hand_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_lane.add_child(_hand_scroll)
	_draw_pile = CardPileView.new()
	_draw_pile.setup(true)
	hand_lane.add_child(_draw_pile)
	_hand_box = Control.new()
	_hand_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hand_box.resized.connect(_layout_hand_fan)
	_hand_scroll.resized.connect(_layout_hand_fan)
	var hand_margin := MarginContainer.new()
	hand_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_margin.add_theme_constant_override("margin_left", 12)
	hand_margin.add_theme_constant_override("margin_right", 12)
	hand_margin.add_theme_constant_override("margin_top", 20)
	hand_margin.add_theme_constant_override("margin_bottom", 4)
	_hand_scroll.add_child(hand_margin)
	hand_margin.add_child(_hand_box)
	_game_page.resized.connect(_layout_hand_height)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 16)
	center.add_child(footer)
	_deck_label = Label.new()
	_deck_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deck_label.add_theme_color_override("font_color", UiTheme.MUTED)
	footer.add_child(_deck_label)
	_save_notice = _colored("", UiTheme.MUTED)
	_save_notice.add_theme_font_size_override("font_size", 14)
	footer.add_child(_save_notice)
	_build_pace_control(footer)
	_sidebar_button = Button.new()
	_sidebar_button.text = "显示日志"
	_sidebar_button.tooltip_text = "展开或收起日志  [L]"
	_sidebar_button.toggle_mode = true
	_sidebar_button.button_pressed = false
	_sidebar_button.toggled.connect(_toggle_sidebar)
	footer.add_child(_sidebar_button)
	_end_turn_button = Button.new()
	_end_turn_button.text = "结束本回合"
	_end_turn_button.custom_minimum_size = Vector2(170, 46)
	_end_turn_button.tooltip_text = "结束本回合  [E]"
	_end_turn_button.theme_type_variation = "PrimaryButton"
	_end_turn_button.material = UiTheme.button_sheen_material()
	_end_turn_button.pressed.connect(func() -> void: _dispatch(Command.end_turn()))
	footer.add_child(_end_turn_button)

	_sidebar = VBoxContainer.new()
	_sidebar.custom_minimum_size = Vector2(300, 0)
	_sidebar.visible = false
	split.add_child(_sidebar)
	var log_parts := _make_section_parts(_sidebar, "事件日志", true, 0, false, UiTheme.ACCENT_DARK)
	var log_panel: PanelContainer = log_parts["panel"]
	var log_style := UiTheme.panel_style(Color(0.99, 0.97, 0.94, 0.62), Color(0.11, 0.14, 0.19, 0.14), 0, 0, 10)
	log_style.border_width_left = 1
	log_style.shadow_size = 0
	log_panel.add_theme_stylebox_override("panel", log_style)
	var log_section: VBoxContainer = log_parts["content"]
	log_section.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_turn_filter = CheckBox.new()
	_turn_filter.name = "CurrentTurnOnly"
	_turn_filter.text = "只看本回合"
	_turn_filter.add_theme_font_size_override("font_size", 15)
	_turn_filter.toggled.connect(func(_on: bool) -> void: _sync_log())
	log_section.add_child(_turn_filter)
	_log = RichTextLabel.new()
	_log.bbcode_enabled = true
	ImpactText.configure(_log, 15)
	_log.add_theme_constant_override("line_separation", 4)
	_log.scroll_following = true
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.custom_minimum_size = Vector2(240, 0)
	log_section.add_child(_log)
	_chronicle = RichTextLabel.new()
	_chronicle.name = "Chronicle"
	_chronicle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chronicle.add_theme_font_override("normal_font", NarrativeText.FONT)
	_chronicle.add_theme_font_size_override("normal_font_size", 16)
	_chronicle.add_theme_constant_override("line_separation", 4)
	_chronicle.hide()
	_chronicle_size = -1
	log_section.add_child(_chronicle)
	var history := Button.new()
	history.name = "ChronicleToggle"
	history.text = "执政纪要"
	history.toggle_mode = true
	history.toggled.connect(func(pressed: bool) -> void:
		_log.visible = not pressed
		_turn_filter.visible = not pressed
		_chronicle.visible = pressed
		history.text = "事件日志" if pressed else "执政纪要"
		log_parts["title"].text = "执政纪要" if pressed else "事件日志"
		if pressed:
			_sync_chronicle()
		else:
			_scroll_log_to_end()
	)
	log_parts["header"].add_child(history)

	_flight_layer = Control.new()
	_flight_layer.name = "CardFlightLayer"
	_flight_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flight_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flight_layer)
	_effect_feedback = EffectFeedback.new()
	add_child(_effect_feedback)
	_effect_feedback.arrived.connect(_on_effect_arrived)
	_impact_layer = PlayFeedbackScript.new()
	add_child(_impact_layer)

	_meeting_page = FiscalMeeting.new()
	_meeting_page.visible = false
	_meeting_page.exit_requested.connect(func() -> void: exit_requested.emit())
	add_child(_meeting_page)
	_build_overlay()
	_interlude_overlay = InterludeOverlayScript.new()
	_interlude_overlay.finished.connect(_on_interlude_finished)
	add_child(_interlude_overlay)
	_cabinet_report = CabinetLedger.new()
	add_child(_cabinet_report)
	_turn_settlement = TurnSettlement.new()
	add_child(_turn_settlement)
	_pile_motion = CardPileMotion.new()
	add_child(_pile_motion)
	# Cards use local Z for fan order and hover; keep all moving pieces below the modal.
	for layer in [_flight_layer, _effect_feedback, _impact_layer, _turn_settlement, _pile_motion]:
		layer.z_index = MOTION_Z
	_effect_feedback.z_index += 1
	_built = true


func _build_pace_control(footer: HBoxContainer) -> void:
	var pace := OptionButton.new()
	pace.name = "Pace"
	pace.tooltip_text = "减少动效会关闭飞牌、结算动画和背景运动。\n快捷键  E 结束回合 · L 日志 · 1–9 出牌或选牌"
	for caption in ["标准速度", "快速出牌", "快速结算", "全部加速", "减少动效"]:
		pace.add_item(caption)
	var settings := ConfigFile.new()
	if remember_pace and settings.load(PACE_PATH) == OK:
		pace.select(clampi(int(settings.get_value("playback", "mode", 0)), 0, 4))
	_set_pace(pace.selected)
	pace.item_selected.connect(func(index: int) -> void:
		_set_pace(index)
		settings.set_value("playback", "mode", index)
		if remember_pace and settings.save(PACE_PATH) != OK:
			pace.tooltip_text = "速度已切换，偏好未能保存。"
	)
	footer.add_child(pace)


func _set_pace(mode: int) -> void:
	UiTheme.reduced_motion = mode == 4
	_fast_play = UiTheme.reduced_motion or (mode & 1) != 0
	_fast_settlement = UiTheme.reduced_motion or (mode & 2) != 0


func _build_header_contents() -> void:
	var title := Label.new()
	title.text = "FINCARD"
	title.add_theme_font_override("font", UiTheme.brand_font())
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", UiTheme.INK)
	_header.add_child(title)
	_header.add_child(SfxAudio.controls(self))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(spacer)
	_year_label = _label("")
	_year_label.add_theme_color_override("font_color", UiTheme.INK)
	_header.add_child(_year_label)
	_turn_track = TurnTrack.new()
	_turn_track.custom_minimum_size = Vector2(124, 24)
	_header.add_child(_turn_track)
	_header.add_child(UiTheme.hairline(true, Color(0.11, 0.14, 0.19, 0.14)))
	_budget_amount = ResourceAmount.create(&"budget", "0")
	_budget_amount.preview_change(0)
	_style_balance(_budget_amount)
	_header.add_child(_budget_amount)
	_header.add_child(UiTheme.hairline(true, Color(0.11, 0.14, 0.19, 0.14)))
	var cashflow := _ledger_cell("结算预算")
	_cashflow_cell = cashflow["cell"]
	_cashflow_value = cashflow["value"]
	_header.add_child(_cashflow_cell)
	_header.add_child(UiTheme.hairline(true, Color(0.11, 0.14, 0.19, 0.14)))
	var inflation := _ledger_cell("通胀", Dial.new())
	_inflation_cell = inflation["cell"]
	_inflation_value = inflation["value"]
	_inflation_gauge = inflation["gauge"]
	_header.add_child(_inflation_cell)
	_header.add_child(UiTheme.hairline(true, Color(0.11, 0.14, 0.19, 0.14)))
	var stability := _ledger_cell("信心", Balance.new())
	_stability_cell = stability["cell"]
	_stability_value = stability["value"]
	_stability_gauge = stability["gauge"]
	_header.add_child(_stability_cell)
	_header.add_child(UiTheme.hairline(true, Color(0.11, 0.14, 0.19, 0.14)))
	_political_amount = ResourceAmount.create(&"political", "0", UiTheme.POSITIVE)
	_political_amount.preview_change(0)
	_style_balance(_political_amount)
	_header.add_child(_political_amount)
	var back := Button.new()
	back.text = "返回菜单"
	back.pressed.connect(func() -> void: exit_requested.emit())
	_header.add_child(back)


func _ledger_cell(caption: String, gauge: Control = null) -> Dictionary:
	var cell := PanelContainer.new()
	cell.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	cell.tooltip_text = caption
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	cell.add_child(row)
	var name_label := Label.new()
	name_label.text = caption
	name_label.add_theme_font_size_override("font_size", 15)
	name_label.add_theme_color_override("font_color", UiTheme.MUTED)
	row.add_child(name_label)
	if gauge != null:
		gauge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(gauge)
	var value := Label.new()
	value.add_theme_font_size_override("font_size", 15)
	value.add_theme_color_override("font_color", UiTheme.INK)
	row.add_child(value)
	UiTheme.ignore_mouse(row)
	return {"cell": cell, "value": value, "gauge": gauge}


func _style_balance(display: ResourceAmount) -> void:
	var icon := display.get_node_or_null("Icon") as TextureRect
	if icon != null:
		icon.custom_minimum_size = Vector2(26, 26)
	var amount: Label = display.get_node("Amount")
	amount.add_theme_font_override("font", ImpactText.NUMBER_FONT)
	amount.add_theme_font_size_override("font_size", 19)


func _toggle_sidebar(pressed: bool) -> void:
	_sidebar.visible = pressed
	for pile: CardPileView in [_discard_pile, _draw_pile]:
		pile.set_compact(pressed)
	for side in ["left", "right"]:
		_desk_inset.add_theme_constant_override("margin_" + side, 12 if pressed else 26)
	_layout_hand_fan.call_deferred()
	_sidebar_button.text = "收起日志" if pressed else "显示日志"
	if pressed:
		_sync_log()
		_scroll_log_to_end()


func _build_cabinet_bar(parent: VBoxContainer) -> void:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	parent.add_child(top)
	var cabinet_parts := _make_section_parts(top, "内阁", false, 220, false, UiTheme.BRASS)
	_ledger_button = Button.new()
	_ledger_button.name = "CabinetSummary"
	_ledger_button.text = "贡献明细  ›"
	_ledger_button.flat = true
	_ledger_button.add_theme_font_size_override("font_size", 14)
	_ledger_button.add_theme_color_override("font_color", UiTheme.VERDIGRIS)
	_ledger_button.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_ledger_button.pressed.connect(_open_ledger)
	cabinet_parts["header"].add_child(_ledger_button)
	_cabinet_bar = cabinet_parts["panel"]
	_cabinet_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var cabinet_section: VBoxContainer = cabinet_parts["content"]
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(210, 26)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cabinet_section.add_child(scroll)
	_cabinets_box = HBoxContainer.new()
	_cabinets_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_cabinets_box)
	top.add_child(UiTheme.hairline(true, Color(0.11, 0.14, 0.19, 0.14)))
	var status_parts := _make_section_parts(top, "当前效果", false, 200, false, UiTheme.VERDIGRIS)
	status_parts["panel"].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_statuses_box = status_parts["content"]
	_statuses_box.name = "ActiveStatusesBar"
	top.add_child(UiTheme.hairline(true, Color(0.11, 0.14, 0.19, 0.14)))
	var aid_parts := _make_section_parts(top, "外部援助", false, 200, false, UiTheme.PRUSSIAN)
	var aid_section: VBoxContainer = aid_parts["content"]
	_aids_title = aid_parts["title"]
	var aid_scroll := ScrollContainer.new()
	aid_scroll.custom_minimum_size = Vector2(190, 26)
	aid_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	aid_section.add_child(aid_scroll)
	_aids_box = HBoxContainer.new()
	_aids_box.add_theme_constant_override("separation", 8)
	aid_scroll.add_child(_aids_box)
	parent.add_child(UiTheme.hairline(false, Color(0.11, 0.14, 0.19, 0.14)))


func _build_overlay() -> void:
	var scrim := ColorRect.new()
	scrim.name = "OverlayScrim"
	scrim.z_index = MODAL_Z
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.08, 0.12, 0.18, 0.45)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.visible = false
	_overlay_scrim = scrim
	add_child(scrim)
	_overlay_root = CenterContainer.new()
	_overlay_root.z_index = MODAL_Z + 1
	_overlay_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay_root.visible = false
	_overlay_root.visibility_changed.connect(_on_overlay_visibility_changed)
	add_child(_overlay_root)

	var scroll := ScrollContainer.new()
	_overlay_scroll = scroll
	scroll.custom_minimum_size = Vector2(660, 650)
	_overlay_root.resized.connect(_fit_overlay)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_overlay_root.add_child(scroll)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(630, 0)
	_overlay_panel = panel
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(margin)

	_overlay_box = VBoxContainer.new()
	_overlay_box.custom_minimum_size = Vector2(460, 0)
	_overlay_box.add_theme_constant_override("separation", 8)
	margin.add_child(_overlay_box)


func _office_panel(parent: Control, is_board: bool) -> MarginContainer:
	var host := PanelContainer.new()
	host.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(host)
	var surface := OfficeSurface.new(is_board)
	host.add_child(surface)
	if is_board:
		_decree_board = surface
	var inset := MarginContainer.new()
	for side in ["left", "right"]:
		inset.add_theme_constant_override("margin_" + side, 32 if is_board else 26)
	host.add_child(inset)
	return inset


func _make_section(parent: Control, title: String, expand: bool = false, minimum_width: float = 0, framed: bool = false) -> VBoxContainer:
	return _make_section_parts(parent, title, expand, minimum_width, framed)["content"]


func _make_section_parts(parent: Control, title: String, expand: bool = false, minimum_width: float = 0, framed: bool = false, accent: Color = UiTheme.BRASS) -> Dictionary:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = minimum_width
	if expand:
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var clear_style := StyleBoxFlat.new()
	clear_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	clear_style.set_border_width_all(0)
	clear_style.shadow_size = 0
	var pad := 6 if framed else 4
	clear_style.content_margin_left = pad
	clear_style.content_margin_right = pad
	clear_style.content_margin_top = pad
	clear_style.content_margin_bottom = pad
	panel.add_theme_stylebox_override("panel", clear_style)
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var header := UiTheme.asymmetric_section_header(title, accent)
	box.add_child(header["row"])
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 4)
	box.add_child(content)
	return {"panel": panel, "header": header["row"], "title": header["title"], "content": content}


func _render() -> void:
	if _settlement_active or _pile_motion_active:
		return
	_state = controller.simulation.state
	var meeting := _is_annual_meeting()
	_save_notice.visible = controller.save_error != "" or controller.has_save()
	_save_notice.text = "保存失败" if controller.save_error != "" else "已自动保存"
	_save_notice.tooltip_text = controller.save_error
	_game_page.visible = not meeting
	_flight_layer.visible = not meeting
	_effect_feedback.visible = not meeting
	if is_instance_valid(_impact_layer):
		_impact_layer.visible = not meeting
	_meeting_page.visible = meeting
	if meeting:
		if _flight_active:
			_cancel_flight(true)
		_meeting_page.update_context(controller)
		_render_overlay()
		return
	_render_forecast()
	_render_header()
	_render_goal()
	_render_statuses()
	_render_indicators()
	_render_cabinets()
	_render_aids()
	_render_hand()
	var shown_history: Array[StringName] = []
	if _state.turn != _cleared_turn:
		shown_history.assign(_state.played_cards_this_turn)
	_decree_board.set_empty(shown_history.is_empty())
	_played_table.render(shown_history, controller.cards, _labels(), _state.flags.get("automatic_play_orders", []))
	_combo_bar.refresh(controller.simulation)
	if _flight_active and _flight_target != null \
		and (not is_instance_valid(_flight_target) or _flight_target.get_parent() != _played_table):
		# The table rebuilt mid-flight; drop the temporary card instead of ghosting it.
		_cancel_flight(true)
	# Pile counts already sit under their own stacks; only the hand size is new here.
	var deck_text := "待审 %d 份    /    已签发 %d 份" % [_state.hand.size(), shown_history.size()]
	if _deck_label.text != deck_text:
		_deck_label.text = deck_text
	_draw_pile.set_count(_state.deck.size())
	_discard_pile.set_count(_state.discard.size())
	_sync_action_button()
	_render_log()
	_render_overlay()


func _render_header() -> void:
	var income := controller.simulation.annual_income()
	var retention := roundi(controller.simulation.budget_retention() * 100)
	var year_text := "第 %d 财年" % _state.year
	_turn_track.update_turn(_state.turn_in_year, _turns_per_year())
	if _year_label.text != year_text:
		_year_label.text = year_text
	_set_resource_amount(_budget_amount, str(_state.budget), UiTheme.NEGATIVE if _state.budget < 0 else UiTheme.BRASS_INK)
	_flash_resource(_budget_amount, _state.budget, "_last_budget")
	var budget_tooltip := "国库余额\n年度收入 %d\n余额结转 %d%%\n%s" % [income, retention, "最低预算 %d" % controller.simulation.budget_floor() if StatusRules.allows_deficit(_state) else "不可透支"]
	if _budget_amount.tooltip_text != budget_tooltip:
		_budget_amount.tooltip_text = budget_tooltip
	_set_resource_amount(_political_amount, str(_state.political_capital), UiTheme.ACCENT_DARK)
	_flash_resource(_political_amount, _state.political_capital, "_last_political")
	var political_tooltip := "政治行动点\n每回合重置为 %d 点" % controller.simulation.political_capital_per_turn()
	if _political_amount.tooltip_text != political_tooltip:
		_political_amount.tooltip_text = political_tooltip
	_render_ledger_cells(income)


## The strip's derived readouts: net cash flow, the price dial and stability.
func _render_ledger_cells(income: int) -> void:
	if not is_instance_valid(_cashflow_value):
		return
	var flow := 0.0
	if _forecast_next != null:
		flow = float(_forecast_next.budget - _state.budget)
	var flow_text := "—"
	if _forecast_next != null:
		flow_text = "持平" if is_zero_approx(flow) else TextFormatter.signed(flow)
	if _cashflow_value.text != flow_text:
		_cashflow_value.text = flow_text
	_cashflow_value.add_theme_color_override("font_color", UiTheme.MUTED if is_zero_approx(flow) else (UiTheme.POSITIVE if flow > 0.0 else UiTheme.NEGATIVE))
	_cashflow_cell.tooltip_text = "本回合结算后预算变化\n年度收入 %d" % income
	var economy := controller.simulation.economy
	var inflation := economy.value(_state, &"inflation")
	var target := economy.coefficient(_state, &"inflation_target")
	var inf_tag := TextFormatter.status_tag(controller.simulation, &"inflation", inflation)
	var inflation_text := str(inf_tag["text"])
	if _inflation_value.text != inflation_text:
		_inflation_value.text = inflation_text
	var heat := 0.5 + (inflation - target) / 16.0
	_inflation_value.add_theme_color_override("font_color", inf_tag["color"])
	_inflation_gauge.set_value(clampf(heat, 0.0, 1.0), inf_tag["color"])
	_inflation_cell.tooltip_text = "通胀（通货膨胀率） %s%%\n温和区间 %s%% ～ %s%%" % [TextFormatter.fmt(inflation), TextFormatter.fmt(target - 2.0), TextFormatter.fmt(target + 2.0)]
	var confidence := economy.value(_state, &"confidence")
	var stab_tag := TextFormatter.status_tag(controller.simulation, &"confidence", confidence)
	var stability_text := str(stab_tag["text"])
	if _stability_value.text != stability_text:
		_stability_value.text = stability_text
	_stability_value.add_theme_color_override("font_color", stab_tag["color"])
	_stability_gauge.set_tilt(clampf((confidence - 50.0) / 50.0, -1.0, 1.0))
	_stability_cell.tooltip_text = "信心（市场信心） %s" % TextFormatter.fmt(confidence)


func _set_resource_amount(display: ResourceAmount, text: String, color: Color) -> void:
	var amount: Label = display.get_node("Amount")
	if amount.text != text:
		amount.text = text
		_pop_amount(display, amount)
	if amount.get_theme_color("font_color") != color:
		amount.add_theme_color_override("font_color", color)


## Resource feedback: a spent or gained amount bumps once, then settles.
func _pop_amount(display: Control, amount: Label) -> void:
	if UiTheme.reduced_motion or not display.is_inside_tree() or amount.size.x <= 0.0:
		return
	var key := display.get_instance_id()
	var running: Tween = _amount_tweens.get(key)
	if running != null and running.is_valid():
		running.kill()
	amount.pivot_offset = amount.size * 0.5
	amount.scale = Vector2(1.15, 1.15)
	var tween := amount.create_tween()
	_amount_tweens[key] = tween
	tween.tween_property(amount, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Gains tint green, spending tints warm, so the direction needs no reading.
func _flash_resource(display: ResourceAmount, value: int, slot: String) -> void:
	var previous: float = get(slot)
	set(slot, float(value))
	if is_nan(previous) or int(previous) == value:
		return
	display.flash(Color(0.72, 1.0, 0.8) if value > int(previous) else Color(1.0, 0.86, 0.78))


func _goal_caption() -> String:
	var sim := controller.simulation
	var goal := sim.current_goal()
	if goal == null or sim._scenario.goal.review.is_empty():
		return "最终目标"
	if _state.flags.has("arc_intervention") and not goal.review.is_empty():
		return "临时托管 · 将转改革"
	if not goal.review.is_empty():
		return "复苏评审 · 第 %d 回合" % int(goal.review.turn)
	return "%s · 第 %d 回合终审" % [goal.description, goal.after_turn + 1]


func _render_goal() -> void:
	var rows: Array[Dictionary] = []
	var goal := controller.simulation.current_goal()
	_goal_button.text = _goal_caption() + (" ▼" if _goal_button.button_pressed else " ▶")
	if goal == null:
		rows.append({"text": "（无）", "plain": true})
	else:
		if not goal.review.is_empty():
			var hint := "通过进入腾飞篇，未通过转入改革篇。"
			if _state.flags.has("arc_intervention"):
				hint = "议会已接管，评审后必须改革。"
			elif _state.flags.has("recovery_route"):
				hint += "首次触线将由议会接管。"
			rows.append({"text": hint, "color": UiTheme.ACCENT_DARK, "wrap": true})
		elif _state.flags.has("review_gdp"):
			rows.append({"text": "评审时 GDP  %s" % TextFormatter.fmt(_state.flags.review_gdp), "color": UiTheme.ACCENT_DARK, "wrap": true})
			if _state.flags.has("arc_boom"):
				var count := mini(2, _state.flags.get("demonstrated_projects", {}).size())
				rows.append({"text": "特别议案 · 已试行 %d/2 种腾飞牌。第 46 回合公开调查，第 53 回合开办渡船阅览室。" % count, "color": UiTheme.ACCENT_DARK, "wrap": true})
		for condition in goal.conditions:
			var achieved := condition.evaluate(_state, controller.simulation.economy)
			rows.append({
				"text": "%s %s" % ["✓" if achieved else "○", TextFormatter.condition_text(_labels(), condition)],
				"color": UiTheme.POSITIVE if achieved else UiTheme.MUTED,
				"wrap": true,
			})
		for condition in goal.loss_conditions:
			rows.append({"text": "危机线  %s" % TextFormatter.condition_text(_labels(), condition), "color": UiTheme.NEGATIVE, "wrap": true})
		if goal.deadline_years > 0:
			rows.append({"text": "期限：第 %d 财年" % goal.deadline_years, "color": UiTheme.WARNING})
		if goal.after_turn > 0 and goal.review.is_empty():
			rows.append({"text": "第 %d 回合起可达成胜利" % (goal.after_turn + 1), "color": UiTheme.WARNING})
	var signature := _rows_signature(rows)
	if signature == _goal_signature:
		return
	_goal_signature = signature
	_clear(_goal_box)
	_add_rows(_goal_box, rows)


func _rows_signature(rows: Array[Dictionary]) -> String:
	var parts := PackedStringArray()
	for row in rows:
		if row.get("plain", false):
			parts.append("%s|plain" % str(row["text"]))
		else:
			var color: Color = row["color"]
			parts.append("%s|%s|%s" % [str(row["text"]), color.to_html(), str(row.get("wrap", false))])
	return "\n".join(parts)


func _add_rows(box: VBoxContainer, rows: Array[Dictionary]) -> void:
	for row in rows:
		if row.get("plain", false):
			box.add_child(_label(str(row["text"])))
		elif row.get("wrap", false):
			box.add_child(_wrapped(str(row["text"]), row["color"]))
		else:
			box.add_child(ImpactText.create(str(row["text"]), row["color"]))


func _render_indicators() -> void:
	var economy := controller.simulation.economy
	var ids := economy.indicator_ids
	var derived := economy.derived_ids
	var structure := "%s|%s" % [var_to_str(ids), var_to_str(derived)]
	if structure != _indicator_structure:
		_indicator_structure = structure
		_clear(_indicators_box)
		_indicator_rows.clear()
		if ids.is_empty():
			_indicators_box.add_child(_label("（未定义指标）"))
		else:
			for id in ids:
				_add_indicator_row(id)
		for id in derived:
			_add_indicator_row(id)
	var goals := _goal_marks()
	for row in _indicator_rows:
		_refresh_indicator_row(row, economy, goals, true)


func _refresh_indicator_row(row: Dictionary, economy: EconomyModel, goals: Dictionary, record_delta: bool) -> void:
	var label: Label = row["label"]
	var status: Label = row["status"]
	var trend: Label = row["trend"]
	var id: StringName = row["id"]
	var value := economy.value(_state, id)
	var value_text := TextFormatter.compact_value(id, value)
	if label.text != value_text:
		label.text = value_text
	var tag := TextFormatter.status_tag(controller.simulation, id, value)
	var mark: Dictionary = goals.get(id, {})
	if not mark.get("goals", []).is_empty():
		var target: Dictionary = mark.goals[0]
		var met := bool(mark.met)
		status.text = "%s %s%s%s" % ["已达" if met else "目标", target.op, TextFormatter.fmt(target.value), EconomyCalculation.suffix(id)]
		status.add_theme_color_override("font_color", UiTheme.POSITIVE if met else UiTheme.ACCENT_DARK)
	else:
		status.text = str(tag["text"])
		status.add_theme_color_override("font_color", tag["color"])
	if record_delta:
		_show_indicator_delta(row, value)
	var preview := _hover_immediate != null
	var forecast_state := _hover_next if preview else _forecast_next
	var future := economy.value(forecast_state, id) if forecast_state != null else value
	var cue := TextFormatter.trend_cue(controller.simulation, id, value, future)
	trend.text = cue["text"]
	trend.add_theme_color_override("font_color", cue["color"])
	var baseline := economy.value(_forecast_next, id) if _forecast_next != null else value
	var changed := preview and forecast_state != null and not is_equal_approx(baseline, future)
	var title: Label = row["title"]
	title.add_theme_color_override("font_color", UiTheme.BRASS_INK if changed else UiTheme.INK)
	title.add_theme_stylebox_override("normal", UiTheme.button_style(Color(UiTheme.BRASS, 0.16 if changed else 0.0), Color.TRANSPARENT, 3, 4, 1))
	_update_goal_bar(row, value, goals, forecast_state)


func _add_indicator_row(id: StringName) -> void:
	var row_box := VBoxContainer.new()
	row_box.add_theme_constant_override("separation", 2)
	row_box.mouse_filter = Control.MOUSE_FILTER_PASS
	if String(id) in EconomyCalculation.INDICATOR_IDS:
		row_box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row_box.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and _forecast_next != null:
				_forecast_indicator_clicked("waterfall:" + String(id))
				row_box.accept_event()
		)
	_indicators_box.add_child(row_box)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 5)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_box.add_child(line)
	var title := _label(EconomyCalculation.short_name(id, TextFormatter.indicator(_labels(), id)))
	title.custom_minimum_size.x = 64
	line.add_child(title)
	var label := _label("")
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_font_override("font", ImpactText.NUMBER_FONT)
	label.custom_minimum_size.x = 74
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(label)
	var status := Label.new()
	status.name = "StatusTag"
	status.add_theme_font_size_override("font_size", 15)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(status)
	var trend := Label.new()
	trend.name = "Trend"
	trend.custom_minimum_size.x = 50
	trend.add_theme_font_size_override("font_size", 16)
	trend.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	trend.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	trend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(trend)
	var chip := Label.new()
	chip.name = "Delta"
	chip.add_theme_font_override("font", ImpactText.NUMBER_FONT)
	chip.add_theme_font_size_override("font_size", 15)
	chip.custom_minimum_size.x = 50
	chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	chip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.hide()
	line.add_child(chip)
	UiTheme.ignore_mouse(line)
	var bar := GoalBar.new()
	bar.visible = false
	row_box.add_child(bar)
	_indicator_rows.append({"id": id, "title": title, "label": label, "status": status, "trend": trend, "chip": chip, "bar": bar, "row": row_box, "value": NAN, "met": false, "chip_tween": null, "chip_pop": null})


## Goal and failure lines per indicator, read from the scenario definition.
func _goal_marks() -> Dictionary:
	var sim := controller.simulation
	return GoalBar.marks_for(sim.current_goal(), _labels(), _state, sim.economy)


## One glance per indicator: where the value sits, and where the next
## settlement will move it, relative to the goal and failure lines.
func _update_goal_bar(row: Dictionary, value: float, marks: Dictionary, forecast_state: GameState = null) -> void:
	var bar: GoalBar = row["bar"]
	var id: StringName = row["id"]
	var mark: Dictionary = marks.get(id, {})
	var forecast := NAN
	if forecast_state != null:
		forecast = controller.simulation.economy.value(forecast_state, id)
	(row["row"] as Control).tooltip_text = _goal_tooltip(id, value, mark, forecast)
	var has_forecast := not is_nan(forecast) and not is_zero_approx(forecast - value)
	var baseline := NAN if _forecast_next == null else controller.simulation.economy.value(_forecast_next, id)
	var tint := EconomyForecast.change_color(controller.simulation, id, value, forecast) if has_forecast else UiTheme.MUTED
	var met := bool(mark.get("met", false))
	var celebrate := met and not bool(row.get("met", false)) and bar.visible
	row["met"] = met
	bar.visible = true
	bar.display(id, value, mark, forecast if has_forecast else NAN, baseline, tint, celebrate)


func _goal_tooltip(id: StringName, value: float, mark: Dictionary, forecast: float) -> String:
	var suffix := EconomyCalculation.suffix(String(id))
	var full := TextFormatter.indicator(_labels(), id)
	var short := EconomyCalculation.short_name(id, full)
	var title := short if full == short else "%s（%s）" % [short, full]
	var lines := PackedStringArray(["%s  %s%s" % [title, TextFormatter.fmt(value), suffix]])
	if not is_nan(forecast):
		lines.append("下回合  %s%s" % [TextFormatter.fmt(forecast), suffix])
	for goal: Dictionary in mark.get("goals", []):
		var target := float(goal["value"])
		var gap := absf(target - value)
		lines.append("目标  %s  %s" % [String(goal["text"]).replace(full, short), "已达标" if mark["met"] else "差 %s" % TextFormatter.fmt(gap)])
	for loss: Dictionary in mark.get("losses", []):
		lines.append("危机线  " + str(loss["text"]).replace(full, short))
	return "\n".join(lines)


## Data growth feedback: the signed change lingers beside the value, then fades.
func _show_indicator_delta(row: Dictionary, value: float) -> void:
	var previous: float = row["value"]
	row["value"] = value
	if is_nan(previous) or is_equal_approx(previous, value):
		return
	var diff := value - previous
	if absf(diff) < 0.05:
		return
	var chip: Label = row["chip"]
	var id: StringName = row["id"]
	if id in [&"gdp", &"confidence"] and absf(diff) >= 1.0:
		chip.text = "+%d" % roundi(diff) if diff > 0.0 else str(roundi(diff))
	else:
		chip.text = TextFormatter.signed_1d(diff)
	chip.add_theme_color_override("font_color", EconomyForecast.change_color(controller.simulation, id, previous, value))
	chip.modulate.a = 1.0
	chip.show()
	var trend: Label = row["trend"]
	trend.hide()
	var running: Tween = row["chip_tween"]
	if running != null and running.is_valid():
		running.kill()
	var tween := chip.create_tween()
	row["chip_tween"] = tween
	tween.tween_interval(CHIP_HOLD_SECONDS)
	tween.tween_property(chip, "modulate:a", 0.0, CHIP_FADE_SECONDS)
	tween.tween_callback(chip.hide)
	tween.tween_callback(trend.show)
	# A short pop makes the change read before the number is even parsed.
	var popping: Tween = row["chip_pop"]
	if popping != null and popping.is_valid():
		popping.kill()
	if chip.size.x > 0.0 and not UiTheme.reduced_motion:
		chip.pivot_offset = chip.size * 0.5
		chip.scale = Vector2(1.3, 1.3)
		var pop := chip.create_tween()
		row["chip_pop"] = pop
		pop.tween_property(chip, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _forecast_indicator_clicked(meta: Variant) -> void:
	var link := String(meta)
	if not _busy() and link.begins_with("waterfall:"):
		var id := link.trim_prefix("waterfall:")
		if id in EconomyCalculation.INDICATOR_IDS:
			_calculation_map.open_waterfall(id)


func _render_statuses() -> void:
	var entries := _modifier_recency.order(ModifierDisplay.entries(controller.simulation, _labels()), _state)
	var signature := _statuses_signature(entries)
	if signature == _status_signature:
		return
	_status_signature = signature
	_retire_effects(entries)
	_clear(_statuses_box)
	_effect_icons = null
	if entries.is_empty():
		var empty_note := _colored("打出持续牌后在这里查看", UiTheme.MUTED)
		empty_note.add_theme_font_size_override("font_size", 14)
		_statuses_box.add_child(empty_note)
		return
	var strip := ScrollContainer.new()
	strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip.custom_minimum_size.y = 43
	_statuses_box.add_child(strip)
	_effect_icons = GridContainer.new()
	_effect_icons.columns = entries.size()
	_effect_icons.add_theme_constant_override("h_separation", 8)
	strip.add_child(_effect_icons)
	for index in entries.size():
		var entry: Dictionary = entries[index]
		var badge := ModifierDisplay.Badge.new()
		badge.flavor_text = str(entry.get("flavor_text", ""))
		var caption := _effect_caption(entry)
		badge.custom_minimum_size.y = 32
		badge.text = ""
		badge.tooltip_text = entry["tooltip"]
		if entry["recent_change"]:
			badge.tooltip_text += "\n" + ("本回合更新" if entry["current_change"] else "上回合更新")
		badge.set_meta("effect_key", entry["key"])
		badge.set_meta("recent_change", entry["recent_change"])
		badge.set_meta("changed_turn", entry["changed_turn"])
		badge.set_meta("change_order", entry["change_order"])
		if entry["recent_change"]:
			UiTheme.style_recent_modifier_badge(badge, entry["current_change"])
		else:
			UiTheme.style_modifier_badge(badge, index)
		_effect_icons.add_child(badge)
		var icon := TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.texture = ArtAssets.modifier_icon(str(entry["icon"]))
		icon.position = Vector2(5, 6)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(icon)
		icon.size = Vector2(20, 20)
		badge.add_child(caption)
		caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		caption.offset_left = 29
		caption.offset_right = -5
		badge.custom_minimum_size.x = 36 + caption.get_combined_minimum_size().x
		_announce_badge(badge, entry)


func _effect_caption(entry: Dictionary) -> Label:
	var names := {"gdp_auto": "潜在增长", "natural_unemployment": "自然失业", "infl_anchor": "通胀回归",
		"u_revert": "就业恢复", "budget_retention": "结转", "annual_income": "年收入", "political_capital_gain": "政治点"}
	# Never cut a status name mid-word. Long names use a smaller face instead.
	var title := str(names.get(entry.icon, String(entry.name)))
	var counter := str(entry.get("value_text", entry.counter))
	if counter.length() > 6 or counter == "1层":
		counter = ""
	var caption := _colored((title + " " + counter).strip_edges(), UiTheme.INK, 14 if title.length() <= 5 else 13)
	caption.name = "EffectCaption"
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return caption


func _retire_effects(entries: Array[Dictionary]) -> void:
	if UiTheme.reduced_motion or not is_instance_valid(_effect_icons) or not _effect_icons.is_visible_in_tree():
		return
	var kept := {}
	for entry in entries:
		kept[entry.key] = true
	var visible_area := (_effect_icons.get_parent() as Control).get_global_rect()
	for badge: Control in _effect_icons.get_children():
		if kept.has(badge.get_meta("effect_key")) or not visible_area.encloses(badge.get_global_rect()):
			continue
		var origin := badge.global_position
		badge.reparent(_flight_layer)
		badge.global_position = origin
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.focus_mode = Control.FOCUS_NONE
		badge.pivot_offset = badge.size * 0.5
		var tween := badge.create_tween().set_parallel()
		tween.tween_property(badge, "scale", Vector2(0.78, 0.78), 0.22)
		tween.tween_property(badge, "modulate:a", 0.0, 0.22)
		tween.chain().tween_callback(badge.queue_free)


## Buff gain feedback: a newly gained or refreshed effect pops in once.
func _announce_badge(badge: Control, entry: Dictionary) -> void:
	if not entry["recent_change"] or not entry["current_change"]:
		return
	var token := "%s|%s|%s" % [entry["key"], str(entry["changed_turn"]), str(entry["change_order"])]
	if _announced_effects.has(token):
		return
	_announced_effects[token] = true
	_pop_control(badge, 0.6, 0.24)


func _pop_control(control: Control, from_scale: float, seconds: float) -> void:
	if UiTheme.reduced_motion or not control.is_inside_tree():
		return
	var basis := control.size if control.size.x > 0.0 else control.custom_minimum_size
	if basis.x <= 0.0:
		return
	control.pivot_offset = basis * 0.5
	control.scale = Vector2(from_scale, from_scale)
	var tween := control.create_tween()
	tween.tween_property(control, "scale", Vector2.ONE, seconds).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _statuses_signature(entries: Array[Dictionary]) -> String:
	var parts := PackedStringArray(["cards:%d" % _state.cards_played_this_turn])
	for entry in entries:
		parts.append("%s|%s|%s|%s|%s|%s|%s|%s" % [
			entry["key"],
			entry["icon"],
			str(entry.get("value_text", entry["counter"])),
			str(entry["counter"]),
			entry["tooltip"],
			str(entry["recent_change"]), str(entry["current_change"]), str(entry["change_order"]),
		])
	return "\n".join(parts)


func _open_ledger(selected: StringName = &"") -> void:
	_cabinet_report.show_members(_state, _labels(), selected)


func _update_contribution(badge: CabinetPortrait) -> void:
	var stats: Dictionary = _state.cabinet_stats.get(badge.cabinet_id, {})
	var count := int(stats.get("count", 0))
	var previous := int(_cabinet_counts.get(badge.cabinet_id, count))
	badge.show_contribution(stats, count > previous)
	_cabinet_counts[badge.cabinet_id] = count


func _render_cabinets() -> void:
	_ledger_button.visible = not _state.cabinets.is_empty()
	var ids := PackedStringArray()
	for cabinet in _state.cabinets:
		ids.append(String(cabinet.id))
	var signature := "|".join(ids)
	if signature == _cabinet_signature:
		for badge in _cabinets_box.get_children():
			if badge is CabinetPortrait:
				_update_contribution(badge)
		return
	_cabinet_signature = signature
	_clear(_cabinets_box)
	if _state.cabinets.is_empty():
		var empty_cab := _colored("在财年会议任命阁员", UiTheme.MUTED)
		empty_cab.add_theme_font_size_override("font_size", 14)
		_cabinets_box.add_child(empty_cab)
		_set_cabinet_size(Vector2(210.0, 26.0))
		return
	_set_cabinet_size(Vector2(clampf(float(_state.cabinets.size()) * 62.0 + 12.0, 210.0, 560.0), 78.0))
	for cabinet in _state.cabinets:
		var badge := CabinetPortrait.new()
		badge.setup(cabinet, _labels())
		_cabinets_box.add_child(badge)
		badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var caption := _colored(cabinet.display_name.left(4), UiTheme.INK, 14)
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.position = Vector2(-3, 55)
		caption.size = Vector2(60, 19)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.add_child(caption)
		badge.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		badge.pressed.connect(_open_ledger.bind(cabinet.id))
		_update_contribution(badge)
		if not _announced_cabinets.has(cabinet.id):
			_announced_cabinets[cabinet.id] = true
			_pop_control(badge, 0.7, 0.26)


func _set_cabinet_size(target_size: Vector2) -> void:
	var scroll := _cabinets_box.get_parent() as Control
	if scroll != null:
		scroll.custom_minimum_size = target_size


func _render_aids() -> void:
	var sim := controller.simulation
	_aids_title.text = "外部援助 %d/%d" % [sim.aid_count(), sim.aid_capacity()]
	var parts := PackedStringArray([str(_busy()), str(_state.run_status), str(sim.aid_capacity())])
	for entry in _state.aids:
		var definition: AidDef = entry["def"]
		parts.append("%s:%d" % [definition.id, int(entry["uses"])])
	var signature := "\n".join(parts)
	if signature == _aids_signature:
		return
	_aids_signature = signature
	_clear(_aids_box)
	var aid_scroll := _aids_box.get_parent() as Control
	if _state.aids.is_empty():
		var empty_aid := _colored("领取援助后在此使用", UiTheme.MUTED)
		empty_aid.add_theme_font_size_override("font_size", 14)
		_aids_box.add_child(empty_aid)
		if aid_scroll != null:
			aid_scroll.custom_minimum_size = Vector2(190.0, 26.0)
		return
	if aid_scroll != null:
		aid_scroll.custom_minimum_size = Vector2(clampf(float(_state.aids.size()) * 118.0 + 8.0, 220.0, 380.0), 68.0)
	for entry in _state.aids:
		var definition: AidDef = entry["def"]
		var use := ImpactButton.new()
		use.text = definition.display_name + (" ×%d" % int(entry.uses) if int(entry.uses) > 1 else "")
		use.prose = definition.description
		use.custom_minimum_size = Vector2(110, 64)
		use.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		use.theme_type_variation = "AidButton"
		use.tooltip_text = "%s\n%s" % [definition.display_name, TextFormatter.effects_text(_labels(), definition.effects)]
		use.disabled = _busy() or _state.run_status != GameState.RunStatus.RUNNING
		var aid_id: StringName = definition.id
		use.pressed.connect(func() -> void: _dispatch(Command.use_aid(aid_id)))
		_aids_box.add_child(use)
		if not _announced_aids.has(aid_id):
			_announced_aids[aid_id] = true
			_pop_control(use, 0.75, 0.24)


func _render_hand() -> void:
	_clear_preview()
	if _state.turn == _cleared_turn:
		_clear(_hand_box)
		_hand_signature = UNSET_SIGNATURE
		return
	var signature := _hand_content_signature()
	if signature == _hand_signature:
		return
	_hand_signature = signature
	_clear(_hand_box)
	if _state.hand.is_empty():
		_hand_box.custom_minimum_size = Vector2.ZERO
		_hand_box.add_child(_label("（暂无待审提案）"))
		_hand_scroll.custom_minimum_size.y = 340
		return
	for card_id in _state.hand:
		var card: CardDef = controller.cards.get(card_id)
		if card == null:
			continue
		var costs := controller.simulation.card_costs(card_id)
		var budget_text := str(costs["budget"])
		var political_text := str(costs["political"])
		if int(costs["budget"]) != card.cost:
			budget_text += "（原%d）" % card.cost
		if int(costs["political"]) != card.political_cost:
			political_text += "（原%d）" % card.political_cost
		var button := CardButton.new()
		button.preview_card = card
		button.preview_labels = _labels()
		button.tooltip_text = "%s\n%s" % [card.display_name, TextFormatter.effects_text(_labels(), card.effects, card.card_type)]
		if not costs.get("hand_requirement_met", true):
			button.tooltip_text += "\n还需 1 张手牌"
		button.preview_budget = budget_text
		button.preview_political = political_text
		for id in costs["sources"]:
			button.tooltip_text += "\n★ " + controller.statuses[id].display_name + "减免"
		button.custom_minimum_size = Vector2(CardFace.HAND_MIN_WIDTH, CardFace.HEIGHT)
		button.disabled = _hand_card_disabled(costs)
		CardFace.style(button, card.rarity, not button.disabled)
		button.pressed.connect(func() -> void: _play_card_from_hand(card_id, button))
		button.mouse_entered.connect(func() -> void: _preview_card(card, not button.disabled))
		button.mouse_exited.connect(_clear_preview)
		_hand_box.add_child(button)
		var margin := CardFace.fill(button, card, _labels(), str(costs["budget"]), str(costs["political"]), {"hand": true})
		margin.get_node("ContentMargin").modulate.a = 0.78 if button.disabled else 1.0
		button.enable_lift(margin)
		button.minimum_size_changed.connect(_layout_hand_height)
		button.minimum_size_changed.connect(_layout_hand_fan, CONNECT_DEFERRED)
	_layout_hand_height()
	_layout_hand_fan()


## Cards rest in an organic asymmetric fan: slightly tilted angles around the arc.
func _layout_hand_fan() -> void:
	if not is_instance_valid(_hand_box):
		return
	var cards: Array[CardButton] = []
	for child in _hand_box.get_children():
		if child is CardButton:
			cards.append(child)
	var count := cards.size()
	if count == 0:
		_hand_box.custom_minimum_size = Vector2.ZERO
		return
	# Reserve the real viewport width. When the fifth proposal just fits,
	# straighten the row. Extra proposals scroll rather than hiding their text.
	var width := floorf(_hand_scroll.size.x - 24)
	if _hand_scroll.get_v_scroll_bar().visible:
		width -= _hand_scroll.get_v_scroll_bar().size.x
	var minimum := CardFace.HAND_MIN_WIDTH
	for card in cards:
		minimum = maxf(minimum, card.get_combined_minimum_size().x)
	var gap := 12.0 if width >= count * (CardFace.WIDTH + 12) else 6.0
	var card_width := maxf(minimum, minf(CardFace.WIDTH, floorf((width - gap * (count - 1)) / count)))
	var total := card_width * count + gap * (count - 1)
	_hand_box.custom_minimum_size.x = total
	var start := maxf(0.0, (width - total) * 0.5)
	var middle := (count - 1) * 0.5
	for index in count:
		var card := cards[index]
		card.size = Vector2(card_width, card.get_combined_minimum_size().y)
		var t := (index - middle) / maxf(middle, 1.0)
		var angle := deg_to_rad(t * 1.4) if gap >= 12 else 0.0
		var lift_room := maxf(0.0, _hand_scroll.size.y - card.size.y - 28.0)
		var arc := minf(lift_room, 8.0 * t * t)
		card.position = Vector2(start + index * (card_width + gap), arc).round()
		card.set_rest_pose(angle, index + 1)


## Hovering a card highlights targets and previews its live effect on indicators.
func _preview_card(card: CardDef, simulate: bool = true) -> void:
	_clear_preview()
	if card == null or _flight_active or _pile_motion_active or _settlement_active:
		return
	if simulate and controller != null and controller.simulation != null and _state != null and _state.run_status == GameState.RunStatus.RUNNING:
		if _hover_cache_sig != _forecast_signature:
			_hover_cache.clear()
			_hover_cache_sig = _forecast_signature
		var data: Dictionary = _hover_cache.get(card.id, {})
		if data.is_empty() and not _hover_cache.has(card.id):
			data = controller.simulation.forecast_after_card(card.id)
			_hover_cache[card.id] = data
		_hover_immediate = data.get("immediate")
		_hover_next = data.get("next")
		if _hover_immediate != null:
			_forecast_change.preview(card.display_name, controller.simulation, _forecast_next, _hover_next)
			_budget_amount.preview_change(_hover_immediate.budget - _state.budget)
			_political_amount.preview_change(_hover_immediate.political_capital - _state.political_capital)
			var economy := controller.simulation.economy
			var goals := _goal_marks()
			for row in _indicator_rows:
				_refresh_indicator_row(row, economy, goals, false)


func _clear_preview() -> void:
	if _hover_immediate != null or _hover_next != null:
		_hover_immediate = null
		_hover_next = null
		_forecast_change.end_preview()
		_budget_amount.preview_change(0)
		_political_amount.preview_change(0)
		if controller != null and controller.simulation != null and _state != null and not _indicator_rows.is_empty():
			var economy := controller.simulation.economy
			var goals := _goal_marks()
			for row in _indicator_rows:
				_refresh_indicator_row(row, economy, goals, false)


func _layout_hand_height() -> void:
	if not is_instance_valid(_hand_box) or not is_instance_valid(_hand_scroll):
		return
	var tallest := 0.0
	for child in _hand_box.get_children():
		if child is CardButton:
			tallest = maxf(tallest, child.get_combined_minimum_size().y)
	# Long descriptions should not clip every card's bottom merely because one
	# reform needs a few extra lines. Retain scrolling for truly oversized text.
	var height := clampf(tallest + 46, 348, maxf(348, get_viewport_rect().size.y - 608))
	# Reserve space for the fan only where it fits. Taller cards already sit
	# higher in the arc. Preserve their full height for vertical scrolling.
	_hand_box.custom_minimum_size.y = tallest + clampf(height - tallest - 24, 0, 11)
	_hand_scroll.custom_minimum_size.y = height


func _hand_content_signature() -> String:
	var parts := PackedStringArray([
		str(_state.run_status),
		"busy" if _busy() else "ready",
		str(_state.budget),
		str(_state.political_capital),
	])
	for card_id in _state.hand:
		var card: CardDef = controller.cards.get(card_id)
		if card == null:
			parts.append("%s:missing" % card_id)
			continue
		var costs := controller.simulation.card_costs(card_id)
		parts.append("%s|%s|%s|%s|%s" % [
			card_id,
			str(costs["budget"]),
			str(costs["political"]),
			var_to_str(costs["sources"]),
			str(_hand_card_disabled(costs)),
		])
	return "\n".join(parts)


func _hand_card_disabled(costs: Dictionary) -> bool:
	return _busy() or _state.run_status != GameState.RunStatus.RUNNING \
		or not costs.get("hand_requirement_met", true) \
		or not controller.simulation.can_spend_budget(int(costs["budget"])) \
		or (int(costs["political"]) > 0 and _state.political_capital < int(costs["political"]))


func _render_log() -> void:
	_sync_log()
	if _chronicle.visible:
		_sync_chronicle()
	_render_forecast()


func _sync_chronicle() -> void:
	var entries: Array = _state.flags.get("story_chronicle", [])
	if entries.size() == _chronicle_size:
		return
	_chronicle_size = entries.size()
	var recent := entries.duplicate()
	recent.reverse()
	_chronicle.text = "尚无记事。" if recent.is_empty() else "\n\n".join(recent)
	_chronicle.scroll_to_line(0)


func _sync_log() -> void:
	if _log == null:
		return
	var first := _turn_start_line if _turn_filter.button_pressed else 0
	if first != _log_first or _log_rendered_lines > _log_lines.size():
		_log.clear()
		_log_first = first
		_log_rendered_lines = first
	var appended := false
	while _log_rendered_lines < _log_lines.size():
		if _log_rendered_lines > _log_first:
			_log.append_text("\n")
		var line := _log_lines[_log_rendered_lines]
		if line.begins_with("━━"):
			_log.append_text("[color=#%s]%s[/color]" % [UiTheme.ACCENT_DARK.to_html(false), line])
		else:
			_log.append_text(ImpactText.highlight_bbcode(TextFormatter.compact_units(line), true))
		_log_rendered_lines += 1
		appended = true
	if appended and _log.is_visible_in_tree():
		_log.scroll_to_line(maxi(0, _log.get_line_count() - 1))


func _append_log_line(line: String, starts_turn: bool = false) -> void:
	if starts_turn:
		_turn_start_line = _log_lines.size()
	_log_lines.append(line)
	if _log_lines.size() > LOG_LIMIT:
		_log_lines.remove_at(0)
		_turn_start_line = maxi(0, _turn_start_line - 1)
		if _log_first == 0 and _log_rendered_lines > 0:
			_log.remove_paragraph(0)
		_log_first = maxi(0, _log_first - 1)
		_log_rendered_lines = maxi(0, _log_rendered_lines - 1)
	_sync_log()


func _clear_log() -> void:
	_log_lines.clear()
	_log_rendered_lines = 0
	_log_first = 0
	_turn_start_line = 0
	if _log != null:
		_log.clear()


func _scroll_log_to_end() -> void:
	if _log == null or _log_rendered_lines == 0:
		return
	_log.scroll_to_line(maxi(0, _log.get_line_count() - 1))


func _render_forecast() -> void:
	if _forecast == null or not _game_page.visible:
		return
	var signature := _forecast_state_signature()
	if not _forecast_dirty and signature == _forecast_signature:
		return
	var next := controller.simulation.forecast_next_turn()
	_forecast_next = next
	_gdp_timeline.update_series(_state.gdp_history, controller.simulation.economy.value(next, &"gdp") if next != null else 0.0, _fast_play or _fast_settlement)
	_hover_cache.clear()
	_forecast.text = EconomyForecast.from_state(controller.simulation, _labels(), next, false, true)
	_calculation_map.render(controller.simulation, next)
	_render_growth_strip(next)
	_update_forecast_change(next)
	_parameters.text = ImpactText.highlight_bbcode("[b]结算公式[/b]\n%s\n\n%s" % [EconomyForecast.formulas(controller.simulation), EconomyForecast.parameters(controller.simulation, _labels())])
	_forecast_signature = signature
	_forecast_dirty = false
	_forecast_build_count += 1


## The growth formula as one inline bar, so the common case needs no window.
func _render_growth_strip(next: GameState) -> void:
	if not is_instance_valid(_growth_bar):
		return
	if next == null:
		_growth_bar.visible = false
		return
	var terms: Array = []
	var total := 0.0
	for branch: Dictionary in EconomyCalculation.branches(controller.simulation, next):
		if branch["key"] != "growth_now":
			continue
		total = float(branch["value"])
		for term: Dictionary in EconomyCalculation.flatten_terms(branch):
			var value := float(term["value"])
			if is_zero_approx(value):
				continue
			terms.append({"title": term["title"], "value": value, "detail": str(term.get("tooltip", ""))})
	_growth_bar.visible = true
	_growth_bar.set_terms(terms, total)


func _forecast_state_signature() -> String:
	var sim := controller.simulation
	var parts := PackedStringArray([
		"%d|%d|%d|%d|%d|%d|%d|%d|%s" % [
			_state.turn, _state.turn_in_year, _state.year, _state.budget,
			_state.political_capital, _state.run_status, _state.cards_played_this_turn,
			_state.investments_played_this_turn, str(_state.base_budget_retention),
		],
		str(_state.base_annual_income),
		String(_state.scenario_id),
		str(_state.seed_value),
		String(_state.pending_event),
		var_to_str(_state.pending_event_choices),
		var_to_str(_state.indicators),
		var_to_str(_state.deck),
		var_to_str(_state.hand),
		var_to_str(_state.discard),
		var_to_str(_state.played_cards_this_turn),
		var_to_str(_state.flags),
		var_to_str(sim.economy.indicator_ids),
		var_to_str(sim.economy.derived_ids),
		var_to_str(sim.economy.bounds),
		var_to_str(sim.economy.equations.keys()),
		var_to_str(sim.economy.base_coefficients),
		var_to_str(sim.economy.scenario_coefficients),
		var_to_str(sim.rules),
		str(sim.turns.phase),
		str(sim.rng.snapshot().next_int(1_000_000_000)),
	])
	for modifier in _state.modifiers:
		parts.append("%s|%s|%d|%s|%d|%s|%d|%s|%d|%s" % [
			modifier.scope, modifier.target, modifier.op, str(modifier.value),
			modifier.remaining_turns, modifier.source, modifier.stacks, modifier.rule, modifier.ready_turn, var_to_str(modifier.data),
		])
	for cabinet in _state.cabinets:
		parts.append(String(cabinet.id))
	for entry in _state.aids:
		var definition: AidDef = entry["def"]
		parts.append("%s:%d" % [definition.id, int(entry["uses"])])
	for group in _state.pending_rewards:
		parts.append(str(group.get("type", "")))
		for option in group.get("options", []):
			var reward: Reward = option
			parts.append("%d:%s:%s" % [reward.type, reward.id, reward.label])
	return "\n".join(parts)


func _is_annual_meeting() -> bool:
	return _state != null and _state.run_status == GameState.RunStatus.RUNNING \
		and _state.pending_event == &"" and not _state.pending_rewards.is_empty() \
		and not _state.pending_rewards[0].has("event") \
		and not _state.pending_rewards[0].get("turn_reward", false) \
		and not _state.flags.get("pending_retain", false) and not _state.flags.get("pending_review", false) \
		and _state.flags.get("pending_discard_draw", []).is_empty()


func _reward_container() -> VBoxContainer:
	return _meeting_page.content if _is_annual_meeting() else _overlay_box


func _fit_overlay() -> void:
	# Size the dialog to its own content, so a full hand never hides a row.
	var limit := maxf(1.0, _overlay_root.size.y - 48.0)
	var needed := _overlay_panel.get_combined_minimum_size().y
	if _overlay_box.get_child_count() == 0:
		needed = 810.0 if _state != null and _state.pending_event_choices.size() >= 3 else 650.0
	_overlay_scroll.custom_minimum_size.y = minf(needed, limit)


## Measure the dialog once its new content has been laid out.
func _refit_overlay() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_inside_tree():
		return
	_fit_overlay()


func _render_overlay() -> void:
	if _settlement_active or _pile_motion_active or _interlude_active:
		_overlay_root.hide()
		return
	# Visibility is not content: animations temporarily hide an existing panel.
	# Restore it even when the cached signature says its children can be reused.
	_overlay_root.visible = not _is_annual_meeting() and (
		_state.run_status != GameState.RunStatus.RUNNING or _state.pending_event != &"" \
		or not _state.pending_rewards.is_empty() or _state.flags.get("pending_retain", false) \
		or _state.flags.get("pending_review", false) or not _state.flags.get("pending_discard_draw", []).is_empty())
	var variation: StringName = &"EventPanel" if _state.pending_event != &"" and _state.run_status == GameState.RunStatus.RUNNING else &""
	if _overlay_panel.theme_type_variation != variation:
		_overlay_panel.theme_type_variation = variation
	var signature := _overlay_content_signature()
	if signature == _overlay_signature:
		return
	_overlay_signature = signature
	_number_choices.clear()
	_overlay_scroll.scroll_vertical = 0
	_fit_overlay()
	_refit_overlay.call_deferred()
	_clear(_overlay_box)
	_clear(_meeting_page.content)
	if _state.run_status != GameState.RunStatus.RUNNING:
		_show_result()
		return
	if not _state.flags.get("pending_discard_draw", []).is_empty():
		_show_hand_choice(false, true)
		return
	if _state.flags.get("pending_retain", false):
		_show_hand_choice(true)
		return
	if _state.flags.get("pending_review", false):
		_show_hand_choice(false)
		return
	if _state.pending_event != &"":
		if enable_interludes and _try_start_interlude(&"before_event", _state.pending_event):
			_overlay_root.hide()
			return
		_show_event()
		return
	if not _state.pending_rewards.is_empty():
		_show_rewards()
		return
	_reward_group_index = -1
	_overlay_root.visible = false


func _overlay_content_signature() -> String:
	if _state.run_status != GameState.RunStatus.RUNNING:
		return "result:%d|%d|%s|%s|%d|%s" % [
			_state.run_status, _state.year, str(_state.flags.get("loss_reason", "")),
			_indicator_summary(), _state.seed_value, str(_state.turn),
		]
	if not _state.flags.get("pending_discard_draw", []).is_empty():
		return "discard:%s:%s" % [var_to_str(_state.hand), var_to_str(_state.flags["pending_discard_draw"])]
	if _state.flags.get("pending_retain", false):
		return "retain:%s" % var_to_str(_state.hand)
	if _state.flags.get("pending_review", false):
		return "review:%s" % var_to_str(_state.hand)
	if _state.pending_event != &"":
		var event_parts := PackedStringArray(["event", String(_state.pending_event), str(_state.pending_event_choices.size())])
		for index in range(_state.pending_event_choices.size()):
			var choice: Dictionary = _state.pending_event_choices[index]
			event_parts.append("%s|%s|%s" % [
				str(choice.get("label", "")),
				str(choice.get("description", "")),
				str(controller.simulation.event_choice_available(index)),
			])
		return "\n".join(event_parts)
	if not _state.pending_rewards.is_empty():
		var reward_parts := PackedStringArray(["rewards", str(_reward_group_index)])
		reward_parts.append("at:%d:%d:%d" % [_state.year, _state.turn, _state.turn_in_year])
		reward_parts.append("odds:%s:%s:%s" % [
			TextFormatter.fmt(controller.simulation.rarity_weight(&"common")),
			TextFormatter.fmt(controller.simulation.rarity_weight(&"rare")),
			TextFormatter.fmt(controller.simulation.rarity_weight(&"legendary")),
		])
		for group in _state.pending_rewards:
			reward_parts.append("%s|%s|%s" % [str(group.get("type", "")), str(group.get("token", "")), str(group.get("removal_pending", false))])
			if group.get("removal_pending", false):
				reward_parts.append(var_to_str(controller.simulation.removable_cards()))
			for option in group.get("options", []):
				var reward: Reward = option
				reward_parts.append("%d:%s:%s" % [reward.type, reward.id, reward.label])
		return "\n".join(reward_parts)
	return "none"


func _show_hand_choice(retain: bool, discard_draw: bool = false) -> void:
	var title := "选择一张手牌保留到下回合" if retain else "弃掉一张手牌，再抽两张牌"
	if discard_draw:
		var request: Dictionary = _state.flags["pending_discard_draw"][0]
		title = "弃掉一张手牌，再抽%d张牌" % int(request.get("draw_count", 2))
	_overlay_box.add_child(_label(title + "  ·  数字键按顺序选牌"))
	var grid := GridContainer.new()
	grid.name = "HandChoices"
	# Keep a full hand within two rows; the dialog itself grows to fit them.
	grid.columns = clampi(ceili(_state.hand.size() / 2.0), 3, 5)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 12)
	_overlay_box.add_child(grid)
	for index in _state.hand.size():
		var card: CardDef = controller.cards.get(_state.hand[index])
		if card == null:
			continue
		var button := CardButton.new()
		button.preview_card = card
		button.preview_labels = _labels()
		button.preview_enabled = false
		button.custom_minimum_size = Vector2(CardFace.WIDTH, CardFace.HEIGHT)
		button.tooltip_text = TextFormatter.effects_text(_labels(), card.effects, card.card_type)
		button.accessibility_name = "%d  %s" % [index + 1, card.display_name]
		CardFace.style(button, card.rarity)
		grid.add_child(button)
		CardFace.fill(button, card, _labels(), str(card.cost), str(card.political_cost))
		_number_choices.append(button)
		var hand_index := index
		button.pressed.connect(func() -> void:
			if discard_draw:
				_dispatch(Command.choose_discard_card(hand_index))
			else:
				_dispatch(Command.choose_retained_card(hand_index) if retain else Command.choose_review_card(hand_index))
		)
	if discard_draw:
		_overlay_root.visible = true
		return
	var skip := Button.new()
	skip.text = "不保留" if retain else "跳过"
	skip.pressed.connect(func() -> void:
		_dispatch(Command.choose_retained_card(-1) if retain else Command.choose_review_card(-1))
	)
	_overlay_box.add_child(skip)
	_overlay_root.visible = true


func _review_summary() -> String:
	var sim := controller.simulation
	var goal := sim.current_goal()
	var lines := PackedStringArray()
	var first_term := sim._scenario.goal
	var route := str(sim._scenario.recovery_routes.get(String(_state.flags.get("recovery_route", "")), "复苏评审"))
	if _state.flags.has("review_ending"):
		for ending in sim._scenario.endings:
			if ending.id == _state.flags.review_ending:
				lines.append("%s · %s" % [route, ending.title])
				break
	elif _state.flags.has("arc_intervention"):
		lines.append("%s · 临时托管期满，转入改革" % route)
	else:
		var missed := PackedStringArray()
		for condition in first_term.conditions:
			if not condition.evaluate(_state, sim.economy):
				missed.append(TextFormatter.condition_text(_labels(), condition))
		lines.append("%s · 未达标项  %s" % [route, "、".join(missed)])
	var targets := PackedStringArray()
	for condition in goal.conditions:
		targets.append(TextFormatter.condition_text(_labels(), condition))
	lines.append("评审 GDP  %s    ·    %s" % [TextFormatter.fmt(_state.flags.review_gdp), goal.description])
	lines.append("第 %d 回合终审  %s" % [goal.after_turn + 1, "、".join(targets)])
	return "\n".join(lines)


func _choice_rules(choice: EventChoice) -> String:
	var parts := PackedStringArray()
	if not choice.requires_cabinets.is_empty():
		parts.append("内阁专属")
	if choice.recovery_route != &"":
		var routes := controller.simulation._scenario.recovery_routes
		parts.append("路线「%s」" % routes.get(String(choice.recovery_route), choice.recovery_route))
	for effect in controller.simulation.event_effects(choice.effects):
		parts.append(TextFormatter.effect_text(_labels(), effect))
	if not choice.card_reward.is_empty():
		var destination := "手牌" if choice.card_reward.get("destination", "hand") == "hand" else "牌库"
		parts.append("自选 1 张 → " + destination)
	return TextFormatter.compact_units(TextFormatter.compact_indicators("  ·  ".join(parts), _labels()))


func open_interlude(interlude: InterludeDef, skip_title_card: bool = false, instant_text: bool = false) -> void:
	if interlude == null or interlude.lines.is_empty() or _interlude_overlay == null:
		return
	_interlude_active = true
	_shown_interludes[interlude.id] = true
	if is_instance_valid(_overlay_root):
		_overlay_root.hide()
	_interlude_overlay.play(interlude, skip_title_card, instant_text)


func _try_start_interlude(trigger: StringName, event_id: StringName = &"") -> bool:
	if controller == null or _state == null or _interlude_overlay == null:
		return false
	var keys := controller.interludes.keys()
	keys.sort()
	for id in keys:
		if _shown_interludes.has(id):
			continue
		var interlude: InterludeDef = controller.interludes[id]
		if interlude != null and interlude.matches(_state, trigger, event_id):
			open_interlude(interlude)
			return true
	return false


func _on_interlude_finished(_id: StringName) -> void:
	_interlude_active = false
	_overlay_signature = UNSET_SIGNATURE
	_render_overlay()


func _show_event() -> void:
	var definition: EconomyEventDef = controller.events.get(_state.pending_event)
	var title := Label.new()
	title.text = definition.title if definition != null else String(_state.pending_event)
	title.add_theme_font_override("font", UiTheme.display_font())
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", UiTheme.CRIMSON)
	_overlay_box.add_child(title)
	var byline := HBoxContainer.new()
	byline.add_theme_constant_override("separation", 16)
	_overlay_box.add_child(byline)
	var review_turn := _state.flags.has("review_gdp") and _state.turn == int(controller.simulation._scenario.goal.review.get("turn", -1))
	var crisis := _state.pending_event in [&"arcadia_ev_black_thursday", &"arcadia_ev_bank_panic", &"arcadia_ev_credit_freeze"]
	var seal := _ink_stamp("评审" if review_turn else ("急件" if crisis else "机密"))
	byline.add_child(seal)
	if (review_turn or crisis) and not UiTheme.reduced_motion and not _fast_play:
		# Emphasize the seal independently. Choices remain available immediately.
		var stamp := seal.get_child(0) as Control
		stamp.pivot_offset = Vector2(32, 14)
		stamp.scale = Vector2(1.6, 1.6)
		stamp.modulate.a = 0.0
		var emphasis := stamp.create_tween()
		emphasis.tween_interval(0.12)
		emphasis.tween_property(stamp, "modulate:a", 1.0, 0.14)
		emphasis.parallel().tween_property(stamp, "scale", Vector2.ONE, 0.44).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var header := Label.new()
	header.text = "财政与内务部 · 第 %d 财年 · 总第 %d 回合" % [_state.year, _state.turn]
	header.add_theme_font_size_override("font_size", 15)
	header.add_theme_color_override("font_color", UiTheme.MUTED)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	byline.add_child(header)
	if definition != null and definition.act != "":
		var act_label := _colored(definition.act, UiTheme.CRIMSON)
		act_label.add_theme_font_size_override("font_size", 15)
		byline.add_child(act_label)
	var art_id: StringName = definition.art_id if definition != null and definition.art_id != &"" else _state.pending_event
	var illustration := ArtAssets.event_picture(art_id)
	if illustration != null:
		_overlay_box.add_child(illustration)
	if definition != null and definition.description != "":
		var story := NarrativeText.create(definition.description, UiTheme.TEXT, 18)
		story.custom_minimum_size.x = 460
		_overlay_box.add_child(story)
	if _state.flags.has("review_gdp") and _state.turn == int(controller.simulation._scenario.goal.review.get("turn", -1)):
		_overlay_box.add_child(HSeparator.new())
		_overlay_box.add_child(_colored("评审结果与新目标", UiTheme.ACCENT_DARK))
		var review := _wrapped(_review_summary(), UiTheme.ACCENT_DARK, 460)
		review.name = "ReviewSummary"
		_overlay_box.add_child(review)
	var choice_gap := Control.new()
	choice_gap.custom_minimum_size.y = 4
	_overlay_box.add_child(choice_gap)
	_overlay_box.add_child(UiTheme.hairline(false, Color(UiTheme.PANEL_BORDER, 0.55)))
	if _state.pending_event_choices.is_empty():
		if definition != null and not definition.effects.is_empty():
			_overlay_box.add_child(_colored("影响", UiTheme.CRIMSON))
			_overlay_box.add_child(_wrapped(TextFormatter.compact_units(TextFormatter.effects_text(_labels(), controller.simulation.event_effects(definition.effects))), UiTheme.TEXT, 460.0))
		var cont := Button.new()
		cont.text = "继续"
		cont.theme_type_variation = "EventChoice"
		cont.pressed.connect(func() -> void: _dispatch(Command.resolve_event(-1)))
		_overlay_box.add_child(cont)
	else:
		for index in range(_state.pending_event_choices.size()):
			var choice: Dictionary = _state.pending_event_choices[index]
			var button := Button.new()
			button.theme_type_variation = "EventChoice"
			button.text = str(choice.get("label", "..."))
			if str(choice.get("description", "")) != "":
				button.text += "  " + str(choice.description)
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			button.disabled = not controller.simulation.event_choice_available(index)
			if button.disabled:
				button.tooltip_text = controller.simulation.event_choice_lock_reason(index)
			var rules := ""
			if definition != null and index < definition.choices.size():
				rules = _choice_rules(definition.choices[index])
			ImpactText.on_choice(button, rules, button.tooltip_text)
			var choice_index := index
			button.pressed.connect(func() -> void: _dispatch(Command.resolve_event(choice_index)))
			_overlay_box.add_child(button)
	_overlay_root.visible = true


## A dry ink stamp: crimson double rule, no rotation so it stays orthogonal.
func _ink_stamp(text: String) -> Control:
	var holder := HBoxContainer.new()
	var seal := PanelContainer.new()
	seal.add_theme_stylebox_override("panel", UiTheme.button_style(Color(0.0, 0.0, 0.0, 0.0), UiTheme.CRIMSON, 2, 12, 3))
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", UiTheme.display_font())
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", UiTheme.CRIMSON)
	seal.add_child(label)
	holder.add_child(seal)
	return holder


func _show_rewards() -> void:
	for index in _state.pending_rewards.size():
		if _state.pending_rewards[index].get("removal_pending", false):
			_show_card_removal(index)
			return
	if _state.pending_rewards[0].has("event") or _state.pending_rewards[0].get("turn_reward", false):
		_reward_group_index = 0
		_show_reward_options(0)
		return
	if _reward_group_index >= _state.pending_rewards.size():
		_reward_group_index = -1
	if _reward_group_index >= 0:
		_show_reward_options(_reward_group_index)
		return
	_meeting_page.show_agenda(controller, _open_meeting_group, _continue_meeting)
	_overlay_root.visible = not _is_annual_meeting()


func _open_meeting_group(index: int) -> void:
	_reward_group_index = index
	_overlay_signature = UNSET_SIGNATURE
	_render_overlay()


func _continue_meeting() -> void:
	for index in _state.pending_rewards.size():
		var group: Dictionary = _state.pending_rewards[index]
		if int(group.get("type", -1)) == Reward.Type.CARD:
			_claim_reward(index, -1, str(group.get("token", "")))
			return
	_dispatch(Command.choose_reward([]))


func _show_card_removal(group_index: int) -> void:
	var group: Dictionary = _state.pending_rewards[group_index]
	var token := str(group.get("token", ""))
	var box := _reward_container()
	box.add_child(_label("删除一张牌"))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 16)
	box.add_child(grid)
	var cards := controller.simulation.removable_cards()
	cards.sort()
	for card_id in cards:
		var card: CardDef = controller.cards[card_id]
		var button := CardButton.new()
		button.preview_card = card
		button.preview_enabled = false
		button.custom_minimum_size = Vector2(CardFace.WIDTH, CardFace.HEIGHT)
		CardFace.style(button, card.rarity)
		grid.add_child(button)
		CardFace.fill(button, card, _labels(), str(card.cost), str(card.political_cost))
		var id: StringName = card_id
		button.pressed.connect(func() -> void:
			_dispatch(Command.choose_removed_card(group_index, token, id))
		)
	var skip := Button.new()
	skip.text = "不删牌"
	skip.pressed.connect(func() -> void:
		_dispatch(Command.choose_removed_card(group_index, token))
	)
	box.add_child(skip)
	_overlay_root.visible = not _is_annual_meeting()


func _show_reward_options(group_index: int) -> void:
	var group: Dictionary = _state.pending_rewards[group_index]
	var token := str(group.get("token", ""))
	var box := _reward_container()
	var title := _label(str(group.get("title", TYPE_LABELS.get(group.get("type"), "奖励"))))
	box.add_child(title)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	var options: Array = group.get("options", [])
	if options.is_empty() and group.get("turn_reward", false):
		box.add_child(_wrapped("援助栏位已满" if int(group.get("type", -1)) == Reward.Type.AID and controller.simulation.aid_count() >= controller.simulation.aid_capacity() else "暂无可领取的奖励", UiTheme.MUTED, 460.0))
	for option_index in options.size():
		var reward: Reward = options[option_index]
		var pick := option_index
		if reward.type == Reward.Type.CABINET:
			var cabinet: CabinetDef = controller.cabinets.get(reward.id)
			if cabinet == null:
				continue
			var file := PanelContainer.new()
			file.custom_minimum_size.x = 304
			file.add_theme_stylebox_override("panel", UiTheme.panel_style(UiTheme.BONE, UiTheme.PANEL_BORDER, 12, 1, 16))
			row.add_child(file)
			var column := VBoxContainer.new()
			column.add_theme_constant_override("separation", 10)
			file.add_child(column)
			var identity := HBoxContainer.new()
			identity.add_theme_constant_override("separation", 12)
			column.add_child(identity)
			var portrait := CabinetPortrait.new()
			portrait.setup(cabinet, _labels())
			portrait.custom_minimum_size = Vector2(78, 78)
			portrait.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			portrait.pressed.connect(func() -> void: _claim_reward(group_index, pick, token))
			identity.add_child(portrait)
			var headline := VBoxContainer.new()
			headline.alignment = BoxContainer.ALIGNMENT_CENTER
			identity.add_child(headline)
			var member := _colored(cabinet.display_name, UiTheme.INK, 22)
			member.add_theme_font_override("font", UiTheme.card_title_font())
			headline.add_child(member)
			headline.add_child(_colored(TextFormatter.rarity_name(_labels(), cabinet.rarity) + " · " + cabinet.specialty, UiTheme.rarity_color(cabinet.rarity), 15))
			column.add_child(UiTheme.hairline(false, UiTheme.PANEL_BORDER))
			var rule := _wrapped(cabinet.rule_text, UiTheme.INK, 268)
			rule.add_theme_constant_override("line_separation", 5)
			rule.size_flags_vertical = Control.SIZE_EXPAND_FILL
			rule.name = "CabinetAbility"
			column.add_child(rule)
			var appoint := ImpactButton.new()
			appoint.text = "任命" + cabinet.display_name
			appoint.tooltip_text = cabinet.rule_text
			_number_choices.append(appoint)
			appoint.pressed.connect(func() -> void: _claim_reward(group_index, pick, token))
			column.add_child(appoint)
			continue
		var card: CardDef = controller.cards.get(reward.id) if reward.type == Reward.Type.CARD else CardFace.aid_card(controller.aids[reward.id], controller.simulation.aid_gain_amount(reward.id))
		if card == null:
			continue
		var button := CardButton.new()
		button.preview_card = card
		button.preview_aid = reward.type == Reward.Type.AID
		button.preview_enabled = false
		button.custom_minimum_size = Vector2(CardFace.WIDTH, CardFace.HEIGHT)
		button.disabled = not controller.simulation.reward_option_available(group, reward)
		button.tooltip_text = ""
		CardFace.style(button, card.rarity)
		row.add_child(button)
		var face := CardFace.fill(button, card, _labels(), str(card.cost), str(card.political_cost), {"aid": reward.type == Reward.Type.AID})
		button.enable_lift(face)
		const REWARD_ANGLES := [-0.022, 0.008, 0.024]
		button.set_rest_pose(REWARD_ANGLES[option_index % REWARD_ANGLES.size()], option_index + 1)
		_number_choices.append(button)
		button.pressed.connect(func() -> void: _claim_reward(group_index, pick, token))
	# The same shortcut as the hand choice, so say so when it can be used.
	if _number_choices.size() >= 2:
		title.text += "  ·  数字键按顺序选牌"
	if not group.has("event") and not group.get("turn_reward", false):
		var back := Button.new()
		back.text = "返回"
		back.pressed.connect(func() -> void:
			_reward_group_index = -1
			_overlay_signature = UNSET_SIGNATURE
			_render_overlay()
		)
		box.add_child(back)
	var skip := Button.new()
	skip.text = "放弃奖励" if group.get("turn_reward", false) else "跳过"
	skip.pressed.connect(func() -> void: _claim_reward(group_index, -1, token))
	box.add_child(skip)
	_overlay_root.visible = not _is_annual_meeting()


func _claim_reward(group_index: int, option_index: int, token: String) -> void:
	if group_index < 0 or group_index >= _state.pending_rewards.size():
		return
	_reward_group_index = -1
	_dispatch(Command.claim_reward(group_index, option_index, token))


func _show_result() -> void:
	var won := _state.run_status == GameState.RunStatus.WON
	var ending := controller.simulation.resolve_ending()
	var title := Label.new()
	title.text = ending.title if ending != null and ending.title != "" else ("目标达成" if won else "计划失败")
	title.add_theme_font_override("font", UiTheme.display_font())
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", UiTheme.POSITIVE if won else UiTheme.NEGATIVE)
	_overlay_box.add_child(title)
	if ending != null and ending.subtitle != "":
		_overlay_box.add_child(_colored(ending.subtitle, UiTheme.ACCENT_DARK if won else UiTheme.MUTED))
	if ending != null and ending.epilogue != "":
		var epilogue := NarrativeText.create(ending.epilogue, UiTheme.TEXT, 17)
		epilogue.custom_minimum_size.x = 520
		_overlay_box.add_child(epilogue)
	elif not won:
		var reason := "任期届满，目标未达成。" if _state.flags.get("loss_reason", "") == "deadline" else "经济危机导致计划终止。"
		_overlay_box.add_child(_wrapped(reason, UiTheme.NEGATIVE, 520.0))
	var chronicle: Array = _state.flags.get("story_chronicle", [])
	if not chronicle.is_empty():
		_overlay_box.add_child(HSeparator.new())
		_overlay_box.add_child(_colored("执政纪要", UiTheme.ACCENT_DARK))
		var start_index := maxi(0, chronicle.size() - 4)
		for index in range(start_index, chronicle.size()):
			_overlay_box.add_child(NarrativeText.create("· " + str(chronicle[index]), UiTheme.MUTED, 16))
		if start_index > 0:
			var earlier := NarrativeText.create("\n\n".join(chronicle.slice(0, start_index)), UiTheme.MUTED, 16)
			var expand := Button.new()
			expand.text = "回顾此前 %d 条纪要" % start_index
			expand.toggle_mode = true
			earlier.hide()
			expand.toggled.connect(func(pressed: bool) -> void:
				earlier.visible = pressed
				expand.text = "收起往事" if pressed else "回顾此前 %d 条纪要" % start_index
			)
			_overlay_box.add_child(expand)
			_overlay_box.add_child(earlier)
	_overlay_box.add_child(HSeparator.new())
	_overlay_box.add_child(_wrapped("第 %d 财年 · 总回合 %d · %s" % [_state.year, _state.turn, _indicator_summary()], UiTheme.TEXT, 520.0))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	_overlay_box.add_child(actions)
	var retry := Button.new()
	retry.text = "再试一次"
	retry.custom_minimum_size = Vector2(140, 36)
	retry.theme_type_variation = "PrimaryButton"
	retry.pressed.connect(func() -> void: setup(controller, _state.scenario_id))
	actions.add_child(retry)
	if not _state.cabinets.is_empty():
		var report := Button.new()
		report.text = "内阁贡献"
		report.pressed.connect(_open_ledger)
		actions.add_child(report)
	var back := Button.new()
	back.text = "返回菜单"
	back.custom_minimum_size = Vector2(140, 36)
	back.pressed.connect(func() -> void: exit_requested.emit())
	actions.add_child(back)
	_overlay_root.visible = true


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.is_command_or_control_pressed() or event.alt_pressed or event.shift_pressed:
		return
	if not _built or not is_visible_in_tree() or _state == null or _state.run_status != GameState.RunStatus.RUNNING:
		return
	if _cabinet_report.visible or _calculation_map.overlay.visible or _settlement_active or _pile_motion_active or _flight_active:
		return
	var index: int = event.keycode - KEY_1
	if _overlay_root.visible or _meeting_page.visible:
		if index < 0 or index > 8 or index >= _number_choices.size():
			return
		var choice := _number_choices[index]
		if is_instance_valid(choice) and choice.is_visible_in_tree() and not choice.disabled:
			get_viewport().set_input_as_handled()
			choice.pressed.emit()
		return
	if _busy():
		return
	match event.keycode:
		KEY_L:
			_sidebar_button.button_pressed = not _sidebar_button.button_pressed
		KEY_E:
			_dispatch(Command.end_turn())
		_:
			if index < 0 or index > 8 or index >= _hand_box.get_child_count():
				return
			var button := _hand_box.get_child(index) as CardButton
			if button == null or button.disabled:
				return
			_hand_scroll.ensure_control_visible(button)
			_play_card_from_hand(button.preview_card.id, button)
	get_viewport().set_input_as_handled()


func _sync_action_button() -> void:
	_end_turn_button.disabled = _busy() or _flight_active or _state.run_status != GameState.RunStatus.RUNNING
	if _settlement_active:
		_end_turn_button.text = "结算中…"
	elif _flight_active:
		_end_turn_button.text = "签发中…"
	elif _pile_motion_active:
		_end_turn_button.text = "整理提案中…"
	else:
		_end_turn_button.text = "结束本回合"


func _dispatch(command: Command) -> void:
	if _settlement_active or _pile_motion_active or _flight_active:
		return
	var context := _capture_pile_context(command)
	var before := controller.simulation.state.snapshot()
	_apply_command_events(controller.dispatch(command), before, context)


func _track_forecast_change(events: Array, context: Dictionary) -> void:
	if events.is_empty():
		return
	for event: Event in events:
		if event.kind in [Event.Kind.TURN_ENDED, Event.Kind.TURN_STARTED, Event.Kind.RUN_WON, Event.Kind.RUN_LOST]:
			_clear_forecast_change()
			return
	if context.has("forecast_before"):
		var id := StringName(context.get("card_id", &""))
		for event: Event in events:
			if event.kind == Event.Kind.CARD_PLAYED and not event.params.get("automatic", false) and StringName(event.params.get("card_id", &"")) == id:
				_clear_forecast_change()
				if not context["forecast_before"].is_empty():
					_pending_forecast_change = {"before": context["forecast_before"], "card_id": id}
				return
	elif context.has("command_kind") and int(context["command_kind"]) != Command.Kind.CHOOSE_DISCARD_CARD:
		# Aid, event and reward changes must not be attributed to the last card.
		_clear_forecast_change()


func _update_forecast_change(next: GameState) -> void:
	if _pending_forecast_change.is_empty():
		return
	var sim := controller.simulation
	var id := StringName(_pending_forecast_change["card_id"])
	if int(_pending_forecast_change["before"]["turn"]) != sim.state.turn:
		_clear_forecast_change()
		return
	if next == null:
		var card: CardDef = sim.card_db.get(id)
		_forecast_change.show_pending(card.display_name if card != null else String(id))
		return
	var change := ForecastChange.compare(sim, _pending_forecast_change["before"], next, id)
	_forecast_change.render(change, sim, _labels())
	_calculation_map.set_card_change(change)
	_pending_forecast_change.clear()


func _clear_forecast_change() -> void:
	_pending_forecast_change.clear()
	_forecast_change.clear()
	_calculation_map.set_card_change({})


func _capture_pile_context(command: Command) -> Dictionary:
	var context := {"discards": [], "deck_count": controller.simulation.state.deck.size()}
	context["command_kind"] = command.kind
	if command.kind == Command.Kind.PLAY_CARD:
		context["forecast_before"] = ForecastChange.capture(controller.simulation)
		context["card_id"] = command.params.get("card_id", &"")
	if command.kind == Command.Kind.CHOOSE_RETAINED_CARD:
		context["retained_index"] = int(command.params.get("hand_index", -1))
	if command.kind in [Command.Kind.CHOOSE_REVIEW_CARD, Command.Kind.CHOOSE_DISCARD_CARD]:
		var index := int(command.params.get("hand_index", -1))
		if index >= 0 and index < _hand_box.get_child_count():
			var button := _hand_box.get_child(index) as CardButton
			if button != null:
				context["discards"].append(CardPileMotion.capture(button))
	return context


func _pile_batch(events: Array, before: GameState, context: Dictionary) -> Dictionary:
	if events.is_empty():
		return {}
	var draws := 0
	for event: Event in events:
		if event.kind == Event.Kind.CARDS_DRAWN:
			draws += int(event.params.get("count", 0))
	var discards: Array = context.get("discards", [])
	if draws == 0 and discards.is_empty():
		return {}
	return {"draw_count": mini(draws, controller.simulation.state.hand.size()), "discards": discards,
		"reshuffle": draws > int(context.get("deck_count", before.deck.size() if before != null else draws))}


func _prepare_pile_batch(batch: Dictionary) -> void:
	if _is_annual_meeting():
		return
	var targets: Array[CardButton] = []
	for child in _hand_box.get_children():
		if child is CardButton:
			targets.append(child)
	var count := mini(int(batch["draw_count"]), targets.size())
	var new_cards: Array[CardButton] = []
	for index in range(targets.size() - count, targets.size()):
		new_cards.append(targets[index])
		targets[index].modulate.a = 0.0
	batch["targets"] = new_cards
	_pending_pile_batch = batch
	_pile_motion_active = true
	_overlay_root.hide()
	_sync_action_button()
	_pile_motion.show()
	if not _flight_active:
		_run_pile_batch()


func _run_pile_batch() -> void:
	if _pending_pile_batch.is_empty():
		return
	var epoch := _presentation_generation
	var batch := _pending_pile_batch
	_pending_pile_batch = {}
	# Wait for new hand containers to size and position their initially hidden slots.
	for frame in 5:
		if not is_inside_tree():
			return
		await get_tree().process_frame
		if epoch != _presentation_generation:
			return
	var discards: Array[Dictionary] = []
	discards.assign(batch["discards"])
	if not discards.is_empty():
		await _pile_motion.transfer(discards, false, _discard_pile.card_rect(), _labels())
		if not is_inside_tree() or epoch != _presentation_generation:
			return
	if batch["reshuffle"]:
		await _pile_motion.reshuffle(_discard_pile.card_rect(), _draw_pile.card_rect())
		if not is_inside_tree() or epoch != _presentation_generation:
			return
	var entries: Array[Dictionary] = []
	for target in batch["targets"]:
		if is_instance_valid(target) and target.is_inside_tree():
			var entry := CardPileMotion.capture(target)
			entry["destination"] = target
			# Hidden offscreen hand slots still land at the visible right edge of
			# the scroll viewport; their real slots remain available by scrolling.
			var rect: Rect2 = entry["rect"]
			var viewport_rect := _hand_scroll.get_global_rect()
			rect.position.x = clampf(rect.position.x, viewport_rect.position.x, maxf(viewport_rect.position.x, viewport_rect.end.x - rect.size.x))
			entry["rect"] = rect
			entries.append(entry)
	if not entries.is_empty():
		await _pile_motion.transfer(entries, true, _draw_pile.card_rect(), _labels())
		if not is_inside_tree() or epoch != _presentation_generation:
			return
	_pile_motion.clear()
	_pile_motion_active = false
	_render()
	SfxAudio.play_events(self, batch.get("notifications", []))


func _apply_command_events(events: Array, before: GameState = null, context: Dictionary = {}) -> void:
	_track_forecast_change(events, context)
	var settled := false
	if before != null:
		for event: Event in events:
			if event.kind == Event.Kind.TURN_ENDED:
				if not _fast_settlement:
					_animate_turn_settlement(events, before, context)
					return
				_cleared_turn = before.turn
				settled = true
				break
	var skip_motion := _fast_settlement if settled or context.get("settled", false) else _fast_play
	var batch := {} if skip_motion else _pile_batch(events, before, context)
	if not batch.is_empty():
		var notifications: Array[Event] = []
		for event: Event in events:
			if event.kind in [Event.Kind.EVENT_TRIGGERED, Event.Kind.RUN_WON, Event.Kind.RUN_LOST]:
				notifications.append(event)
		batch["notifications"] = notifications
	_play_events(events, not batch.is_empty())
	# A rejected command resolves no events, so it must not dirty the forecast.
	if not events.is_empty():
		_forecast_dirty = true
	_render()
	var batches := EffectFeedback.batches(events, controller.simulation, _labels())
	if skip_motion and _state.run_status == GameState.RunStatus.RUNNING:
		ChainFeedbackScript.play_compact(self, batches)
	_pending_effect_feedback.append_array(batches)
	if not _flight_active:
		# Direct commands have no hand flight. Automatic copies still wait for landing.
		_flush_effect_feedback(_state.cards_played_this_turn if skip_motion else 0)
	if not skip_motion:
		_queue_automatic_flights(events)
	if not batch.is_empty():
		_prepare_pile_batch(batch)


func _animate_turn_settlement(events: Array, before: GameState, context: Dictionary = {}) -> void:
	_settlement_active = true
	var epoch := _presentation_generation
	_pending_effect_feedback.clear()
	_effect_feedback.clear()
	_impact_layer.clear()
	_overlay_root.hide()
	_sync_action_button()
	_end_turn_button.text = "结算中…"
	var settled := TurnSettlement.settled_state(before, events, controller.simulation)
	var changes: Array[Dictionary] = []
	for row in _indicator_rows:
		var id: StringName = row["id"]
		var old_value := controller.simulation.economy.value(before, id)
		var new_value := controller.simulation.economy.value(settled, id)
		if is_equal_approx(old_value, new_value):
			continue
		changes.append({"id": id, "name": TextFormatter.indicator(_labels(), id), "label": row["label"],
			"from": old_value, "to": new_value, "color": EconomyForecast.change_color(controller.simulation, id, old_value, new_value)})
	# The receipt belongs to the visible part of a scrolling board, not to its full extent.
	var board_view := (_played_table.get_parent() as Control).get_global_rect()
	await _turn_settlement.play(changes, _calculation_map.open_button.get_global_rect(), board_view, before, events, controller.simulation)
	if not is_inside_tree() or epoch != _presentation_generation:
		return
	# The settlement just showed these deltas. Only announce subsequent turn-start effects.
	for row in _indicator_rows:
		row["value"] = controller.simulation.economy.value(settled, row["id"])
	SfxAudio.play(self, &"turn_settle")
	# Clear the completed turn before showing any reward/event/meeting or new hand.
	var discards: Array[Dictionary] = []
	var retained_index := int(context.get("retained_index", -1))
	var hand_index := 0
	for button in _hand_box.get_children():
		if button is CardButton:
			if hand_index != retained_index:
				discards.append(CardPileMotion.capture(button))
				button.modulate.a = 0.0
			hand_index += 1
	var available_copies := {}
	for id in before.discard:
		available_copies[id] = int(available_copies.get(id, 0)) + 1
	for button in _played_table._cards:
		# A replay/automatic image is not another card. A manually played card
		# already shuffled back into the deck/hand must not be discarded twice.
		var id: StringName = button.preview_card.id
		if _manual_play_orders.has(int(button.get_meta("play_order", 0))) \
			and not button.preview_card.once_per_run and int(available_copies.get(id, 0)) > 0:
			discards.append(CardPileMotion.capture(button, true))
			available_copies[id] -= 1
		button.modulate.a = 0.0
	if not discards.is_empty():
		await _pile_motion.transfer(discards, false, _discard_pile.card_rect(), _labels())
		if not is_inside_tree() or epoch != _presentation_generation:
			return
	_pile_motion.clear()
	var fade := create_tween().set_parallel(true)
	fade.tween_property(_played_table, "modulate:a", 0.0, 0.18)
	fade.tween_property(_hand_box, "modulate:a", 0.0, 0.18)
	await fade.finished
	if not is_inside_tree() or epoch != _presentation_generation:
		return
	_cleared_turn = before.turn
	_played_table.render([], controller.cards, _labels())
	_clear(_hand_box)
	_played_table.modulate.a = 1.0
	_hand_box.modulate.a = 1.0
	_hand_signature = UNSET_SIGNATURE
	await get_tree().process_frame
	if not is_inside_tree() or epoch != _presentation_generation:
		return
	_settlement_active = false
	_turn_settlement.clear()
	_end_turn_button.text = "结束本回合"
	# All draws in a newly started turn are appended after a retained card. Do not
	# rediscard the old hand when presenting the post-settlement event batch.
	_apply_command_events(events, null, {"deck_count": before.deck.size(), "settled": true})


func _flush_effect_feedback(landed_order: int = 0) -> void:
	var pending: Array[Dictionary] = []
	while not _pending_effect_feedback.is_empty():
		var next: Dictionary = _pending_effect_feedback.front()
		if next["automatic"] and next["play_order"] > landed_order:
			break
		pending.append(_pending_effect_feedback.pop_front())
	if pending.is_empty():
		return
	var generation := _effect_feedback.generation
	var epoch := _presentation_generation
	# Wait for both the revealed card's glyphs and the new badges to be laid out.
	for frame in 3:
		if not is_inside_tree():
			return
		await get_tree().process_frame
		if epoch != _presentation_generation or not is_instance_valid(_effect_feedback) or generation != _effect_feedback.generation:
			return
	if _is_annual_meeting() or _overlay_root.visible:
		return
	for play: Dictionary in pending:
		if int(play["turn"]) != _state.turn:
			continue
		var card := _find_played_card(play["card_id"], play["play_order"]) as CardButton
		if card == null or not card.is_visible_in_tree():
			continue
		var delay := _play_chain(play, card)
		var origin := EffectFeedback.capture(card)
		for index in play["cues"].size():
			var cue: Dictionary = play["cues"][index]
			var target := _effect_feedback_target(cue["key"], cue.get("modifier", false))
			if target == null:
				continue
			if play.get("compact", false) and not play.sources.is_empty():
				cue["compact"] = true
			if delay > 0:
				cue["linked"] = true
			_effect_feedback.fly(cue, origin, target, delay + index * 0.10)


func _play_chain(play: Dictionary, card: CardButton) -> float:
	var sources: Array[Control] = []
	for key in play["sources"]:
		var source: Control
		if key is int:
			if key > 0 and key < play["play_order"] and key <= _state.played_cards_this_turn.size():
				source = _find_played_card(_state.played_cards_this_turn[key - 1], key)
		else:
			source = _effect_feedback_target(key)
			if source == _statuses_box:
				continue
		if source != null and source.is_visible_in_tree() and not sources.has(source):
			sources.append(source)
	if sources.is_empty():
		# The contributor may be an off-board project from an earlier turn.
		if play.get("capped", false) and not play.get("compact", false):
			SfxAudio.play(self, ChainFeedbackScript.accent_for(play))
		return 0.0
	var chain := ChainFeedbackScript.new()
	_impact_layer.add_child(chain)
	return chain.play(sources, card, play) + 0.08


func _effect_feedback_target(key: String, modifier: bool = false) -> Control:
	if key == "resource:budget":
		return _budget_amount
	if key == "resource:political_capital":
		return _political_amount
	if not modifier and key.begins_with("indicator:"):
		for row in _indicator_rows:
			if key == "indicator:%s" % row["id"]:
				return row["label"]
	if is_instance_valid(_effect_icons):
		for badge in _effect_icons.get_children():
			if str(badge.get_meta("effect_key", "")) == key:
				# Keep the destination inside the visible modifier strip.
				return badge if _effect_icons.get_parent().get_global_rect().encloses(badge.get_global_rect()) else _statuses_box
	return _statuses_box if modifier or not key.begins_with("indicator:") else null


func _queue_automatic_flights(events: Array) -> void:
	for event: Event in events:
		if event.kind != Event.Kind.CARD_PLAYED or not event.params.get("automatic", false) \
			or int(event.params.get("turn", -1)) != _state.turn:
			continue
		var entry := event.params.duplicate()
		var target := _find_played_card(StringName(entry["card_id"]), int(entry["play_order"]))
		if target == null:
			continue
		target.hide()
		_automatic_flights.append(entry)
	if not _flight_active:
		_start_next_automatic_flight()


func _start_next_automatic_flight() -> void:
	while not _automatic_flights.is_empty():
		var entry: Dictionary = _automatic_flights.pop_front()
		var card_id := StringName(entry["card_id"])
		var order := int(entry["play_order"])
		if int(entry["turn"]) != _state.turn or _find_played_card(card_id, order) == null:
			continue
		var card: CardDef = controller.cards.get(card_id)
		if card == null:
			continue
		var button := CardButton.new()
		button.preview_card = card
		button.preview_enabled = false
		CardFace.style(button, card.rarity)
		_flight_layer.add_child(button)
		CardFace.fill(button, card, _labels(), "0", "0")
		# Automatic plays originate at the far-left edge of the deck/hand area,
		# never take a real card out of the hand or create another deck copy.
		_begin_card_flight(button, Rect2(_hand_scroll.global_position, Vector2(CardFace.WIDTH, CardFace.HEIGHT)))
		SfxAudio.play(self, &"card_replay")
		_flight_active = true
		_sync_action_button()
		_animate_card_flight(card_id, order)
		return
	if _pile_motion_active and not _pending_pile_batch.is_empty():
		_run_pile_batch()


func _play_card_from_hand(card_id: StringName, button: CardButton) -> void:
	if _settlement_active or _pile_motion_active or _flight_active or not is_instance_valid(button) or button.disabled:
		return
	if _fast_play:
		_dispatch(Command.play_card(card_id))
		return
	var before := controller.simulation.state.snapshot()
	var context := _capture_pile_context(Command.play_card(card_id))
	var origin_rect := button.visual_global_rect()
	_flight_active = true
	var events := controller.dispatch(Command.play_card(card_id))
	var order := _manual_play_order(events, card_id)
	if order == 0:
		# The command was rejected: no card entered the table, so nothing flies.
		_flight_active = false
		_apply_command_events(events)
		return
	_begin_card_flight(button, origin_rect)
	_apply_command_events(events, before, context)
	await _animate_card_flight(card_id, order)


func _manual_play_order(events: Array, card_id: StringName) -> int:
	for event in events:
		if event.kind == Event.Kind.CARD_PLAYED and event.params["card_id"] == card_id and not event.params["automatic"]:
			return int(event.params["play_order"])
	return 0


func _begin_card_flight(button: CardButton, origin_rect: Rect2) -> void:
	_flight_generation += 1
	button.cancel_lift()
	var parent := button.get_parent()
	if parent != null:
		parent.remove_child(button)
	_flight_layer.add_child(button)
	button.custom_minimum_size = Vector2.ZERO
	button.size = origin_rect.size
	button.global_position = origin_rect.position
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.mouse_default_cursor_shape = Control.CURSOR_ARROW
	button.clip_contents = false
	_flight_card = button


func _animate_card_flight(card_id: StringName, play_order: int = 0) -> void:
	var generation := _flight_generation
	# Hide the destination right away so the table copy never shows up next to the
	# flying hand card, even for the frames spent waiting for the layout to settle.
	var target := _find_played_card(card_id, play_order)
	if target != null:
		target.visible = false
		_flight_target = target
	# Let containers, the scrollbar and CardTable's deferred reveal settle first.
	for _frame in CARD_FLIGHT_SETTLE_FRAMES:
		await get_tree().process_frame
		if generation != _flight_generation or not _flight_active or not is_instance_valid(_flight_card):
			return
	var settled := _find_played_card(card_id, play_order)
	if settled == null or not is_instance_valid(_flight_card):
		_cancel_flight(true)
		_hand_signature = UNSET_SIGNATURE
		_render()
		return
	if settled != _flight_target:
		# A render during the wait rebuilt the table; hide its fresh copy instead.
		if is_instance_valid(_flight_target):
			_flight_target.visible = true
		settled.visible = false
		_flight_target = settled
	var target_rect := settled.get_global_rect()
	# Transform the whole sheet around its centre; resizing the layout mid-flight
	# clips folded corners and causes multiline effects to reflow.
	var destination := target_rect.get_center() - _flight_layer.global_position - _flight_card.size * 0.5
	var start := _flight_card.position
	var lift := clampf(start.distance_to(destination) * 0.14, 14.0, 48.0)
	_flight_card.pivot_offset = _flight_card.size * 0.5
	_flight_tween = create_tween()
	_flight_tween.set_parallel(true)
	_flight_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_flight_tween.tween_method(_flight_path(_flight_card, start, destination, lift), 0.0, 1.0, CARD_FLIGHT_DURATION)
	_flight_tween.tween_property(_flight_card, "scale", target_rect.size / _flight_card.size, CARD_FLIGHT_DURATION)
	_flight_tween.finished.connect(_on_card_flight_finished)


## Played cards travel on a shallow arc with a slight tilt that levels out.
func _flight_path(card: Control, start: Vector2, end: Vector2, lift: float) -> Callable:
	var bend := (start + end) * 0.5 + Vector2(0, -lift)
	return func(t: float) -> void:
		if not is_instance_valid(card):
			return
		card.position = start.lerp(bend, t).lerp(bend.lerp(end, t), t)
		card.rotation = sin(t * PI) * -CARD_FLIGHT_TILT


func _find_played_card(card_id: StringName, play_order: int = 0) -> Button:
	for index in range(_played_table._cards.size() - 1, -1, -1):
		var card: Button = _played_table._cards[index]
		if is_instance_valid(card) and StringName(card.get_meta("card_id", &"")) == card_id \
			and (play_order == 0 or int(card.get_meta("play_order", 0)) == play_order):
			return card
	return null


func _on_card_flight_finished() -> void:
	if is_instance_valid(_flight_target):
		_flight_target.visible = true
		_land_card(_flight_target)
		SfxAudio.play(self, &"card_land", 1.0 + 0.015 * (int(_flight_target.get_meta("play_order")) % 3))
		_flush_effect_feedback(_flight_target.get_meta("play_order"))
	if is_instance_valid(_flight_card):
		_flight_card.queue_free()
	_flight_tween = null
	_flight_card = null
	_flight_target = null
	_flight_active = false
	_sync_action_button()
	_start_next_automatic_flight()


## Stamp the resolved card, never a pending or rejected play.
func _land_card(card: Control) -> void:
	if not is_instance_valid(_impact_layer) or not is_instance_valid(card) or not card.is_inside_tree():
		return
	_impact_layer.land(card, bool(card.get_meta("automatic", false)))


## Gain feedback: a buff's flying number lands on its badge with a soft ring.
func _on_effect_arrived(target: Control, cue: Dictionary) -> void:
	if not is_instance_valid(_impact_layer) or not is_instance_valid(target) or not target.is_inside_tree():
		return
	if cue.get("key") == "indicator:gdp" and cue.get("turn") == _state.turn:
		_combo_bar.show_payout(cue["card_id"], cue["text"])
	if not bool(cue.get("modifier", false)) or not target.has_meta("effect_key"):
		return
	_impact_layer.gain(target.get_global_rect(), cue.get("color", UiTheme.ACCENT))


func _cancel_flight(release_card: bool) -> void:
	_flight_generation += 1
	_pending_effect_feedback.clear()
	for entry in _automatic_flights:
		if not is_instance_valid(_played_table):
			break
		var target := _find_played_card(StringName(entry["card_id"]), int(entry["play_order"]))
		if target != null:
			target.show()
	_automatic_flights.clear()
	if _flight_tween != null and _flight_tween.is_valid():
		_flight_tween.kill()
	_flight_tween = null
	if release_card and is_instance_valid(_flight_card):
		_flight_card.queue_free()
	if is_instance_valid(_flight_target):
		_flight_target.visible = true
	_flight_card = null
	_flight_target = null
	_flight_active = false


func _on_overlay_visibility_changed() -> void:
	if not is_instance_valid(_overlay_root) or not is_instance_valid(_overlay_scrim):
		return
	var shown := _overlay_root.visible
	_overlay_scrim.visible = shown
	if _overlay_tween != null and _overlay_tween.is_valid():
		_overlay_tween.kill()
	_overlay_tween = null
	if shown and not _overlay_was_visible and _overlay_root.is_inside_tree() and not UiTheme.reduced_motion:
		_overlay_scrim.modulate.a = 0.0
		_overlay_scroll.modulate.a = 0.0
		_overlay_scroll.pivot_offset = _overlay_scroll.size * 0.5
		_overlay_scroll.scale = Vector2(0.96, 0.96)
		var duration := 0.06 if _fast_play else 0.18
		var fade_duration := 0.05 if _fast_play else 0.14
		_overlay_tween = create_tween().set_parallel(true)
		_overlay_tween.tween_property(_overlay_scrim, "modulate:a", 1.0, fade_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_overlay_tween.tween_property(_overlay_scroll, "modulate:a", 1.0, fade_duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_overlay_tween.tween_property(_overlay_scroll, "scale", Vector2.ONE, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	elif not shown or UiTheme.reduced_motion:
		_overlay_scrim.modulate.a = 1.0
		if is_instance_valid(_overlay_scroll):
			_overlay_scroll.modulate.a = 1.0
			_overlay_scroll.scale = Vector2.ONE
	_overlay_was_visible = shown


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _flight_tween != null and _flight_tween.is_valid():
			_flight_tween.kill()
		_flight_tween = null
		if _overlay_tween != null and _overlay_tween.is_valid():
			_overlay_tween.kill()
		_overlay_tween = null


func _process(_delta: float) -> void:
	# Any error inside an animation coroutine would otherwise leave the game
	# frozen on its input blocker. Recover instead of staying stuck.
	if not (_settlement_active or _pile_motion_active or _flight_active):
		_busy_since = -1
		return
	var now := Time.get_ticks_msec()
	if _busy_since < 0:
		_busy_since = now
	elif now - _busy_since > STUCK_TIMEOUT_MS:
		_recover_stuck_animation()


func _recover_stuck_animation() -> void:
	_busy_since = -1
	_settlement_active = false
	_pile_motion_active = false
	_pending_pile_batch.clear()
	if is_instance_valid(_turn_settlement):
		_turn_settlement.clear()
	if is_instance_valid(_pile_motion):
		_pile_motion.clear()
	_cancel_flight(true)
	if is_instance_valid(_end_turn_button):
		_end_turn_button.text = "结束本回合"
	_render()


func _play_events(events: Array, postpone_notifications: bool = false) -> void:
	_meeting_page.observe(events, controller.simulation)
	var audible: Array[Event] = []
	for event: Event in events:
		if not postpone_notifications or event.kind not in [Event.Kind.EVENT_TRIGGERED, Event.Kind.RUN_WON, Event.Kind.RUN_LOST]:
			audible.append(event)
	SfxAudio.play_events(self, audible)
	var restart := false
	for event in events:
		if event.kind in [Event.Kind.RUN_STARTED, Event.Kind.TURN_STARTED, Event.Kind.TURN_ENDED]:
			_pending_effect_feedback.clear()
			if is_instance_valid(_effect_feedback):
				_effect_feedback.clear()
			if is_instance_valid(_impact_layer):
				_impact_layer.clear()
		if event.kind == Event.Kind.RUN_STARTED:
			restart = true
			break
	if restart:
		_clear_log()
		_manual_play_orders.clear()
		_reward_group_index = -1
		_reset_section_signatures()
	_modifier_recency.record(events, controller.simulation.state.turn)
	for event in events:
		if event.kind == Event.Kind.TURN_STARTED:
			_manual_play_orders.clear()
		elif event.kind == Event.Kind.CARD_PLAYED and not event.params.get("automatic", false):
			_manual_play_orders.append(int(event.params.get("play_order", 0)))
	_log_events(events)


func _log_events(events: Array) -> void:
	# A turn's resources are granted before TURN_STARTED. Move only the
	# printed divider, including when rebuilding a save from its event stream.
	var boundaries := {}
	for i in events.size():
		var event: Event = events[i]
		if event.kind == Event.Kind.TURN_STARTED:
			boundaries[maxi(0, i - int(event.params.get("opening_events", 0)))] = event
	for i in events.size():
		if boundaries.has(i):
			_append_log_line(_describe(boundaries[i]), true)
		var event: Event = events[i]
		if event.kind != Event.Kind.TURN_STARTED:
			var line := _describe(event)
			if line != "":
				_append_log_line(line)


func _describe(event: Event) -> String:
	var line := _describe_effect(event)
	var id := StringName(event.params.get("cabinet_id", &""))
	if line != "" and controller.cabinets.has(id):
		return "%s · %s" % [controller.cabinets[id].display_name, line]
	return line


func _describe_effect(event: Event) -> String:
	var params := event.params
	var name := TextFormatter.event_name(_labels(), Event.name_of(event.kind))
	match event.kind:
		Event.Kind.CUSTOM:
			return str(params.get("chapter", ""))
		Event.Kind.RUN_STARTED:
			return "[b]%s：%s[/b]" % [name, _display_name(controller.scenarios, params.get("scenario", &""))]
		Event.Kind.YEAR_STARTED:
			return "[b]—— 第 %d 财年开始 ——[/b]" % int(params.get("year", 0))
		Event.Kind.YEAR_ENDED:
			return "[b]—— 第 %d 财年结束 ——[/b]" % int(params.get("year", 0))
		Event.Kind.TURN_STARTED:
			return "━━  第 %d 回合  ━━" % int(params.get("turn", params.get("turn_in_year", 0)))
		Event.Kind.TURN_ENDED:
			return name
		Event.Kind.CARD_PLAYED:
			if params.get("automatic", false):
				return "自动打出（免费）：%s" % _display_name(controller.cards, params.get("card_id", &""))
			return "%s：%s" % [name, _display_name(controller.cards, params.get("card_id", &""))]
		Event.Kind.CARD_GAINED, Event.Kind.CARD_REMOVED:
			return "%s：%s" % [name, _display_name(controller.cards, params.get("card_id", &""))]
		Event.Kind.CARDS_DRAWN:
			return "%s %d 张" % [name, int(params.get("count", 0))]
		Event.Kind.INDICATOR_CHANGED:
			var indicator_id := StringName(params.get("indicator", ""))
			var suffix := EconomyCalculation.suffix(String(indicator_id))
			return "%s：%s → %s（%s）" % [
				EconomyCalculation.short_name(indicator_id, TextFormatter.indicator(_labels(), indicator_id)),
				TextFormatter.fmt(float(params.get("previous", 0.0))) + suffix,
				TextFormatter.fmt(float(params.get("current", 0.0))) + suffix,
				TextFormatter.amount_text(indicator_id, float(params.get("delta", 0.0))),
			]
		Event.Kind.MODIFIER_APPLIED:
			if params.get("weakened", false):
				return "%s：强度减半" % _modifier_event_name(params)
			var source := str(params.get("source", ""))
			if StringName(params.get("scope", "indicator")) == Modifier.SCOPE_SPECIAL:
				var status: StatusDef = controller.statuses.get(StringName(params.get("target", "")))
				if status != null and status.start_next_turn:
					return "下回合生效：" + status.display_name
				return "%s：%s（来自%s）" % [name, _modifier_event_name(params), source] if source != "" else "%s：%s" % [name, _modifier_event_name(params)]
			var op := int(params.get("op", 0))
			var val := float(params.get("value", 0.0))
			var op_text := "%s %s" % [TextFormatter.modifier_op(op, val), TextFormatter.fmt(val)]
			if params.has("extended_by"):
				op_text = "延长 %d 回合" % int(params["extended_by"])
			elif op == Modifier.Op.ADD:
				op_text = TextFormatter.amount_text(StringName(params.get("target", "")), val)
			return "%s：%s（%s，来自%s）" % [name, _modifier_event_name(params), op_text, source] if source != "" else "%s：%s（%s）" % [name, _modifier_event_name(params), op_text]
		Event.Kind.MODIFIER_EXPIRED:
			var exp_source := str(params.get("source", ""))
			return "%s：%s（来自%s）" % [name, _modifier_event_name(params), exp_source] if exp_source != "" else "%s：%s" % [name, _modifier_event_name(params)]
		Event.Kind.RESOURCE_CHANGED:
			return "%s %s" % [
				{"budget": "预算", "political_capital": "政治点"}.get(params.get("resource", ""), TextFormatter.resource(_labels(), StringName(params.get("resource", "")))),
				TextFormatter.signed(float(params.get("amount", 0.0))),
			]
		Event.Kind.EVENT_TRIGGERED:
			return "[color=orange]%s：%s[/color]" % [name, params.get("title", "")]
		Event.Kind.EVENT_RESOLVED:
			return name
		Event.Kind.CABINET_APPOINTED:
			return "%s：%s" % [name, _display_name(controller.cabinets, params.get("cabinet", &""))]
		Event.Kind.AID_USED:
			return "%s：%s" % [name, _display_name(controller.aids, params.get("aid", &""))]
		Event.Kind.AID_GAINED:
			return "%s：%s ×%d" % [name, _display_name(controller.aids, params.get("aid", &"")), int(params.get("amount", 1))]
		Event.Kind.STATUS_TRIGGERED:
			return "[color=#7a3fb0]效果触发：%s[/color]" % _display_name(controller.statuses, params.get("status", &""))
		Event.Kind.REWARD_OFFERED:
			return name
		Event.Kind.REWARD_CHOSEN:
			return name
		Event.Kind.RUN_WON:
			return "[b][color=green]%s！[/color][/b]" % name
		Event.Kind.RUN_LOST:
			return "[b][color=red]%s：%s[/color][/b]" % [name, "任期结束" if params.get("reason", "") == "deadline" else "经济崩溃"]
	return ""


func _modifier_event_name(params: Dictionary) -> String:
	var scope := StringName(params.get("scope", "indicator"))
	var target := StringName(params.get("target", ""))
	if scope == Modifier.SCOPE_SPECIAL:
		return _display_name(controller.statuses, target) if controller.statuses.has(target) else str(params.get("source", "修正"))
	return EconomyCalculation.short_name(target, TextFormatter.modifier_target(_labels(), scope, target))


func _busy() -> bool:
	return _settlement_active or _pile_motion_active or _interlude_active or _state.pending_event != &"" or not _state.pending_rewards.is_empty() \
		or _state.flags.get("pending_retain", false) or _state.flags.get("pending_review", false) \
		or not _state.flags.get("pending_discard_draw", []).is_empty()


func _turns_per_year() -> int:
	return int(controller.rules.get("turns_per_year", 0))


func _indicator_summary() -> String:
	var parts := PackedStringArray()
	for id in controller.simulation.economy.indicator_ids:
		parts.append("%s=%s" % [EconomyCalculation.short_name(id, TextFormatter.indicator(_labels(), id)), TextFormatter.fmt(controller.simulation.economy.value(_state, id))])
	for id in controller.simulation.economy.derived_ids:
		parts.append("%s=%s" % [EconomyCalculation.short_name(id, TextFormatter.indicator(_labels(), id)), TextFormatter.fmt(controller.simulation.economy.value(_state, id))])
	return "，".join(parts)


func _display_name(db: Dictionary, id: StringName) -> String:
	var definition = db.get(id)
	if definition != null and "display_name" in definition and str(definition.display_name) != "":
		return str(definition.display_name)
	return String(id)


func _labels() -> Dictionary:
	return controller.labels


func _colored(text: String, color: Color, font_size: int = 0) -> Label:
	var label := _label(text)
	if font_size > 0:
		label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _wrapped(text: String, color: Color, width: float = 200.0) -> RichTextLabel:
	var label := ImpactText.create(text, color)
	label.custom_minimum_size = Vector2(width, 0)
	return label


func _reward_detail(reward: Reward) -> String:
	match reward.type:
		Reward.Type.CABINET:
			var cabinet: CabinetDef = controller.cabinets.get(reward.id)
			if cabinet != null:
				return cabinet.rule_text
		Reward.Type.AID:
			var aid: AidDef = controller.aids.get(reward.id)
			if aid != null:
				return TextFormatter.effects_text(_labels(), aid.effects)
	return ""


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	return label


func _clear(node: Node) -> void:
	UiTheme.clear_children(node)
