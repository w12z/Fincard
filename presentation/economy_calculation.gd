class_name EconomyCalculation
extends RefCounted

const INDICATOR_IDS := ["gdp", "inflation", "unemployment", "confidence"]
const SHORT_NAMES := {
	&"gdp": "GDP",
	&"inflation": "通胀",
	&"unemployment": "失业率",
	&"confidence": "信心",
	&"interest_rate": "利率",
	&"growth": "增长率",
}
const UNITS := {
	"gdp": "GDP",
	"inflation": "个百分点",
	"unemployment": "个百分点",
	"confidence": "信心点",
}


static func short_name(id: StringName, fallback: String = "") -> String:
	return SHORT_NAMES.get(id, fallback if fallback != "" else String(id))


static func unit(id: String) -> String:
	return UNITS.get(id, "个百分点")


static func suffix(id: String) -> String:
	return "%" if id in ["inflation", "unemployment", "interest_rate", "growth"] else ""


static func flatten_terms(branch: Dictionary) -> Array[Dictionary]:
	var parts: Array[Dictionary] = []
	for child: Dictionary in branch.get("children", []):
		if child["key"] == "equation":
			for term: Dictionary in child.get("children", []):
				parts.append(term)
		else:
			parts.append(child)
	return parts


# Read-only presentation breakdown. Equation totals and final predictions come
# from the simulation; displayed terms never feed back into the game state.
static func branches(sim: Simulation, next: GameState) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if next == null:
		return result
	var model := sim.economy
	var state := sim.state
	var growth := float(model.derived[&"growth"].call(state, model))
	result.append(_growth(sim, state, "growth_now", "本回合增长率"))
	var preview := sim._clone_for_preview()
	var tick := preview.economy.tick(preview.state, preview.rng)
	var economic_values := {}
	for id in model.indicator_ids:
		economic_values[id] = model.value(preview.state, id)
	var settlement := _settlement_terms(preview, tick)
	for id in model.indicator_ids:
		if not model.equations.has(id):
			continue
		var current := model.value(state, id)
		var future := model.value(next, id)
		var raw := float(model.equations[id].call(state, model, sim.rng.snapshot()))
		var economic := float(economic_values[id]) - current
		var node := _node(String(id), short_name(id), future - current, "当前 %s → 预测 %s；净变化 %s" % [_fmt(current), _fmt(future), _signed(future - current)])
		node["indicator"] = id
		node["current"] = current
		node["future"] = future
		var equation := _node("equation", "经济公式", raw, "按本回合当前数值同步结算，互不二次叠加。")
		equation["children"] = _terms(sim, id, growth)
		# Unknown future equations still display the authoritative total.
		if equation["children"].is_empty():
			equation["children"].append(_node("raw", "公式结果", raw))
		node["children"].append(equation)
		if not is_zero_approx(economic - raw):
			node["children"].append(_node("bounds", "上下限修正", economic - raw, "公式算出 %s，受上下限与修正影响实际变动 %s。" % [_signed(raw), _signed(economic)]))
		var remainder := future - current - economic
		var known: Array = settlement.get(id, [])
		if not is_zero_approx(remainder) or not known.is_empty():
			var later := _node("later", "其他结算影响", remainder, "内阁效果、到期变化、跨年与自动出牌带来的额外变动。")
			for term: Dictionary in known:
				later["children"].append(term)
				remainder -= term.value
			if not is_zero_approx(remainder):
				if not known.is_empty():
					later["children"].append(_node("residual", "其余变动", remainder))
				later["children"].append_array(_later_sources(sim, next, id))
			elif known.size() == 1:
				later["title"] = known[0].title
				later["tooltip"] = known[0].tooltip
			node["children"].append(later)
		result.append(node)
	result.append(_resource(sim, next, &"budget", settlement[&"budget"]))
	result.append(_resource(sim, next, &"political_capital"))
	if next.turn > state.turn:
		result.append(_growth(sim, next, "growth_next", "下回合增长率"))
	return result


