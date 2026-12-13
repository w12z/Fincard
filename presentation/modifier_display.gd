class_name ModifierDisplay
extends RefCounted


class Badge extends Button:
	var flavor_text := ""

	func _make_custom_tooltip(for_text: String) -> Object:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", UiTheme.panel_style(Color.WHITE, Color("64748b"), 8, 1, 14))
		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 8)
		panel.add_child(content)
		var lines := for_text.split("\n", true, 1)
		var title := Label.new()
		title.text = lines[0]
		title.add_theme_color_override("font_color", UiTheme.TEXT)
		title.add_theme_font_size_override("font_size", 16)
		content.add_child(title)
		if lines.size() > 1:
			NarrativeText.add_mixed(content, lines[1], flavor_text)
		return panel


# Presentation only: keep individual sources and durations intact in the simulation.
static func entries(sim: Simulation, labels: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var groups := {}
	var order: Array[String] = []
	var special := {}
	for modifier in sim.state.modifiers:
		if modifier.is_expired():
			continue
		if modifier.scope == Modifier.SCOPE_SPECIAL:
			var special_key := "special:%s" % modifier.target
			if not special.has(special_key):
				order.append(special_key)
				special[special_key] = modifier
			continue
		var key := "%s:%s" % [modifier.scope, modifier.target]
		if not groups.has(key):
			groups[key] = []
			order.append(key)
		groups[key].append(modifier)
	for key in order:
		if special.has(key):
			result.append(_special_entry(sim, labels, special[key]))
			continue
		var modifiers: Array[Modifier] = []
		modifiers.assign(groups[key])
		var first: Modifier = modifiers[0]
		result.append(_numeric_entry(sim, labels, first, modifiers))
	# Unmodified parameters are still visible, without creating simulation modifiers.
	var coefficients := sim.economy.base_coefficients.duplicate()
	coefficients.merge(sim.economy.scenario_coefficients, true)
	var defaults: Array[Modifier] = []
	for target in coefficients:
		defaults.append(Modifier.new(StringName(target), Modifier.Op.ADD, 0, -1, &"", Modifier.SCOPE_COEFFICIENT))
	var empty: Array[Modifier] = []
	for definition in defaults:
		if not groups.has("%s:%s" % [definition.scope, definition.target]):
			result.append(_numeric_entry(sim, labels, definition, empty))
	return result


static func _special_entry(sim: Simulation, labels: Dictionary, modifier: Modifier) -> Dictionary:
	var definition: StatusDef = sim.status_db.get(modifier.target)
	var name := definition.display_name if definition != null else String(modifier.source)
	var description := definition.description if definition != null else ""
	if definition != null and definition.detail != "":
		description += definition.detail
	var icon_key := String(modifier.rule)
	var counter := StatusRules.counter(definition, sim.state) if definition != null else ""
	if modifier.rule == &"event_effects":
		var effects: Array[Effect] = []
		for raw in modifier.data.get("effects", []):
			effects.append(raw if raw is Effect else Effect.from_dict(raw))
		description = "当「%s」时：\n%s" % [TextFormatter.event_name(labels, Event.name_of(int(modifier.data.get("on_kind", -1)))), TextFormatter.effects_text(labels, effects)]
		if not effects.is_empty():
			icon_key = String(effects[0].params.get("target", "political_capital_gain"))
	var duration := "永久" if modifier.is_permanent() else "剩余%d回合" % modifier.remaining_turns
	if modifier.rule == &"negative_growth_confidence":
		description = "经济结算时，GDP每下降1%%，额外降低%s信心。" % TextFormatter.fmt(StatusRules.confidence_crash_rate(modifier, sim.state.turn) * modifier.stacks)
		var expire_turn := int(modifier.data.get("expire_turn", 0))
		if expire_turn > 0:
			duration = "第%d回合开始时移除" % expire_turn
		var weaken_turn := int(modifier.data.get("weaken_turn", 0))
		if weaken_turn > sim.state.turn:
			description += "\n第%d回合起减半。" % weaken_turn
		elif weaken_turn > 0:
			description += "\n强度已减半。"
	var tooltip := "%s\n%d层 · %s\n%s" % [name, modifier.stacks, duration, description]
	if definition != null and definition.flavor_text != "":
		tooltip += "\n\n" + definition.flavor_text
	if modifier.rule == &"market_overheating":
		tooltip += "\n股灾额外损失：GDP -%s%%，信心 -%s" % [
			TextFormatter.fmt(modifier.stacks * float(modifier.data.get("gdp_loss_per_stack", 3))),
			TextFormatter.fmt(modifier.stacks * float(modifier.data.get("confidence_loss_per_stack", 3))),
		]
	if counter != "" and counter != "%d层" % modifier.stacks:
		tooltip += "\n" + counter
	if modifier.data.has("queued_card"):
		var card: CardDef = sim.card_db.get(StringName(modifier.data["queued_card"]))
		if card != null:
			tooltip += "\n待自动打出：" + card.display_name
	return {"key": "special:%s" % modifier.target, "name": name, "icon": icon_key, "counter": counter, "tooltip": tooltip, "flavor_text": definition.flavor_text if definition != null else ""}


static func _level(target: StringName, value: float) -> String:
	if target == &"budget_retention":
		return TextFormatter.fmt(value * 100.0) + "%"
	return TextFormatter.fmt(value)


static func _numeric_entry(sim: Simulation, labels: Dictionary, definition: Modifier, modifiers: Array[Modifier]) -> Dictionary:
	var name := TextFormatter.modifier_target(labels, definition.scope, definition.target)
	var base := _base(sim, definition)
	var current := _value(sim, modifiers, base, definition)
	var id := definition.target
	var level := _level(id, current)
	var tooltip := "%s\n基础 %s · 修正 %s · 当前 %s" % [name, _level(id, base), TextFormatter.amount_text(id, current - base), level]
	var permanent_layers := 0
	for modifier: Modifier in modifiers:
		if modifier.is_permanent():
			permanent_layers += modifier.stacks
	if permanent_layers > 0:
		tooltip += "\n永久效果 %d层" % permanent_layers
	var deadlines: Array[int] = []
	for modifier: Modifier in modifiers:
		if not modifier.is_permanent() and not deadlines.has(modifier.remaining_turns):
			deadlines.append(modifier.remaining_turns)
	deadlines.sort()
	for deadline in deadlines:
		var remaining: Array[Modifier] = []
		for modifier: Modifier in modifiers:
			if modifier.is_permanent() or modifier.remaining_turns > deadline:
				remaining.append(modifier)
		var future := _value(sim, remaining, base, definition)
		var unit := "财年后" if definition.scope == Modifier.SCOPE_FISCAL else "回合后"
		tooltip += "\n%d %s：合计 %s · 当前 %s" % [deadline, unit, TextFormatter.amount_text(id, future - base), _level(id, future)]
	return {"key": "%s:%s" % [definition.scope, id], "name": name, "icon": String(id), "counter": TextFormatter.amount_text(id, current - base, true), "value_text": level, "tooltip": tooltip}


static func _base(sim: Simulation, modifier: Modifier) -> float:
	match modifier.scope:
		Modifier.SCOPE_REWARD:
			return sim.base_rarity_weight(modifier.target)
		Modifier.SCOPE_COEFFICIENT:
			return float(sim.economy.scenario_coefficients.get(modifier.target, sim.economy.base_coefficients.get(modifier.target, 0.0)))
		Modifier.SCOPE_FISCAL:
			return sim.state.base_annual_income if modifier.target == &"annual_income" else sim.state.base_budget_retention
	return float(sim.state.indicators.get(modifier.target, 0.0))


static func _value(sim: Simulation, modifiers: Array[Modifier], base: float, definition: Modifier) -> float:
	var value := Modifier.apply_all(modifiers, definition.scope, definition.target, base, sim.state.turn)
	if definition.scope == Modifier.SCOPE_INDICATOR:
		var bounds: Array = sim.economy.bounds.get(definition.target, [])
		if bounds.size() == 2:
			value = clampf(value, float(bounds[0]), float(bounds[1]))
	elif definition.scope == Modifier.SCOPE_FISCAL:
		value = maxf(0, floorf(value)) if definition.target == &"annual_income" else clampf(value, 0, 1)
	elif definition.scope == Modifier.SCOPE_REWARD:
		value = maxf(0, value)
	return value
