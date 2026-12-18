class_name TurnSettlement
extends Control
## Visual staging only. Values come from actual resolved events, never a second tick.

signal indicator_settled(id: StringName)

const FLIGHT_SECONDS := 0.20
const COUNT_SECONDS := 0.12
const STEP_PAUSE := 0.05
var generation := 0
var _tweens: Array[Tween] = []
var _receipt_tween: Tween
var _highlighted: Label
var _original_color := Color.WHITE


func _init() -> void:
	name = "TurnSettlement"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()


func clear() -> void:
	generation += 1
	if _receipt_tween != null:
		_receipt_tween.kill()
		_receipt_tween = null
	if is_instance_valid(_highlighted):
		_highlighted.add_theme_color_override("font_color", _original_color)
	_highlighted = null
	for tween in _tweens:
		if tween.is_valid():
			tween.kill()
	_tweens.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	hide()


func play(changes: Array[Dictionary], forecast_rect: Rect2, board: Rect2 = Rect2(), before: GameState = null, events: Array = [], sim: Simulation = null) -> void:
	clear()
	var epoch := generation
	show()
	var receipt: PanelContainer
	if before != null and sim != null and board.has_area():
		receipt = _show_receipt(changes, board, before, events, sim)
	if UiTheme.reduced_motion:
		for change in changes:
			var target: Label = change.label
			if is_instance_valid(target):
				target.text = TextFormatter.compact_value(change.id, change.to)
				indicator_settled.emit(change.id)
		return
	for index in changes.size():
		var change: Dictionary = changes[index]
		var target: Label = change["label"]
		if not is_instance_valid(target) or is_equal_approx(float(change["from"]), float(change["to"])):
			continue
		var number := Label.new()
		var delta := float(change["to"]) - float(change["from"])
		number.text = TextFormatter.signed_1d(delta) if absf(delta) >= 0.05 else ("▲" if delta > 0 else "▼")
		number.mouse_filter = Control.MOUSE_FILTER_IGNORE
		number.add_theme_font_size_override("font_size", 20)
		number.add_theme_font_override("font", ImpactText.NUMBER_FONT)
		number.add_theme_color_override("font_color", change["color"])
		number.add_theme_color_override("font_outline_color", Color.WHITE)
		number.add_theme_constant_override("outline_size", 5)
		add_child(number)
		number.set_meta("indicator", change["id"])
		if receipt != null:
			number.global_position = receipt.get_global_rect().position + Vector2(-52, 12 + 19 * index)
		else:
			number.global_position = forecast_rect.position + Vector2(95, minf(30 + index * 38, forecast_rect.size.y - 20))
		var start := number.position
		var destination := target.get_global_rect().get_center() - global_position - Vector2(number.get_combined_minimum_size().x / 2.0, 32)
		var tween := create_tween()
		_tweens.append(tween)
		number.modulate.a = 0
		tween.tween_property(number, "modulate:a", 1.0, 0.04)
		tween.tween_property(number, "position", destination, FLIGHT_SECONDS).from(start).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tween.tween_callback(func() -> void:
			if not is_instance_valid(target):
				return
			_highlighted = target
			_original_color = target.get_theme_color("font_color")
			target.add_theme_color_override("font_color", change["color"])
			SfxAudio.play(self, &"effect_arrive")
		)
		tween.tween_method(func(t: float) -> void:
			if is_instance_valid(target):
				target.text = TextFormatter.compact_value(change["id"], lerpf(float(change["from"]), float(change["to"]), t))
		, 0.0, 1.0, COUNT_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_callback(func() -> void:
			if is_instance_valid(target):
				target.text = TextFormatter.compact_value(change["id"], float(change["to"]))
			indicator_settled.emit(StringName(change["id"]))
		)
		tween.tween_property(number, "modulate:a", 0.0, 0.08)
		tween.tween_callback(number.queue_free)
		await get_tree().create_timer(0.04 + FLIGHT_SECONDS + COUNT_SECONDS + 0.08 + STEP_PAUSE).timeout
		if not is_inside_tree() or epoch != generation:
			return
		if is_instance_valid(_highlighted):
			_highlighted.add_theme_color_override("font_color", _original_color)
		_highlighted = null
		_tweens.clear()
	if changes.is_empty():
		await get_tree().create_timer(0.2).timeout
	# Remain an input blocker until the caller finishes clearing the cards.


# Use the pre-settlement equation terms and the actual after-tick grants. Never
# run another economic tick or include the next turn's automatic cards.
static func _main_sources(before: GameState, events: Array, sim: Simulation) -> Dictionary:
	var sources := {}
	var preview := sim._clone_for_preview()
	preview.state = before
	var growth := float(preview.economy.derived[&"growth"].call(before, preview.economy))
	for id in EconomyCalculation.INDICATOR_IDS:
		for term in EconomyCalculation._terms(preview, id, growth):
			if absf(term.value) > float(sources.get(id, {}).get("magnitude", 0.0)):
				sources[id] = {"title": term.title, "magnitude": absf(term.value)}
	var status: StatusDef
	for event: Event in events:
		var p := event.params
		if event.kind == Event.Kind.TURN_STARTED:
			break
		if event.kind == Event.Kind.STATUS_TRIGGERED:
			status = sim.status_db.get(p.status)
			continue
		if event.kind == Event.Kind.INDICATOR_CHANGED:
			var cabinet: CabinetDef = sim.cabinet_db.get(p.get("cabinet_id", &""))
			var name := cabinet.display_name if cabinet != null else (status.display_name if status != null else "")
			if name != "" and absf(p.delta) > float(sources.get(p.indicator, {}).get("magnitude", 0.0)):
				sources[p.indicator] = {"title": name, "magnitude": absf(p.delta)}
		status = null
	return sources


func _show_receipt(changes: Array[Dictionary], board: Rect2, before: GameState, events: Array, sim: Simulation) -> PanelContainer:
	var sources := _main_sources(before, events, sim)
	var panel := PanelContainer.new()
	panel.name = "SettlementReceipt"
	panel.add_theme_stylebox_override("panel", UiTheme.asymmetric_panel_style(UiTheme.BONE, UiTheme.BRASS, 1, 12, 8))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	var title := HBoxContainer.new()
	column.add_child(title)
	var heading := FiscalMeeting._label("第 %d 回合结算" % before.turn, 20, UiTheme.INK)
	heading.add_theme_font_override("font", UiTheme.card_title_font())
	heading.size_flags_horizontal = SIZE_EXPAND_FILL
	title.add_child(heading)
	title.add_child(FiscalMeeting._label("指标变化与主要来源", 15, UiTheme.BRASS_INK))
	column.add_child(UiTheme.hairline(false, UiTheme.PANEL_BORDER))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	column.add_child(row)
	for change in changes:
		var id: StringName = change.id
		if String(id) not in EconomyCalculation.INDICATOR_IDS:
			continue
		if row.get_child_count() > 0:
			row.add_child(UiTheme.hairline(true, UiTheme.PANEL_BORDER))
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(cell)
		var delta := snappedf(float(change.to) - float(change.from), 0.01)
		var value := TextFormatter.signed(delta) if delta != 0 else ("↑" if change.to > change.from else "↓")
		if id in [&"inflation", &"unemployment"] and delta != 0:
			value += " 点"
		cell.add_child(FiscalMeeting._label(EconomyCalculation.short_name(id) + "  " + value, 18, change.color))
		cell.add_child(FiscalMeeting._label(sources.get(id, {}).get("title", "结算调整"), 15, UiTheme.MUTED))
	if row.get_child_count() == 0:
		row.add_child(FiscalMeeting._label("主要指标持平", 17, UiTheme.MUTED))
	UiTheme.ignore_mouse(panel)
	add_child(panel)
	# Dock to the top of the board so the printed rules stay readable underneath.
	panel.size = Vector2(minf(board.size.x - 24, 640), 0)
	panel.global_position = Vector2(roundf(board.get_center().x - panel.size.x * 0.5), board.position.y + 4).round()
	if not UiTheme.reduced_motion:
		panel.modulate.a = 0
		_receipt_tween = panel.create_tween()
		_receipt_tween.tween_property(panel, "modulate:a", 1.0, 0.12)
		_receipt_tween.tween_interval(1.75)
		_receipt_tween.tween_property(panel, "modulate:a", 0.0, 0.18)
	return panel


static func settled_state(before: GameState, events: Array, sim: Simulation) -> GameState:
	var settled := before.snapshot()
	for event: Event in events:
		if event.kind == Event.Kind.TURN_STARTED:
			break
		var params := event.params
		if event.kind == Event.Kind.INDICATOR_CHANGED:
			settled.indicators[StringName(params["indicator"])] = float(params["current"])
		elif event.kind == Event.Kind.MODIFIER_EXPIRED:
			var expired: Modifier
			for modifier in settled.modifiers.duplicate():
				if modifier.target == StringName(params.get("target", "")) and modifier.scope == StringName(params.get("scope", "")) \
					and modifier.source == StringName(params.get("source", "")):
					if expired == null or modifier.remaining_turns == 1:
						expired = modifier
					if modifier.remaining_turns == 1:
						break
			# Same-name investments can coexist with different lifetimes.
			# One expiry event must remove only one source, never every copy.
			if expired != null:
				settled.modifiers.erase(expired)
		elif event.kind == Event.Kind.MODIFIER_APPLIED:
			for modifier in sim.state.modifiers:
				if modifier.target == StringName(params.get("target", "")) and modifier.scope == StringName(params.get("scope", "")) \
					and modifier.source == StringName(params.get("source", "")):
					settled.modifiers.append(modifier.snapshot())
					break
	sim.economy.refresh_derived(settled)
	return settled