static func _terms(sim: Simulation, id: StringName, growth: float) -> Array[Dictionary]:
	var model := sim.economy
	var state := sim.state
	var target := model.coefficient(state, &"inflation_target")
	var inflation := model.value(state, &"inflation")
	var natural := model.coefficient(state, &"natural_unemployment")
	var unemployment := model.value(state, &"unemployment")
	var confidence := model.value(state, &"confidence")
	var gap := target - inflation
	var terms: Array[Dictionary] = []
	match id:
		&"gdp":
			terms.append(_term("growth", "增长带动", model.value(state, &"gdp") * growth / 100.0, "%s × %s ÷ 100" % [_fmt(model.value(state, &"gdp")), _fmt(growth)]))
		&"inflation":
			terms.append(_term("revert", "向目标回归", gap / 10.0, "(%s − %s) ÷ 10" % [_fmt(target), _fmt(inflation)]))
			terms.append(_term("growth", "增长推升物价", 1.5 * growth / 10.0, "1.5 × %s ÷ 10" % _fmt(growth)))
			var anchor := model.coefficient(state, &"infl_anchor")
			if not is_zero_approx(anchor):
				var term := _term("anchor", "通胀回归加速", anchor * gap, "%s × (%s − %s)" % [_fmt(anchor), _fmt(target), _fmt(inflation)])
				var input := _coefficient(sim, state, &"infl_anchor", "回归速度")
				input["context"] = true
				term["children"].append(input)
				terms.append(term)
		&"unemployment":
			terms.append(_term("revert", "自然水平回归", (natural - unemployment) / 10.0, "(%s − %s) ÷ 10" % [_fmt(natural), _fmt(unemployment)]))
			var divisor := 8.0 if growth > 0.0 else 2.0
			terms.append(_term("growth", "增长影响就业", -growth / divisor, "−%s ÷ %s" % [_fmt(growth), _fmt(divisor)]))
			var revert := model.coefficient(state, &"u_revert")
			if not is_zero_approx(revert):
				var term := _term("extra", "就业恢复加速", -revert * maxf(unemployment - natural, 0.0), "−%s × max(%s − %s, 0)" % [_fmt(revert), _fmt(unemployment), _fmt(natural)])
				var input := _coefficient(sim, state, &"u_revert", "恢复速度")
				input["context"] = true
				term["children"].append(input)
				terms.append(term)
		&"confidence":
			terms.append(_term("growth", "经济增长反馈", growth / 2.0 if growth > 0.0 else growth, "%s ÷ 2" % _fmt(growth) if growth > 0.0 else "负增长直接计入：%s" % _fmt(growth)))
			terms.append(_term("prices", "物价偏离惩罚", -absf(inflation - target) / 5.0, "−|%s − %s| ÷ 5" % [_fmt(inflation), _fmt(target)]))
			terms.append(_term("jobs", "高失业惩罚", -maxf(unemployment - natural, 0.0) / 5.0, "−max(%s − %s, 0) ÷ 5" % [_fmt(unemployment), _fmt(natural)]))
			terms.append(_term("low", "低信心螺旋", -maxf(50.0 - confidence, 0.0) * 0.05, "−max(50 − %s, 0) × 0.05" % _fmt(confidence)))
			if state.budget < 0:
				terms.append(_term("deficit", "赤字惩罚", state.budget / 5.0, "−%s ÷ 5" % absi(state.budget)))
			# Evaluate each special modifier using the same economic rule, rather
			# than reproducing cap, expiry, and stage-specific crash arithmetic.
			for index in state.modifiers.size():
				var modifier: Modifier = state.modifiers[index]
				if modifier.rule not in [&"growth_confidence_bonus", &"negative_growth_confidence"] or not modifier.is_active(state.turn):
					continue
				var isolated := state.snapshot()
				isolated.modifiers.assign([modifier.snapshot()])
				var delta := EconomyBuilder.special_confidence_delta(isolated, growth)
				var definition: StatusDef = sim.status_db.get(modifier.target)
				var term := _node("special_%d" % index, definition.display_name if definition != null else String(modifier.source), delta, definition.description if definition != null else "")
				terms.append(term)
	return terms


static func _growth(sim: Simulation, state: GameState, key: String, title: String) -> Dictionary:
	var model := sim.economy
	var rate := float(model.derived[&"growth"].call(state, model))
	var node := _node(key, title, rate, "潜在增长 + 信心÷100 − 利率÷10 − 物价拖累（单位：百分点）。")
	var potential := _coefficient(sim, state, &"gdp_auto", "潜在增长")
	node["children"].append(potential)
	var confidence := model.value(state, &"confidence")
	node["children"].append(_term("confidence", "信心推动", confidence / 100.0, "%s ÷ 100" % _fmt(confidence)))
	var interest := model.value(state, &"interest_rate")
	var rate_term := _term("interest", "利率拖累", -interest / 10.0, "−%s ÷ 10" % _fmt(interest))
	var rate_input := _sources(sim, state, Modifier.SCOPE_INDICATOR, &"interest_rate", "当前利率", float(state.indicators.get(&"interest_rate", 0)), interest)
	rate_input["context"] = true
	rate_term["children"].append(rate_input)
	node["children"].append(rate_term)
	var inflation := model.value(state, &"inflation")
	var target := model.coefficient(state, &"inflation_target")
	var drag := EconomyBuilder.inflation_growth_drag(state, model)
	var price := _node("prices", "物价拖累", -drag, "温和区间 %s%%～%s%%；高于上限每点拖累 0.15，低于下限每点拖累 0.20。" % [_fmt(target - 2), _fmt(target + 2)])
	price["children"].append(_term("high", "高通胀部分", -maxf(inflation - target - 2, 0) * 0.15, "−max(%s − %s, 0) × 0.15" % [_fmt(inflation), _fmt(target + 2)]))
	price["children"].append(_term("low", "通缩部分", -maxf(target - 2 - inflation, 0) * 0.20, "−max(%s − %s, 0) × 0.20" % [_fmt(target - 2), _fmt(inflation)]))
	node["children"].append(price)
	var raw := float(potential["value"]) + confidence / 100.0 - interest / 10.0 - drag
	if not is_zero_approx(rate - raw):
		node["children"].append(_node("bounds", "增长率上下限", rate - raw, "增长率已触及当前允许的上下限。"))
	return node


