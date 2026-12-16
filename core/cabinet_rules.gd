class_name CabinetRules
extends RefCounted

# A contribution is the realized change, after bounds and empty-deck checks.
# A single activation can pay in several currencies. Passive coefficients are
# recorded once at appointment, not projected into hypothetical GDP gains.
const LABELS := {
	"budget": "预算", "political_capital": "政治点", "draw": "抽牌", "replay": "重放",
	"gdp": "GDP", "unemployment": "失业率", "confidence": "信心", "inflation": "通胀",
	"extension": "项目延长", "gdp_auto": "潜在增长率", "rare": "稀有权重",
	"natural_unemployment": "自然失业率", "infl_anchor": "通胀锚定",
}
const UNITS := {
	"extension": "回合", "draw": "张", "replay": "次", "gdp_auto": "个百分点",
	"natural_unemployment": "个百分点", "unemployment": "个百分点", "inflation": "个百分点",
}


static func summary(stats: Dictionary) -> String:
	var entries := PackedStringArray()
	var totals: Dictionary = stats.get("totals", {})
	for key in LABELS:
		if not totals.has(key):
			continue
		var value := float(totals[key])
		var amount := str(roundi(value)) if is_equal_approx(value, roundf(value)) else String.num(value, 2)
		if value > 0:
			amount = "+" + amount
		entries.append("%s %s%s" % [LABELS[key], amount, UNITS.get(key, "")])
	return " · ".join(entries) if not entries.is_empty() else "尚未触发"


static func credit(state: GameState, id: StringName, gains: Dictionary) -> void:
	if not state.cabinet_stats.has(id):
		return
	var stats: Dictionary = state.cabinet_stats[id]
	var totals: Dictionary = stats.totals
	var active := false
	for key in gains:
		var value := float(gains[key])
		if not is_zero_approx(value):
			totals[key] = float(totals.get(key, 0)) + value
			active = true
	if active:
		stats.count += 1
		stats.turn = state.turn


static func credit_events(state: GameState, id: StringName, events: Array[Event], gains: Dictionary = {}) -> void:
	for event in events:
		var p := event.params
		p["cabinet_id"] = id
		var key := ""
		var value := 0.0
		match event.kind:
			Event.Kind.RESOURCE_CHANGED:
				key = str(p.resource)
				value = p.amount
			Event.Kind.INDICATOR_CHANGED:
				key = str(p.indicator)
				value = p.delta
			Event.Kind.CARDS_DRAWN:
				key = "draw"
				value = p.count
			Event.Kind.MODIFIER_APPLIED:
				if p.has("extended_by"):
					key = "extension"
					value = p.extended_by
				elif p.scope == Modifier.SCOPE_COEFFICIENT or p.scope == Modifier.SCOPE_REWARD:
					key = str(p.target)
					value = p.value
		if key != "":
			gains[key] = float(gains.get(key, 0)) + value
	credit(state, id, gains)


static func _grant(sim: Simulation, cabinet: CabinetDef, events: Array[Event], units: float = 1.0, projects: Array[Modifier] = []) -> void:
	var changes: Array[Event] = []
	for key in cabinet.ability.grant:
		var amount := float(cabinet.ability.grant[key]) * units
		var effect: Effect
		match key:
			"extension":
				for project in projects:
					project.remaining_turns += int(amount)
					changes.append(Event.new(Event.Kind.MODIFIER_APPLIED, {
						"scope": project.scope, "target": project.target, "op": project.op,
						"source": project.source, "source_order": project.source_order(sim.state.turn),
						"extended_by": int(amount), "value": project.effective_value(),
					}))
				continue
			"budget": effect = Effect.new(Effect.Kind.GAIN_BUDGET, {"amount": int(amount)})
			"political_capital": effect = Effect.new(Effect.Kind.GAIN_POLITICAL_CAPITAL, {"amount": int(amount)})
			"draw": effect = Effect.new(Effect.Kind.DRAW_CARDS, {"count": int(amount)})
			_: effect = Effect.new(Effect.Kind.ADJUST_INDICATOR, {"target": key, "amount": amount})
		changes.append_array(sim.resolver.resolve(effect, sim.state, sim.rng))
	credit_events(sim.state, cabinet.id, changes)
	events.append_array(changes)


static func on_aid(sim: Simulation, events: Array[Event]) -> void:
	for cabinet in sim.state.cabinets:
		if cabinet.ability.get("on") == "aid" and _activate(sim.state, cabinet):
			_grant(sim, cabinet, events)


