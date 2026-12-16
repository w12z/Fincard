class_name EffectResolver
extends RefCounted

var economy: EconomyModel
var status_db: Dictionary = {}
var card_db: Dictionary = {}


func resolve(effect: Effect, state: GameState, rng: Rng) -> Array[Event]:
	if effect.condition != null and (economy == null or not effect.condition.evaluate(state, economy)):
		return []
	match effect.kind:
		Effect.Kind.APPLY_MODIFIER:
			return _apply_modifier(effect.params, state)
		Effect.Kind.REMOVE_MODIFIER:
			return _remove_modifier(effect.params, state)
		Effect.Kind.ADJUST_INDICATOR:
			return _adjust_indicator(effect.params, state)
		Effect.Kind.DRAW_CARDS:
			return draw_cards(state, rng, int(effect.params.get("count", 0)))
		Effect.Kind.CHOOSE_DISCARD_DRAW:
			if not state.hand.is_empty():
				var requests: Array = state.flags.get("pending_discard_draw", [])
				requests.append({"draw_count": maxi(0, int(effect.params.get("draw_count", 2)))})
				state.flags["pending_discard_draw"] = requests
			return []
		Effect.Kind.GAIN_BUDGET:
			return _gain_resource(effect.params, state, &"budget")
		Effect.Kind.GAIN_POLITICAL_CAPITAL:
			return _gain_resource(effect.params, state, &"political_capital")
		Effect.Kind.BRANCH:
			return _resolve_branch(effect.params, state, rng)
		Effect.Kind.GAIN_CARD:
			var id := StringName(effect.params.get("card", ""))
			var card: CardDef = card_db.get(id)
			if card == null:
				push_error("Unknown granted card: %s" % id)
				return []
			if not card.available_in_chapter(state) or (card.once_per_run and state.owns_or_enacted(id)):
				return []
			state.deck.append(id)
			return [Event.new(Event.Kind.CARD_GAINED, {"card_id": id})]
		Effect.Kind.EXTEND_MODIFIERS:
			return _extend_modifiers(effect.params, state)
		Effect.Kind.SPEND_BUDGET_SCALE:
			return _spend_budget_scale(effect.params, state)
		_:
			return []


static func draw_cards(state: GameState, rng: Rng, count: int) -> Array[Event]:
	var drawn := 0
	while drawn < count and state.draw_card(rng):
		drawn += 1
	if drawn == 0:
		return []
	return [Event.new(Event.Kind.CARDS_DRAWN, {"count": drawn})]


func _resolve_branch(params: Dictionary, state: GameState, rng: Rng) -> Array[Event]:
	var raw_condition = params.get("condition")
	if raw_condition is Dictionary and economy != null:
		if _evaluate_branch_condition(raw_condition, state):
			return _resolve_effects(params.get("then", []), state, rng)
		return _resolve_effects(params.get("else", []), state, rng)
	return _resolve_effects(params.get("then", []), state, rng)


func _evaluate_branch_condition(raw_condition: Dictionary, state: GameState, pending: CardDef = null) -> bool:
	if raw_condition.has("metric"):
		var metric := str(raw_condition["metric"])
		var current := float(_scale_count(state, metric))
		# Cost previews run before the play is recorded; resolution runs after it.
		if pending != null and CardDef.counts_toward(metric, pending.card_type):
			current += 1
		var comparator: int = Condition.COMPARATOR_NAMES.get(raw_condition.get("comparator", "ge"), Condition.Comparator.GE)
		var target_val := float(raw_condition.get("value", 0.0))
		match comparator:
			Condition.Comparator.GE: return current >= target_val
			Condition.Comparator.LE: return current <= target_val
			Condition.Comparator.GT: return current > target_val
			Condition.Comparator.LT: return current < target_val
			Condition.Comparator.EQ: return is_equal_approx(current, target_val)
		return false
	return Condition.from_dict(raw_condition).evaluate(state, economy)


func provides_political(card: CardDef, state: GameState, effects: Array) -> bool:
	for effect: Effect in effects:
		if effect.condition != null and not effect.condition.evaluate(state, economy):
			continue
		if effect.kind == Effect.Kind.GAIN_POLITICAL_CAPITAL and int(effect.params.get("amount", 0)) > 0:
			return true
		if effect.kind == Effect.Kind.BRANCH:
			var condition = effect.params.get("condition")
			var take_then := not (condition is Dictionary) or _evaluate_branch_condition(condition, state, card)
			var branch: Array[Effect] = []
			for raw in effect.params.get("then" if take_then else "else", []):
				branch.append(Effect.from_dict(raw))
			if provides_political(card, state, branch):
				return true
	return false


