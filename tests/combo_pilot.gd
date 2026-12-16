extends RefCounted
## Shared deterministic, visible-state strategy for balance and regression runs.

var sim: Simulation
var state: GameState
var route: String
var hand_limit: int
var failure := ""
var adaptive: bool


func _init(simulation: Simulation, preferred_route: String, limit: int = 12, use_goals: bool = false) -> void:
	sim = simulation
	state = sim.state
	route = preferred_route
	hand_limit = limit
	adaptive = use_goals


func next_command() -> Command:
	if not state.pending_rewards.is_empty():
		var group: Dictionary = state.pending_rewards[0]
		var token := str(group.get("token", ""))
		if group.get("removal_pending", false):
			return Command.choose_removed_card(0, token)
		var best := -INF
		var pick := -1
		for i in group.options.size():
			var option: Reward = group.options[i]
			if not sim.reward_option_available(group, option):
				continue
			var score := _reward_score(option)
			if score > best:
				best = score
				pick = i
		return Command.claim_reward(0, pick, token)
	var retain := bool(state.flags.get("pending_retain", false))
	var review := bool(state.flags.get("pending_review", false))
	if retain or review or not state.flags.get("pending_discard_draw", []).is_empty():
		var pick := -1
		var best := -INF
		for i in state.hand.size():
			var score := _card_score(sim.card_db[state.hand[i]]) * (1 if retain else -1)
			if score > best:
				best = score
				pick = i
		if retain:
			return Command.choose_retained_card(pick)
		if review:
			return Command.choose_review_card(pick)
		return Command.choose_discard_card(pick)
	if state.pending_event != &"":
		var event: EconomyEventDef = sim.event_db[state.pending_event]
		var best := -INF
		var pick := -1
		for i in event.choices.size():
			var choice := event.choices[i]
			if not sim.event_choice_available(i):
				continue
			if choice.recovery_route == route or choice.set_flags.has(StringName("story_partner_" + route)):
				return Command.resolve_event(i)
			var score := _score(sim.event_effects(choice.effects)) + (3 if not choice.card_reward.is_empty() else 0)
			if score > best:
				best = score
				pick = i
		if pick == -1 and (event.has_choices() or not sim.event_choice_available(-1)):
			failure = "no affordable choice for %s" % event.id
			return null
		return Command.resolve_event(pick)
	for entry in state.aids:
		var aid: AidDef = entry.def
		if aid.id == &"arcadia_aid_fireside":
			if sim.economy.value(state, &"confidence") < 63:
				return Command.use_aid(aid.id)
		elif state.budget < 7 or aid.id == &"temporary_fiscal_support":
			return Command.use_aid(aid.id)
	# Limit speculative cycling by the bot, not the real player's combo depth.
	if int(state.flags.get("hand_cards_played_this_turn", 0)) >= hand_limit:
		return Command.end_turn()
	var action := Command.end_turn()
	var highest := 0.0
	for id in state.hand:
		var costs := sim.card_costs(id)
		if not costs.hand_requirement_met or not sim.can_spend_budget(costs.budget) or (costs.political > 0 and costs.political > state.political_capital):
			continue
		var score := _card_score(sim.card_db[id], costs)
		if score > highest:
			highest = score
			action = Command.play_card(id)
	return action


func _reward_score(reward: Reward) -> float:
	match reward.type:
		Reward.Type.CARD: return _card_score(sim.card_db[reward.id])
		Reward.Type.CABINET:
			var preferred := {"construction": "arcadia_cab_interior", "employment": "arcadia_cab_labor", "fiscal": "arcadia_cab_treasury"}
			if reward.id == preferred.get(route, ""):
				return 10
			return {"arcadia_cab_braintrust": 6, "arcadia_cab_labor": 5, "arcadia_cab_fed": 4, "cabinet_rowan": 4}.get(String(reward.id), 2)
	return 5.0 if reward.id == &"arcadia_aid_foreign_loan" else 3.0


func _card_score(card: CardDef, costs: Dictionary = {}) -> float:
	var score := _score(card.effects, card)
	if card.recovery_route == route or String(card.id).begins_with("combo_%s_" % route):
		score += 3 if costs.is_empty() else 0.8
	if route == "construction" and card.card_type == &"investment":
		score *= 1.3
	if route == "fiscal" and card.card_type == &"policy":
		score *= 1.3
	if costs.is_empty():
		return score / (1.0 + card.cost * 0.15 + card.political_cost * 0.25)
	if route == "fiscal" and _switches_type(card):
		score += 1.25
	var reserve := float(state.budget) / maxi(1, int(sim.rules.turns_per_year) - state.turn_in_year + 1)
	return score - costs.budget * (0.75 if reserve < 3 else 0.25) - costs.political * 0.25