static func on_settlement(sim: Simulation, events: Array[Event]) -> void:
	var complete := 0
	for modifier in sim.state.modifiers:
		if modifier.remaining_turns == 1 and sim.resolver.is_limited_growth(modifier, sim.state):
			complete += 1
	for cabinet in sim.state.cabinets:
		var units := 0
		match cabinet.ability.get("on"):
			"reserve": units = clampi(sim.state.political_capital, 0, 2)
			"completion": units = mini(3, complete)
			"first_completion": units = mini(1, complete)
		if units > 0 and _activate(sim.state, cabinet):
			_grant(sim, cabinet, events, units)


# The cooldown is independent of other passives and the contribution counter:
# hitting a cap or drawing from an empty pile still consumes a first trigger.
static func _activate(state: GameState, cabinet: CabinetDef) -> bool:
	var stats: Dictionary = state.cabinet_stats[cabinet.id]
	var period := state.year if cabinet.ability.on == "annual_reform" else state.turn
	if int(stats.get("last_activation", -1)) == period:
		return false
	stats["last_activation"] = period
	return true


# Only direct card effects qualify. Freeze all inputs before paying out, so
# cabinet order cannot turn another adviser's refund into a card trigger.
static func on_play(sim: Simulation, card: CardDef, card_events: Array[Event], automatic: bool,
		exhausted: bool, job: bool, confidence: bool, events: Array[Event]) -> Array[StringName]:
	var state := sim.state
	var investment := card.card_type == &"investment"
	var policy := card.card_type == &"policy"
	var manual_reform := not automatic and card.card_type == &"reform"
	var earlier_job := bool(state.flags.get("cabinet_job", false))
	if job:
		state.flags["cabinet_job"] = true
	if investment and not automatic:
		state.flags["manual_investments"] = int(state.flags.get("manual_investments", 0)) + 1
	var replays: Array[StringName] = []
	if state.cabinets.is_empty():
		return replays
	var budget := state.budget
	var unemployment := sim.economy.value(state, &"unemployment")
	var previous := &""
	if state.played_cards_this_turn.size() >= 2:
		var prior: CardDef = sim.card_db.get(state.played_cards_this_turn[-2])
		if prior != null:
			previous = prior.card_type
	var revenue := false
	var disinflation := false
	var rate := false
	var overflow := 0.0
	for event in card_events:
		var p := event.params
		match event.kind:
			Event.Kind.RESOURCE_CHANGED:
				if p.resource == &"budget" and p.amount > 0:
					revenue = true
			Event.Kind.INDICATOR_CHANGED:
				if p.indicator == &"inflation" and p.delta < 0:
					disinflation = true
				if p.indicator == &"interest_rate" and not is_zero_approx(p.delta):
					rate = true
				if p.indicator == &"unemployment" and p.has("requested_delta"):
					overflow += maxf(0, p.delta - p.requested_delta)
			Event.Kind.MODIFIER_APPLIED:
				if p.scope == Modifier.SCOPE_INDICATOR and p.target == &"interest_rate" and not is_zero_approx(p.value):
					rate = true
	var projects: Array[Modifier] = []
	var active := 0
	if investment:
		for modifier in state.modifiers:
			if sim.resolver.is_limited_growth(modifier, state):
				active += 1
				if modifier.source_order(state.turn) == state.cards_played_this_turn:
					projects.append(modifier)
	for cabinet in state.cabinets:
		if cabinet.ability.is_empty():
			continue
		var fire := false
		var units := 1.0
		match cabinet.ability.on:
			"investment_pair": fire = investment and previous == &"investment"
			"grid": fire = investment and active >= 3
			"new_project": fire = not projects.is_empty()
			"lean_investment": fire = investment and not automatic and budget <= 5
			"third_manual_investment": fire = investment and not automatic and state.flags.manual_investments == 3
			"relief": fire = job or confidence
			"job": fire = job
			"third_relief": fire = (job or confidence) and state.flags.relief_orders.size() == 3
			"overflow":
				fire = not is_zero_approx(overflow)
				units = minf(2.0, overflow)
			"jobs_then_confidence": fire = earlier_job and confidence
			"manual_reform", "annual_reform": fire = manual_reform
			"policy_after_investment": fire = policy and previous == &"investment"
			"third_switch":
				if (investment and previous == &"policy") or (policy and previous == &"investment"):
					fire = sim.resolver._scale_count(state, "policy_investment_switches") == 3
			"funded_policy": fire = policy and revenue
			"all_types": fire = state.flags.types_played_this_turn.size() == 3
			"exhausted": fire = exhausted
			"confidence_policy": fire = policy and confidence
			"disinflation": fire = disinflation
			"interest": fire = rate
			"lean_policy": fire = policy and not automatic and budget <= 4
			"prosperity": fire = confidence and unemployment <= 4
		if not fire or not _activate(state, cabinet):
			continue
		if cabinet.ability.grant.has("replay"):
			replays.append(cabinet.id)
		else:
			_grant(sim, cabinet, events, units, projects)
	return replays