func is_limited_growth(modifier: Modifier, state: GameState) -> bool:
	return modifier.scope == Modifier.SCOPE_COEFFICIENT and modifier.target == &"gdp_auto" \
		and modifier.is_active(state.turn) and not modifier.is_permanent() and _is_positive_modifier(modifier, state)


func is_project(modifier: Modifier, state: GameState) -> bool:
	return bool(modifier.data.get("project", false)) and is_limited_growth(modifier, state)


func _scale_count(state: GameState, metric: String, orders: Array = []) -> int:
	match metric:
		"relief_plays":
			var relief: Array = state.flags.get("relief_orders", [])
			orders.append_array(relief)
			var retraining := int(state.flags.get("retraining_order", 0))
			if retraining > 0:
				orders.append(retraining)
				orders.sort()
				return relief.size() + 1
			return relief.size()
		"policy_investment_switches":
			# The earlier card in each adjacent pair supplies the link, including
			# the one into the current card. A reform breaks adjacency only.
			var previous := &""
			var switches := 0
			for i in state.played_cards_this_turn.size():
				var played: CardDef = card_db.get(state.played_cards_this_turn[i])
				var kind := played.card_type if played != null else &""
				if (previous == &"policy" and kind == &"investment") or (previous == &"investment" and kind == &"policy"):
					switches += 1
					orders.append(i)
				previous = kind
			return switches
		"policies_played_this_turn":
			return int(state.flags.get("policies_played_this_turn", 0))
		"investments_played_this_turn":
			return state.investments_played_this_turn
		"cards_played_this_turn":
			return state.cards_played_this_turn
		"active_growth_mods":
			var count := 0
			for modifier in state.modifiers:
				if is_project(modifier, state):
					count += 1
					orders.append(modifier.source_order(state.turn))
			return count
		"enacted_reforms":
			var count := 0
			for key in state.flags:
				if not String(key).begins_with("enacted:") or not bool(state.flags[key]):
					continue
				var enacted: CardDef = card_db.get(StringName(String(key).trim_prefix("enacted:")))
				if enacted != null and enacted.card_type == &"reform":
					count += 1
					orders.append(state.played_cards_this_turn.find(enacted.id) + 1)
			return count
		"confidence_tiers":
			var confidence := economy.value(state, &"confidence") if economy != null else float(state.indicators.get(&"confidence", 0.0))
			return maxi(0, int(floorf(confidence / 20.0)))
	return 0


func _played_orders(state: GameState, metric: String, units: int) -> Array:
	var orders := []
	for i in state.played_cards_this_turn.size():
		if orders.size() >= units:
			break
		var card: CardDef = card_db.get(state.played_cards_this_turn[i])
		if CardDef.counts_toward(metric, card.card_type if card != null else &""):
			orders.append(i + 1)
	return orders


func _scaled_bonus(params: Dictionary, state: GameState, details: Dictionary) -> float:
	if not params.has("scale_by"):
		return 0.0
	var per_unit := float(params.get("per_unit", 0.0))
	var metric := str(params["scale_by"])
	var orders := []
	var bonus := float(_scale_count(state, metric, orders)) * per_unit
	if params.has("cap"):
		var cap_val := absf(float(params["cap"]))
		bonus = maxf(-cap_val, bonus) if per_unit < 0.0 else minf(cap_val, bonus)
	if not is_zero_approx(bonus):
		# Preserve the inputs at resolution time, including a partially capped last unit.
		details["scale_by"] = metric
		var units := ceili(bonus / per_unit - 0.000001)
		if metric.ends_with("_played_this_turn"):
			orders = _played_orders(state, metric, units)
		details["source_orders"] = orders.slice(0, units)
	return bonus


func _resolve_effects(raw_list: Variant, state: GameState, rng: Rng) -> Array[Event]:
	if not (raw_list is Array):
		return []
	var events: Array[Event] = []
	for raw in raw_list:
		if raw is Dictionary:
			events.append_array(resolve(Effect.from_dict(raw), state, rng))
	return events