func _switches_type(card: CardDef) -> bool:
	if state.played_cards_this_turn.is_empty():
		return false
	var previous: CardDef = sim.card_db[state.played_cards_this_turn.back()]
	return card.card_type != previous.card_type and card.card_type != &"reform" and previous.card_type != &"reform"


func _threshold(id: StringName, comparator: int, fallback: float) -> float:
	for condition in sim.current_goal().conditions:
		if condition.indicator == id and condition.comparator == comparator:
			return condition.value
	return fallback


func _protect_prices() -> bool:
	# Use the current chapter's published targets, never a future review or RNG.
	# A reform mandate has no additional inflation cap.
	return adaptive and sim.economy.value(state, &"inflation") >= _threshold(&"inflation", Condition.Comparator.LE, INF) - 3.0 \
		and sim.economy.value(state, &"gdp") >= _threshold(&"gdp", Condition.Comparator.GE, INF)


func _direct_delta(id: StringName, amount: float, percent: bool) -> float:
	var current := float(state.indicators.get(id, 0.0))
	if id == &"gdp" and percent:
		amount *= current / 100.0
	var bounds: Array = sim.economy.bounds.get(id, [])
	return amount if bounds.is_empty() else clampf(current + amount, bounds[0], bounds[1]) - current


func _score(effects: Array, card: CardDef = null) -> float:
	var result := 0.0
	for effect: Effect in effects:
		if effect.condition != null and not effect.condition.evaluate(state, sim.economy):
			continue
		var p := effect.params
		var amount := float(p.get("amount", p.get("value", 0)))
		if p.has("scale_by"):
			var metric := str(p.scale_by)
			var units := sim.resolver._scale_count(state, metric)
			if card != null and (CardDef.counts_toward(metric, card.card_type) or (metric == "policy_investment_switches" and _switches_type(card))):
				units += 1
			var cap := absf(float(p.get("cap", INF)))
			amount += clampf(units * float(p.per_unit), -cap, cap)
		match effect.kind:
			Effect.Kind.BRANCH:
				var take := sim.resolver._evaluate_branch_condition(p.condition, state, card)
				for raw in p.get("then" if take else "else", []):
					result += _score([Effect.from_dict(raw)], card)
			Effect.Kind.DRAW_CARDS: result += float(p.count) * (1.3 if state.hand.size() <= 3 else 0.65)
			Effect.Kind.CHOOSE_DISCARD_DRAW: result += 0.9
			Effect.Kind.GAIN_POLITICAL_CAPITAL: result += amount * (1.2 if state.political_capital <= 1 else 0.35)
			Effect.Kind.GAIN_BUDGET:
				if p.has("per_investment_played"):
					amount = minf(p.cap, amount + state.investments_played_this_turn * p.per_investment_played)
				result += amount * (0.85 if state.budget < 9 else 0.25)
			Effect.Kind.EXTEND_MODIFIERS:
				for modifier in state.modifiers:
					if sim.resolver.is_project(modifier, state) and int(modifier.data.get("extended_turns", 0)) < int(p.extension_cap):
						result += 1.2
			Effect.Kind.SPEND_BUDGET_SCALE: result += 3 if state.budget >= 14 else -2
			Effect.Kind.GAIN_CARD: result += 3
			Effect.Kind.APPLY_MODIFIER, Effect.Kind.ADJUST_INDICATOR:
				var current := sim.economy.value(state, p.target)
				var horizon := 9 if int(p.get("duration", 1)) < 0 else int(p.get("duration", 1))
				if adaptive and effect.kind == Effect.Kind.ADJUST_INDICATOR:
					amount = _direct_delta(p.target, amount, p.get("percent", false))
				if _protect_prices():
					if p.target == "gdp" and amount > 0:
						continue
					if p.target == "gdp_auto" and amount > 0:
						result -= amount * horizon
						continue
					if p.target == "inflation":
						result -= 5.0 * amount
						continue
				match str(p.target):
					"gdp_auto": result += amount * horizon * (0.55 if sim.economy.value(state, &"inflation") > 7 else 2.0)
					"gdp": result += amount * 1.4
					"confidence":
						var minimum := _threshold(&"confidence", Condition.Comparator.GE, 55) if adaptive else 55.0
						result += amount * (0.7 if current < minimum else (0.2 if current < 93 else 0.03)) * (1.3 if route == "employment" else 1.0)
					"unemployment":
						var maximum := _threshold(&"unemployment", Condition.Comparator.LE, 6) if adaptive else 6.0
						result -= amount * (2.5 if current > maximum else 0.4) * (1.3 if route == "employment" else 1.0)
					"inflation": result += (absf(current - 2) - absf(current + amount - 2)) * 1.6
					"interest_rate": result -= amount * horizon * 0.22
					"annual_income": result += amount * 0.65
					"natural_unemployment": result -= amount * 4
					_: result += 4 if horizon == 9 else 1.5
	return result
