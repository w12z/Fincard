extends HBoxContainer
## Track the three finishers against live state, including plays by the cabinet.

const FINISHERS := {
	&"combo_construction_launch": ["在建项目", UiTheme.ACCENT_DARK, "仅计标有「工程」且增长仍生效的项目，可跨回合。", "项"],
	&"combo_employment_payday": ["就业与信心", UiTheme.VERDIGRIS, "本回合出牌直接提升信心或降低失业率，自动出牌也计入。\n同一张牌同时做到两项只计一次，状态奖励和外援不计。\n就业线每回合可将一次完全溢出的改善转为培训，额外计一格。", "张"],
	&"combo_fiscal_clearing": ["政策与投资", UiTheme.BRASS_INK, "本回合政策与投资相邻切换的次数，含自动出牌和跨港清算本身。\n改革会打断相邻关系，已累计的次数保留。", "次"],
}


class Meter extends Label:
	var metric: String
	var limit: int
	var count := -1
	var accent: Color
	var caption: String
	var finisher: String

	func _init(card: CardDef, params: Dictionary, info: Array) -> void:
		name = card.id
		finisher = card.display_name
		metric = params["scale_by"]
		var unit := float(params["per_unit"])
		limit = ceili(float(params["cap"]) / unit)
		caption = info[0]
		accent = info[1]
		tooltip_text = "%s\n「%s」每%s GDP %s，最多 %s。" % [
			info[2], finisher, info[3], TextFormatter.signed(unit), TextFormatter.signed(params["cap"])]
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_default_cursor_shape = Control.CURSOR_HELP
		custom_minimum_size.y = 25
		add_theme_font_size_override("font_size", 16)
		horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	func refresh(value: int) -> void:
		var next := mini(value, limit)
		if count == next:
			return
		count = next
		text = "%s %d/%d" % [caption, count, limit]
		add_theme_color_override("font_color", accent if count else UiTheme.MUTED)
		queue_redraw()

	func _draw() -> void:
		var step := (size.x + 3.0) / limit
		for i in limit:
			var color := accent if i < count else Color(accent, 0.17)
			draw_rect(Rect2(i * step, size.y - 3, step - 3, 3), color)


var _meters := {}
var _payout_cards := {}
var _payout := Label.new()
var _stamp := StyleBoxFlat.new()
var _flash: Tween
var _turn := -1


func _init(cards: Dictionary) -> void:
	name = "ComboBar"
	add_theme_constant_override("separation", 20)
	_stamp.set_corner_radius_all(3)
	_stamp.content_margin_left = 9
	_stamp.content_margin_right = 9
	_payout.add_theme_stylebox_override("normal", _stamp)
	_payout.add_theme_color_override("font_color", UiTheme.BONE)
	_payout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_payout.add_theme_font_size_override("font_size", 16)
	_payout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_payout.hide()
	add_child(_payout)
	for card: CardDef in cards.values():
		var id := card.id
		if not FINISHERS.has(id) and card.requires_flag == &"":
			continue
		for effect in card.effects:
			if effect.kind == Effect.Kind.ADJUST_INDICATOR and effect.params.get("target") == "gdp" and effect.params.has("scale_by"):
				_payout_cards[id] = card.display_name
				if FINISHERS.has(id):
					var meter := Meter.new(card, effect.params, FINISHERS[id])
					_meters[id] = meter
					add_child(meter)
				break


func refresh(sim: Simulation) -> void:
	if _turn != sim.state.turn:
		_turn = sim.state.turn
		_payout.hide()
	for meter: Meter in _meters.values():
		meter.refresh(sim.resolver._scale_count(sim.state, meter.metric))


## Use the number that actually reached GDP, even for a replay or a capped gain.
func show_payout(card_id: StringName, amount: String) -> void:
	var meter: Meter = _meters.get(card_id)
	if not _payout_cards.has(card_id):
		return
	if _flash != null and _flash.is_valid():
		_flash.kill()
	_payout.text = "%s  GDP %s" % [_payout_cards[card_id], amount]
	_stamp.bg_color = meter.accent if meter != null else UiTheme.BRASS_INK
	_payout.modulate.a = 1.0
	_payout.show()
	_flash = create_tween()
	_flash.tween_interval(1.1)
	_flash.tween_property(_payout, "modulate:a", 0.0, 0.35)
	_flash.tween_callback(_payout.hide)