static func _coefficient(sim: Simulation, state: GameState, id: StringName, title: String) -> Dictionary:
	var base := float(sim.economy.scenario_coefficients.get(id, sim.economy.base_coefficients.get(id, 0.0)))
	return _sources(sim, state, Modifier.SCOPE_COEFFICIENT, id, title, base, sim.economy.coefficient(state, id))


static func _sources(_sim: Simulation, state: GameState, scope: StringName, id: StringName, title: String, base: float, total: float) -> Dictionary:
	var node := _node(String(id), title, total, "按生效顺序叠加后的当前值。")
	node["children"].append(_node("base", "基础值", base))
	var running := base
	for index in state.modifiers.size():
		var modifier: Modifier = state.modifiers[index]
		if modifier.scope != scope or modifier.target != id or not modifier.is_active(state.turn):
			continue
		var previous := running
		match modifier.op:
			Modifier.Op.ADD: running += modifier.effective_value()
			Modifier.Op.MUL: running *= modifier.effective_value()
			Modifier.Op.OVERRIDE: running = modifier.effective_value()
		var duration := "永久" if modifier.is_permanent() else "剩余%d回合" % modifier.remaining_turns
		node["children"].append(_node("source_%d" % index, String(modifier.source) if modifier.source != &"" else "效果修正", running - previous, "%s；%s %s；%s → %s" % [duration, TextFormatter.modifier_op(modifier.op, modifier.effective_value()), _fmt(absf(modifier.effective_value()) if modifier.op == Modifier.Op.ADD else modifier.effective_value()), _fmt(previous), _fmt(running)]))
	if not is_zero_approx(total - running):
		node["children"].append(_node("bounds", "上下限修正", total - running))
	return node


# Continue the isolated tick only as far as the payments before year-end.
# Read realized, capped deltas so supply and cabinet powers share the game rules.
static func _settlement_terms(preview: Simulation, tick: Array[Event]) -> Dictionary:
	var terms := {&"budget": [], &"inflation": []}
	tick.append(Event.new(Event.Kind.TURN_ENDED, {"turn": preview.state.turn}))
	var events := preview.trigger_engine.process(tick, preview.state, preview.resolver, preview.rng, preview._iteration_limit())
	var initial := tick.size()
	preview._settle_supply(events)
	CabinetRules.on_settlement(preview, events)
	var status: StatusDef
	for index in range(initial, events.size()):
		var event := events[index]
		var p := event.params
		if event.kind == Event.Kind.STATUS_TRIGGERED:
			status = preview.status_db.get(p.status)
			continue
		var key := &""
		var delta := 0.0
		if event.kind == Event.Kind.RESOURCE_CHANGED and p.resource == &"budget":
			key = &"budget"
			delta = p.amount
		elif event.kind == Event.Kind.INDICATOR_CHANGED and p.indicator == &"inflation":
			key = &"inflation"
			delta = p.delta
		if not is_zero_approx(delta):
			var cabinet: CabinetDef = preview.cabinet_db.get(p.get("cabinet_id", &""))
			if cabinet != null:
				terms[key].append(_node(String(cabinet.id), cabinet.display_name, delta, cabinet.rule_text))
			elif status != null:
				terms[key].append(_node(String(status.id), status.display_name, delta, status.description))
		status = null
	return terms


