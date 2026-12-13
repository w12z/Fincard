class_name EconomyForecast
extends RefCounted


static func text(sim: Simulation, labels: Dictionary, include_formulas: bool = true) -> String:
	var next := sim.forecast_next_turn()
	return from_state(sim, labels, next, include_formulas)


static func from_state(sim: Simulation, labels: Dictionary, next: GameState, include_formulas: bool = true, clickable: bool = false) -> String:
	if next == null:
		return "请先完成当前选择" if sim.state.run_status == GameState.RunStatus.RUNNING else "本局已结束"
	var parts := PackedStringArray(["[color=#667085]不含事件及新增奖励[/color]"])
	if include_formulas:
		parts.insert(0, "[b]下回合预测[/b]")
	for id in sim.economy.indicator_ids + sim.economy.derived_ids:
		var current := sim.economy.value(sim.state, id)
		var future := sim.economy.value(next, id)
		# The indicator panel already shows current values and the forecast ghost,
		# so this list only carries what changes.
		var row := "%s  %s" % [TextFormatter.indicator(labels, id), colored_delta(sim, id, current, future)]
		if is_zero_approx(future - current):
			row = "[color=#%s]%s  ±0[/color]" % [UiTheme.MUTED.to_html(false), TextFormatter.indicator(labels, id)]
		if clickable and String(id) in EconomyCalculation.INDICATOR_IDS:
			row = "[url=waterfall:%s]%s[/url]" % [id, row]
		parts.append(row)
	if next.budget != sim.state.budget:
		parts.append("预算  %s" % colored_delta(sim, &"budget", sim.state.budget, next.budget))
	if next.political_capital != sim.state.political_capital:
		parts.append("政治点  %s" % colored_delta(sim, &"political_capital", sim.state.political_capital, next.political_capital))
	if next.run_status != GameState.RunStatus.RUNNING:
		parts.append("本次结算：%s" % ("目标达成" if next.run_status == GameState.RunStatus.WON else "计划失败"))
	if include_formulas:
		parts.append("\n[b]本次经济结算[/b]")
		parts.append(formulas(sim))
	return "\n".join(parts)


static func colored_delta(sim: Simulation, id: StringName, current: float, future: float) -> String:
	return "[color=#%s]%s[/color]" % [change_color(sim, id, current, future).to_html(false), TextFormatter.signed(future - current)]


static func change_color(sim: Simulation, id: StringName, current: float, future: float) -> Color:
	var delta := future - current
	if is_zero_approx(delta):
		return UiTheme.MUTED
	var favorable := delta > 0
	match id:
		&"unemployment": favorable = delta < 0
		&"inflation":
			var target := sim.economy.coefficient(sim.state, &"inflation_target")
			if is_equal_approx(absf(future - target), absf(current - target)):
				return UiTheme.MUTED
			favorable = absf(future - target) < absf(current - target)
		&"interest_rate":
			# Rate changes have trade-offs; no universal good/bad direction.
			return UiTheme.MUTED
	return UiTheme.POSITIVE if favorable else UiTheme.NEGATIVE


static func formulas(sim: Simulation) -> String:
	var c := func(id: StringName) -> String: return TextFormatter.fmt(sim.economy.coefficient(sim.state, id))
	var v := func(id: StringName) -> String: return TextFormatter.fmt(sim.economy.value(sim.state, id))
	var growth := float(sim.economy.derived[&"growth"].call(sim.state, sim.economy))
	var g := TextFormatter.fmt(growth)
	var parts := PackedStringArray()
	var inflation_target := sim.economy.coefficient(sim.state, &"inflation_target")
	var low := TextFormatter.fmt(inflation_target - 2.0)
	var high := TextFormatter.fmt(inflation_target + 2.0)
	var drag := TextFormatter.fmt(EconomyBuilder.inflation_growth_drag(sim.state, sim.economy))
	parts.append("温和物价区间：%s%% ～ %s%%" % [low, high])
	parts.append("物价拖累 = max(%s − %s, 0) × 0.15 + max(%s − %s, 0) × 0.20 = %s" % [v.call(&"inflation"), high, low, v.call(&"inflation"), drag])
	parts.append("回合增长率 = %s + %s / 100 − %s / 10 − %s = %s%%" % [c.call(&"gdp_auto"), v.call(&"confidence"), v.call(&"interest_rate"), drag, g])
	parts.append("ΔGDP = %s × %s / 100" % [v.call(&"gdp"), g])
	var inflation := "Δ通胀 = (%s − %s + 1.5 × %s) / 10" % [c.call(&"inflation_target"), v.call(&"inflation"), g]
	if not is_zero_approx(sim.economy.coefficient(sim.state, &"infl_anchor")):
		inflation += " + %s × (%s − %s)" % [c.call(&"infl_anchor"), c.call(&"inflation_target"), v.call(&"inflation")]
	parts.append(inflation)
	var unemployment := "Δ失业率 = (%s − %s) / 10 − %s / %s" % [c.call(&"natural_unemployment"), v.call(&"unemployment"), g, "8" if growth > 0.0 else "2"]
	if not is_zero_approx(sim.economy.coefficient(sim.state, &"u_revert")):
		unemployment += " − %s × max(%s − %s, 0)" % [c.call(&"u_revert"), v.call(&"unemployment"), c.call(&"natural_unemployment")]
	parts.append(unemployment)
	var confidence := "Δ信心 = %s%s − |%s − %s| / 5 − max(%s − %s, 0) / 5 − max(50 − %s, 0) × 0.05" % [g, " / 2" if growth > 0.0 else "", v.call(&"inflation"), c.call(&"inflation_target"), v.call(&"unemployment"), c.call(&"natural_unemployment"), v.call(&"confidence")]
	if sim.state.budget < 0:
		confidence += " − %d / 5" % absi(sim.state.budget)
	var market_delta := EconomyBuilder.special_confidence_delta(sim.state, growth)
	if not is_zero_approx(market_delta):
		confidence += " %s" % TextFormatter.signed(market_delta)
	parts.append(confidence)
	# Equation results come from the same callables as the simulation, not a
	# second implementation of the economy's arithmetic.
	for id in sim.economy.indicator_ids:
		if sim.economy.equations.has(id):
			var delta := float(sim.economy.equations[id].call(sim.state, sim.economy, sim.rng.snapshot()))
			parts.append("Δ%s = %s" % [EconomyCalculation.short_name(id), TextFormatter.signed(delta)])
	return "\n".join(parts)


static func parameters(sim: Simulation, labels: Dictionary) -> String:
	var parts := PackedStringArray(["[b]规则[/b]"])
	var names := {
		"draw_per_turn": "每回合抽牌", "turns_per_year": "每财年回合",
		"reward_option_count": "每次奖励可选数", "card_reward_groups": "财年卡牌奖励次数",
		"political_capital_per_turn": "每回合基础政治点", "random_event_chance": "随机事件概率",
		"budget_retention": "跨年预算结转比例",
	}
	for key in names:
		var value := float(sim.rules.get(key, 0))
		var text := TextFormatter.fmt(value * 100.0) + "%" if key in ["budget_retention", "random_event_chance"] else TextFormatter.fmt(value)
		parts.append("%s：%s" % [names[key], text])
	parts.append("\n[b]指标上下限[/b]")
	for id in sim.economy.bounds:
		var pair: Array = sim.economy.bounds[id]
		parts.append("%s：%s ～ %s" % [TextFormatter.indicator(labels, id), TextFormatter.fmt(pair[0]), TextFormatter.fmt(pair[1])])
	return "\n".join(parts)