func _apply_modifier(params: Dictionary, state: GameState) -> Array[Event]:
	var details := {}
	var mod_value := float(params.get("value", 0.0)) + _scaled_bonus(params, state, details)
	var modifier := Modifier.new(
		StringName(params.get("target", "")),
		Modifier.op_from(params.get("op", "add")),
		mod_value,
		int(params.get("duration", 0)),
		StringName(params.get("source", "")),
		StringName(params.get("scope", "indicator"))
	)
	modifier.stacks = maxi(1, int(params.get("stacks", 1)))
	if modifier.scope == Modifier.SCOPE_SPECIAL:
		var definition: StatusDef = status_db.get(modifier.target)
		modifier.rule = StringName(params.get("rule", definition.rule if definition != null else ""))
		modifier.amount = int(params.get("amount", definition.amount if definition != null else 1))
		modifier.data = definition.parameters.duplicate(true) if definition != null else {}
		modifier.data.merge(params.get("data", {}), true)
		if modifier.data.get("allow_zero_stacks", false):
			modifier.stacks = maxi(0, int(params.get("stacks", 0)))
		modifier.ready_turn = state.turn + (1 if definition != null and definition.start_next_turn else 0)
		if modifier.source == &"" and definition != null:
			modifier.source = StringName(definition.display_name)
		if modifier.rule == &"":
			push_error("Unknown special modifier: %s" % modifier.target)
			return []
		for existing in state.modifiers:
			if existing.scope != Modifier.SCOPE_SPECIAL or existing.target != modifier.target or existing.is_expired():
				continue
			if definition == null or definition.stackable:
				existing.stacks += modifier.stacks
				if modifier.is_permanent():
					existing.remaining_turns = -1
				elif not existing.is_permanent():
					existing.remaining_turns = maxi(existing.remaining_turns, modifier.remaining_turns)
				return [Event.new(Event.Kind.MODIFIER_APPLIED, {
					"target": existing.target,
					"scope": existing.scope,
					"op": existing.op,
					"value": existing.effective_value(),
					"source": existing.source,
				})]
			return []
	state.modifiers.append(modifier)
	details.merge({
		"target": modifier.target,
		"op": modifier.op,
		"value": modifier.effective_value(),
		"scope": modifier.scope,
		"source": modifier.source,
	})
	return [Event.new(Event.Kind.MODIFIER_APPLIED, details)]


func _remove_modifier(params: Dictionary, state: GameState) -> Array[Event]:
	var target := StringName(params.get("target", ""))
	var source := StringName(params.get("source", ""))
	var scope := StringName(params.get("scope", ""))
	var kept: Array[Modifier] = []
	var events: Array[Event] = []
	for modifier in state.modifiers:
		var matches_target := target == &"" or modifier.target == target
		var matches_source := source == &"" or modifier.source == source
		var matches_scope := scope == &"" or modifier.scope == scope
		var matches_duration := not bool(params.get("temporary_only", false)) or not modifier.is_permanent()
		var matches_positive := not bool(params.get("positive_only", false)) or _is_positive_modifier(modifier, state)
		if matches_target and matches_source and matches_scope and matches_duration and matches_positive:
			events.append(Event.new(Event.Kind.MODIFIER_EXPIRED, {
				"target": modifier.target,
				"scope": modifier.scope,
				"source": modifier.source,
			}))
		else:
			kept.append(modifier)
	state.modifiers = kept
	return events


func _is_positive_modifier(modifier: Modifier, state: GameState) -> bool:
	match modifier.op:
		Modifier.Op.ADD:
			return modifier.effective_value() > 0.0
		Modifier.Op.MUL:
			return modifier.effective_value() > 1.0
		Modifier.Op.OVERRIDE:
			if modifier.scope == Modifier.SCOPE_COEFFICIENT and economy != null:
				var base := float(economy.scenario_coefficients.get(modifier.target, economy.base_coefficients.get(modifier.target, 0.0)))
				return modifier.effective_value() > base
			return modifier.effective_value() > float(state.indicators.get(modifier.target, 0.0))
	return false