static func _resource(sim: Simulation, next: GameState, id: StringName, payments: Array = []) -> Dictionary:
	var budget := id == &"budget"
	var current := sim.state.budget if budget else sim.state.political_capital
	var future := next.budget if budget else next.political_capital
	var node := _node(String(id), "预算" if budget else "政治点", future - current, "当前 %d → 预测 %d" % [current, future])
	node["indicator"] = id
	node["current"] = float(current)
	node["future"] = float(future)
	var explained := 0.0
	for payment: Dictionary in payments:
		node["children"].append(payment)
		explained += payment.value
	if next.turn > sim.state.turn:
		if budget and next.year > sim.state.year:
			var closing := current + int(explained)
			var carried := closing if closing < 0 else int(floor(closing * sim.budget_retention()))
			node["children"].append(_term("retention", "跨年预算折损", carried - closing, "%d → %d；结转比例 %d%%" % [closing, carried, roundi(sim.budget_retention() * 100)]))
			var income := _sources(sim, sim.state, Modifier.SCOPE_FISCAL, &"annual_income", "年度预算收入", sim.state.base_annual_income, sim.annual_income())
			node["children"].append(income)
			explained += carried - closing + sim.annual_income()
		elif not budget:
			var reset := sim.political_capital_per_turn()
			node["children"].append(_term("reset", "每回合重置", reset - current, "每回合重置为 %d（结余不累计）" % reset))
			explained = reset - current
	if not is_zero_approx(future - current - explained):
		var later := _node("later", "其他结算影响", future - current - explained, "储备返还、内阁与自动出牌等额外变动。")
		later["children"] = _later_sources(sim, next, id)
		node["children"].append(later)
	return node


static func _later_sources(sim: Simulation, next: GameState, target: StringName) -> Array[Dictionary]:
	var nodes: Array[Dictionary] = []
	# These are context, not separately attributed numeric contributions. The
	# aggregate includes interactions, caps, and sequential percentage effects.
	for cabinet: CabinetDef in sim.state.cabinets:
		for index in cabinet.triggers.size():
			var trigger: Trigger = cabinet.triggers[index]
			if not _affects(trigger.effects, target):
				continue
			if trigger.on_kind == Event.Kind.TURN_ENDED or (next.turn > sim.state.turn and trigger.on_kind == Event.Kind.TURN_STARTED) or (next.year > sim.state.year and trigger.on_kind == Event.Kind.YEAR_STARTED):
				var node := _node("cabinet_%s_%d" % [cabinet.id, index], cabinet.display_name, 0, cabinet.rule_text)
				node["context"] = true
				node["text"] = "触发"
				nodes.append(node)
	for index in sim.state.modifiers.size():
		var modifier: Modifier = sim.state.modifiers[index]
		if modifier.remaining_turns == 1 and modifier.scope == Modifier.SCOPE_INDICATOR and modifier.target == target:
			var node := _node("expiry_%d" % index, String(modifier.source), 0, "本回合结束后到期，不再继续生效。")
			node["context"] = true
			node["text"] = "到期"
			nodes.append(node)
		if next.turn > sim.state.turn and modifier.rule in [&"next_turn_replay", &"last_card_next_turn"] and (modifier.data.has("queued_card") or (modifier.rule == &"last_card_next_turn" and not sim.state.played_cards_this_turn.is_empty())):
			var id := StringName(modifier.data.get("queued_card", ""))
			if modifier.rule == &"last_card_next_turn" and not sim.state.played_cards_this_turn.is_empty():
				id = sim.state.played_cards_this_turn.back()
			var card: CardDef = sim.card_db.get(id)
			if card != null:
				var node := _node("auto_%d" % index, card.display_name, 0, "自动打出（效果已计入总预测）。")
				node["context"] = true
				node["text"] = "自动"
				nodes.append(node)
	return nodes


static func _affects(effects: Array[Effect], target: StringName) -> bool:
	for effect in effects:
		if effect.kind in [Effect.Kind.ADJUST_INDICATOR, Effect.Kind.APPLY_MODIFIER] and StringName(effect.params.get("target", "")) == target:
			return true
		if (effect.kind == Effect.Kind.GAIN_BUDGET and target == &"budget") or (effect.kind == Effect.Kind.GAIN_POLITICAL_CAPITAL and target == &"political_capital"):
			return true
	return false


static func _term(key: String, title: String, value: float, formula: String) -> Dictionary:
	var node := _node(key, title, value, formula + " = " + _signed(value))
	var input := _node("formula", formula, value, node["tooltip"])
	input["context"] = true
	input["text"] = "代入"
	node["children"].append(input)
	return node


static func _node(key: String, title: String, value: float, tooltip: String = "") -> Dictionary:
	return {"key": key, "title": title, "value": value, "tooltip": tooltip, "children": []}


static func _fmt(value: float) -> String:
	return TextFormatter.fmt(value)


static func _signed(value: float) -> String:
	return TextFormatter.signed(value)