func _adjust_indicator(params: Dictionary, state: GameState) -> Array[Event]:
	var target := StringName(params.get("target", ""))
	var details := {}
	var delta := float(params.get("amount", 0.0)) + _scaled_bonus(params, state, details)
	if bool(params.get("percent", false)):
		if target == &"gdp":
			var gdp := float(state.indicators.get(&"gdp", 0.0))
			delta = delta / 100.0 * gdp
		else:
			push_warning("percent only applies to gdp; applying absolute value to %s" % target)
	var previous := float(state.indicators.get(target, 0.0))
	if (target == &"unemployment" and delta < 0) or (target == &"confidence" and delta > 0):
		details["requested_delta"] = delta
	state.indicators[target] = previous + delta
	if economy != null:
		economy.clamp_indicator(state, target)
	delta = float(state.indicators.get(target, 0.0)) - previous
	details.merge({
		"indicator": target,
		"previous": previous,
		"current": previous + delta,
		"delta": delta,
	})
	return [Event.new(Event.Kind.INDICATOR_CHANGED, details)]


func _gain_resource(params: Dictionary, state: GameState, resource: StringName) -> Array[Event]:
	var amount := int(params.get("amount", 0))
	var details := {"resource": resource}
	if resource == &"budget" and params.has("per_investment_played"):
		var per_investment := int(params["per_investment_played"])
		var base := amount
		amount += state.investments_played_this_turn * per_investment
		amount = mini(amount, int(params.get("cap", amount)))
		if per_investment > 0 and amount > base:
			var units := ceili(float(amount - base) / per_investment)
			details["source_orders"] = _played_orders(state, "investments_played_this_turn", units)
	elif params.has("scale_by"):
		amount += roundi(_scaled_bonus(params, state, details))
	if resource == &"budget":
		state.budget += amount
	else:
		state.political_capital += amount
	details["amount"] = amount
	return [Event.new(Event.Kind.RESOURCE_CHANGED, details)]


func _extend_modifiers(params: Dictionary, state: GameState) -> Array[Event]:
	var events: Array[Event] = []
	var scope := StringName(params.get("scope", ""))
	var target := StringName(params.get("target", ""))
	var positive_only := bool(params.get("positive_only", false))
	var projects_only := bool(params.get("projects_only", false))
	var delta := maxi(1, int(params.get("amount", 1)))
	for modifier in state.modifiers:
		if modifier.is_expired() or modifier.is_permanent():
			continue
		if scope != &"" and modifier.scope != scope:
			continue
		if target != &"" and modifier.target != target:
			continue
		if positive_only and not _is_positive_modifier(modifier, state):
			continue
		if projects_only and not is_project(modifier, state):
			continue
		var applied := delta
		if params.has("extension_cap"):
			var used := int(modifier.data.get("extended_turns", 0))
			applied = mini(delta, int(params["extension_cap"]) - used)
			if applied <= 0:
				continue
			modifier.data["extended_turns"] = used + applied
		modifier.remaining_turns += applied
		events.append(Event.new(Event.Kind.MODIFIER_APPLIED, {
			"extended_by": applied,
			"source_order": modifier.source_order(state.turn),
			"target": modifier.target,
			"scope": modifier.scope,
			"op": modifier.op,
			"value": modifier.effective_value(),
			"source": modifier.source,
		}))
	return events


func _spend_budget_scale(params: Dictionary, state: GameState) -> Array[Event]:
	var events: Array[Event] = []
	var max_spend := maxi(0, int(params.get("max_spend", 10)))
	var step := maxi(1, int(params.get("step", 2)))
	var units := mini(max_spend, maxi(0, state.budget)) / step
	if units <= 0:
		return events
	var actual_spend := units * step
	state.budget -= actual_spend
	events.append(Event.new(Event.Kind.RESOURCE_CHANGED, {"resource": &"budget", "amount": -actual_spend}))
	var growth_per_unit := float(params.get("growth_per_unit", 0.0))
	if growth_per_unit > 0.0:
		events.append_array(_apply_modifier({
			"scope": "coefficient",
			"target": "gdp_auto",
			"op": "add",
			"value": growth_per_unit * units,
			"duration": int(params.get("duration", 3)),
			"source": str(params.get("source", "")),
		}, state))
	var confidence_per_unit := float(params.get("confidence_per_unit", 0.0))
	if not is_zero_approx(confidence_per_unit):
		events.append_array(_adjust_indicator({"target": "confidence", "amount": confidence_per_unit * units}, state))
	return events
