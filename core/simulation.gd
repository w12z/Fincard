class_name Simulation
extends RefCounted

const TURN_REWARD_INTERVAL := 4

var state: GameState
var rng: Rng
var economy: EconomyModel
var resolver: EffectResolver
var turns: TurnStateMachine
var trigger_engine: TriggerEngine

var rules: Dictionary = {}
var card_db: Dictionary = {}
var scenario_db: Dictionary = {}
var event_db: Dictionary = {}
var cabinet_db: Dictionary = {}
var aid_db: Dictionary = {}
var group_db: Dictionary = {}
var status_db: Dictionary = {}

var card_reward_pool: Array[StringName] = []
var cabinet_reward_pool: Array[StringName] = []
var aid_reward_pool: Array[StringName] = []

var _scenario: ScenarioDef
var _chapter_goal: GoalDef
var _skip_card_choices: bool = false


func _init(seed_value: int) -> void:
	state = GameState.new()
	state.seed_value = seed_value
	rng = Rng.new(seed_value)
	economy = EconomyModel.new()
	resolver = EffectResolver.new()
	resolver.economy = economy
	turns = TurnStateMachine.new()
	trigger_engine = TriggerEngine.new()


func start_run(scenario_id: StringName) -> Array[Event]:
	var events: Array[Event] = []
	if not scenario_db.has(scenario_id):
		push_warning("Unknown scenario: %s" % scenario_id)
		return events
	_scenario = scenario_db[scenario_id]
	economy.set_scenario_coefficients(_scenario.economy_overrides)
	economy.reset_bounds()
	economy.apply_bounds_overrides(_scenario.bounds_overrides)
	_reset_state()
	state.scenario_id = _scenario.id
	state.base_annual_income = _scenario.annual_income
	state.base_budget_retention = float(rules.get("budget_retention", 0.5))
	economy.set_active_indicators(_scenario.indicators.keys())
	for id in _scenario.indicators:
		state.indicators[id] = float(_scenario.indicators[id])
	state.deck = _scenario.starting_deck.duplicate()
	rng.shuffle(state.deck)
	events.append(Event.new(Event.Kind.RUN_STARTED, {"scenario": _scenario.id}))
	for effect in _scenario.innate_modifiers:
		events.append_array(resolver.resolve(effect, state, rng))
	economy.refresh_derived(state)
	state.year = 1
	state.flags["opening_setup"] = true
	events.append_array(_offer_rewards_or_finish())
	state.record_gdp(events, card_db)
	return events


func apply_command(command: Command) -> Array[Event]:
	var events: Array[Event] = []
	if state.run_status != GameState.RunStatus.RUNNING:
		return events
	if command.kind in [Command.Kind.PLAY_CARD, Command.Kind.USE_AID, Command.Kind.END_TURN] and not _can_act():
		return events
	match command.kind:
		Command.Kind.PLAY_CARD:
			events = _play_card(command.params)
		Command.Kind.END_TURN:
			events = _end_turn()
		Command.Kind.RESOLVE_EVENT:
			events = _resolve_event(command.params)
		Command.Kind.USE_AID:
			events = _use_aid(command.params)
		Command.Kind.CHOOSE_REWARD:
			events = _choose_reward(command.params)
		Command.Kind.CHOOSE_RETAINED_CARD:
			events = _choose_retained_card(command.params)
		Command.Kind.CHOOSE_REVIEW_CARD:
			events = _choose_review_card(command.params)
		Command.Kind.CLAIM_REWARD:
			events = _claim_reward(command.params)
		Command.Kind.CHOOSE_DISCARD_CARD:
			events = _choose_discard_card(command.params)
		Command.Kind.CHOOSE_REMOVED_CARD:
			events = _choose_removed_card(command.params)
	if command.kind in [Command.Kind.PLAY_CARD, Command.Kind.USE_AID, Command.Kind.CHOOSE_REVIEW_CARD, Command.Kind.CHOOSE_DISCARD_CARD]:
		events = trigger_engine.process(events, state, resolver, rng, _iteration_limit())
		economy.refresh_derived(state)
		events.append_array(_check_end_conditions(false))
	if not events.is_empty() and not _skip_card_choices:
		state.record_gdp(events, card_db)
	return events


func forecast_next_turn() -> GameState:
	if state.run_status != GameState.RunStatus.RUNNING or not _can_act():
		return null
	# Use the actual turn pipeline on an isolated state/RNG. Future rewards and
	# unresolved event choices are excluded; existing cabinet triggers still run.
	var preview := _clone_for_preview()
	preview.rules["random_event_chance"] = 0.0
	preview.rules["reward_option_count"] = 0
	preview._skip_card_choices = true
	preview._end_turn()
	return preview.state


func forecast_after_card(card_id: StringName) -> Dictionary:
	if state.run_status != GameState.RunStatus.RUNNING or not _can_act():
		return {}
	var preview := _clone_for_preview()
	preview.rules["random_event_chance"] = 0.0
	preview.rules["reward_option_count"] = 0
	preview._skip_card_choices = true
	var events := preview.apply_command(Command.play_card(card_id))
	if not events.any(func(event: Event) -> bool: return event.kind == Event.Kind.CARD_PLAYED):
		return {}
	var immediate := preview.state.snapshot()
	if immediate.run_status != GameState.RunStatus.RUNNING:
		return {"immediate": immediate, "next": immediate}
	if not preview._can_act():
		return {"immediate": immediate, "next": null}
	preview._end_turn()
	return {"immediate": immediate, "next": preview.state}


func _clone_for_preview() -> Simulation:
	# Clone everything resolution can observe so previews never mutate the live run.
	var preview := Simulation.new(state.seed_value)
	preview.state = state.snapshot()
	preview.rng = rng.snapshot()
	preview.rules = rules.duplicate(true)
	preview._scenario = _scenario
	preview._chapter_goal = _chapter_goal
	preview.turns.phase = turns.phase
	preview.card_db = card_db
	preview.event_db = event_db
	preview.cabinet_db = cabinet_db
	preview.aid_db = aid_db
	preview.group_db = group_db
	preview.status_db = status_db
	preview.resolver.economy = preview.economy
	preview.resolver.card_db = card_db
	preview.resolver.status_db = status_db
	preview.economy.indicator_ids = economy.indicator_ids.duplicate()
	preview.economy.derived_ids = economy.derived_ids.duplicate()
	preview.economy.equations = economy.equations.duplicate()
	preview.economy.derived = economy.derived.duplicate()
	preview.economy.bounds = economy.bounds.duplicate(true)
	preview.economy.base_bounds = economy.base_bounds.duplicate(true)
	preview.economy.base_coefficients = economy.base_coefficients.duplicate()
	preview.economy.scenario_coefficients = economy.scenario_coefficients.duplicate()
	return preview


func _can_act() -> bool:
	return turns.phase == TurnStateMachine.Phase.MAIN and state.pending_event == &"" \
		and state.pending_rewards.is_empty() and not state.flags.get("pending_retain", false) \
		and not state.flags.get("pending_review", false) and state.flags.get("pending_discard_draw", []).is_empty()


func _reset_state() -> void:
	_chapter_goal = null
	state.played_discard_counts.clear()
	state.indicators.clear()
	state.modifiers.clear()
	state.deck.clear()
	state.hand.clear()
	state.discard.clear()
	state.cabinets.clear()
	state.cabinet_stats.clear()
	state.aids.clear()
	state.flags.clear()
	state.cards_played_this_turn = 0
	state.flags["hand_cards_played_this_turn"] = 0
	state.flags["automatic_play_orders"] = []
	state.played_cards_this_turn.clear()
	state.investments_played_this_turn = 0
	state.budget = 0
	state.political_capital = 0
	state.base_annual_income = 0
	state.base_budget_retention = 0.5
	state.pending_event = &""
	state.pending_event_choices.clear()
	state.pending_rewards.clear()
	state.turn = 0
	state.turn_in_year = 0
	state.year = 0
	state.run_status = GameState.RunStatus.RUNNING
	turns.phase = TurnStateMachine.Phase.TURN_START


func _start_turn(year_started: bool = false, year_opening_events: int = 0) -> Array[Event]:
	var events: Array[Event] = []
	turns.enter(TurnStateMachine.Phase.TURN_START)
	state.turn += 1
	state.turn_in_year += 1
	events.append_array(_update_crisis_modifiers())
	state.cards_played_this_turn = 0
	state.played_discard_counts.clear()
	state.flags["relief_orders"] = []
	state.flags.erase("retraining_order")
	state.flags["manual_investments"] = 0
	state.flags["cabinet_job"] = false
	state.flags["hand_cards_played_this_turn"] = 0
	state.flags["automatic_play_orders"] = []
	state.played_cards_this_turn.clear()
	state.investments_played_this_turn = 0
	state.flags["types_played_this_turn"] = []
	state.flags["policies_played_this_turn"] = 0
	state.flags["political_policies_played_this_turn"] = 0
	_grant_turn_resources(events)
	events.append_array(_activate_market_worry())
	if year_started:
		var year_events: Array[Event] = [Event.new(Event.Kind.YEAR_STARTED, {"year": state.year})]
		events.append_array(trigger_engine.process(year_events, state, resolver, rng, _iteration_limit()))
	var turn_events: Array[Event] = []
	turn_events.append(Event.new(Event.Kind.TURN_STARTED, {
		# Display the boundary before refills without changing trigger order.
		"opening_events": year_opening_events + events.size(),
		"turn": state.turn,
		"turn_in_year": state.turn_in_year,
		"year": state.year,
	}))
	events.append_array(trigger_engine.process(turn_events, state, resolver, rng, _iteration_limit()))
	events.append_array(_start_turn_recovery_modifiers())
	for modifier in StatusRules.active_modifiers(state):
		if modifier.rule not in [&"next_turn_replay", &"last_card_next_turn"] or int(modifier.data.get("queued_turn", state.turn + 1)) > state.turn:
			continue
		var replay_id := StringName(modifier.data.get("queued_card", ""))
		modifier.data.erase("queued_card")
		modifier.data.erase("queued_turn")
		if replay_id == &"":
			continue
		var automatic_events := _resolve_played_card(replay_id, true, modifier)
		if modifier.rule == &"last_card_next_turn" and not automatic_events.is_empty():
			CabinetRules.credit(state, &"cabinet_rowan", {"replay": 1})
		events.append_array(trigger_engine.process(automatic_events, state, resolver, rng, _iteration_limit()))
		economy.refresh_derived(state)
		events.append_array(_check_end_conditions(false))
		if state.run_status != GameState.RunStatus.RUNNING:
			return events
	events.append_array(_enter_main())
	if not _skip_card_choices and not state.hand.is_empty() and StatusRules.has_rule(state, &"start_turn_review"):
		state.flags["pending_review"] = true
	else:
		events.append_array(_schedule_event())
	economy.refresh_derived(state)
	return events


func _enter_main() -> Array[Event]:
	var events: Array[Event] = []
	turns.enter(TurnStateMachine.Phase.DRAW)
	var draw_count := maxi(0, int(rules.get("draw_per_turn", 0)) + int(economy.value(state, &"turn_draw_bonus")))
	events.append_array(_draw(draw_count))
	turns.enter(TurnStateMachine.Phase.MAIN)
	return events


func _has_cabinet(cabinet_id: StringName) -> bool:
	for cabinet in state.cabinets:
		if cabinet.id == cabinet_id:
			return true
	return false


func _flags_match(requires_flags: Array[StringName], forbids_flags: Array[StringName]) -> bool:
	for flag in requires_flags:
		if not bool(state.flags.get(String(flag), false)):
			return false
	for flag in forbids_flags:
		if bool(state.flags.get(String(flag), false)):
			return false
	return true


func _event_conditions_met(definition: EconomyEventDef) -> bool:
	if definition.requires_route != &"" and StringName(state.flags.get("recovery_route", "")) != definition.requires_route:
		return false
	return _flags_match(definition.requires_flags, definition.forbids_flags)


func _choice_conditions_met(choice: EventChoice) -> bool:
	if not _flags_match(choice.requires_flags, choice.forbids_flags):
		return false
	for cabinet_id in choice.requires_cabinets:
		if not _has_cabinet(cabinet_id):
			return false
	return true


func _record_story(set_flags: Array[StringName], followups: Array[Dictionary], story_log: String) -> void:
	for flag in set_flags:
		state.flags[String(flag)] = true
	if not followups.is_empty():
		var queued: Array = state.flags.get("queued_events", [])
		for item in followups:
			var event_id := StringName(item.get("event", ""))
			if event_id == &"":
				continue
			queued.append({"turn": state.turn + maxi(1, int(item.get("delay", 1))), "event": event_id})
		state.flags["queued_events"] = queued
	if story_log != "":
		var chronicle: Array = state.flags.get("story_chronicle", [])
		chronicle.append("第 %d 年 · %s" % [state.year, story_log])
		state.flags["story_chronicle"] = chronicle


func _scheduled_event_for_phase(phase: StringName) -> StringName:
	if _scenario == null:
		return &""
	var current_route := StringName(state.flags.get("recovery_route", ""))
	for entry in _scenario.scheduled_event_entries:
		if int(entry["turn"]) != state.turn or entry["phase"] != phase:
			continue
		var entry_route: StringName = entry.get("route", &"")
		if entry_route != &"" and entry_route != current_route:
			continue
		var event_id: StringName = entry["event"]
		if event_db.has(event_id) and _event_conditions_met(event_db[event_id]):
			return event_id
	return &""


func _schedule_event() -> Array[Event]:
	var events: Array[Event] = []
	if _scenario == null:
		return events
	var scheduled := _scheduled_event_for_phase(&"turn_start")
	if scheduled != &"":
		return _fire_event(scheduled)
	var queued: Array = state.flags.get("queued_events", [])
	for index in queued.size():
		var entry: Dictionary = queued[index]
		if int(entry.get("turn", 0)) > state.turn:
			continue
		var queued_id := StringName(entry.get("event", ""))
		if not event_db.has(queued_id) or not _event_conditions_met(event_db[queued_id]):
			continue
		queued.remove_at(index)
		state.flags["queued_events"] = queued
		return _fire_event(queued_id)
	# The original crisis pool belongs to the first term. The later acts use
	# scheduled scenes and callbacks, with unoccupied turns left for deck play.
	if _chapter_goal != null:
		return events
	if rng.next_float() >= float(rules.get("random_event_chance", 0.35)):
		return events
	var candidates: Array[StringName] = []
	if not _scenario.event_pool.is_empty():
		candidates = _scenario.event_pool.duplicate()
	else:
		for id in event_db:
			candidates.append(id)
	var allowed: Array[StringName] = []
	for id in candidates:
		if event_db.has(id) and _member_allowed("events", id):
			var definition: EconomyEventDef = event_db[id]
			if state.turn < definition.min_turn or (definition.max_turn > 0 and state.turn > definition.max_turn):
				continue
			if not _event_conditions_met(definition):
				continue
			var last_turn := int(state.flags.get("event_last:" + String(id), -1000))
			if state.turn - last_turn <= definition.cooldown:
				continue
			allowed.append(id)
	if allowed.is_empty():
		return events
	return _fire_event(rng.pick(allowed))


func _schedule_turn_end_event() -> Array[Event]:
	if _scenario == null or _skip_card_choices:
		return []
	var event_id := _scheduled_event_for_phase(&"turn_end")
	if event_id == &"":
		return []
	state.flags["resume_after_turn_event"] = true
	return _fire_event(event_id)


func event_effects(effects: Array[Effect]) -> Array[Effect]:
	var resolved: Array[Effect] = []
	for effect in effects:
		if effect.kind != Effect.Kind.ADJUST_INDICATOR or not effect.params.has("scale_modifier"):
			resolved.append(effect)
			continue
		var params := effect.params.duplicate(true)
		var modifier := StatusRules.find_modifier(state, StringName(params["scale_modifier"]))
		var layers := modifier.stacks if modifier != null and modifier.is_active(state.turn) else 0
		params["amount"] = float(params.get("amount", 0)) + float(params.get("amount_per_stack", 0)) * layers
		params.erase("scale_modifier")
		params.erase("amount_per_stack")
		var actual := Effect.new(effect.kind, params)
		actual.condition = effect.condition
		resolved.append(actual)
	return resolved


func _fire_event(event_id: StringName) -> Array[Event]:
	var events: Array[Event] = []
	var chosen: EconomyEventDef = event_db[event_id]
	state.flags["event_last:" + String(event_id)] = state.turn
	state.pending_event = event_id
	state.pending_event_choices.clear()
	for choice in chosen.choices:
		state.pending_event_choices.append({"label": choice.label, "description": choice.description, "recovery_route": choice.recovery_route})
	events.append(Event.new(Event.Kind.EVENT_TRIGGERED, {
		"event": event_id,
		"title": chosen.title,
		"description": chosen.description,
		"choices": state.pending_event_choices.duplicate(),
	}))
	return events


func _resolve_event(params: Dictionary) -> Array[Event]:
	var events: Array[Event] = []
	if state.pending_event == &"" or not event_db.has(state.pending_event):
		return events
	if not event_choice_available(int(params.get("choice_index", -1))):
		return events
	var definition: EconomyEventDef = event_db[state.pending_event]
	var resume_after_turn := bool(state.flags.get("resume_after_turn_event", false))
	var card_reward: Dictionary = {}
	if definition.has_choices():
		var index := int(params.get("choice_index", -1))
		var choice := definition.choices[index]
		var route := choice.recovery_route
		if route != &"":
			state.flags["recovery_route"] = route
		for effect in event_effects(choice.effects):
			events.append_array(resolver.resolve(effect, state, rng))
		_record_story(choice.set_flags, choice.followup_events, choice.story_log)
		card_reward = choice.card_reward
	else:
		for effect in event_effects(definition.effects):
			events.append_array(resolver.resolve(effect, state, rng))
		_record_story(definition.set_flags, definition.followup_events, definition.story_log)
	events.append(Event.new(Event.Kind.EVENT_RESOLVED, {"event": definition.id}))
	state.pending_event = &""
	state.pending_event_choices.clear()
	state.flags.erase("resume_after_turn_event")
	events = trigger_engine.process(events, state, resolver, rng, _iteration_limit())
	economy.refresh_derived(state)
	events.append_array(_check_end_conditions(false))
	if state.run_status == GameState.RunStatus.RUNNING and not card_reward.is_empty():
		events.append_array(_offer_event_card_reward(definition, card_reward, resume_after_turn))
		if not state.pending_rewards.is_empty():
			return events
	if resume_after_turn:
		if state.run_status == GameState.RunStatus.RUNNING:
			events.append_array(_continue_after_turn())
	else:
		turns.enter(TurnStateMachine.Phase.MAIN)
	return events


func _offer_event_card_reward(definition: EconomyEventDef, config: Dictionary, resume_after_turn: bool) -> Array[Event]:
	var selected_config := config.duplicate(true)
	if config.has("route_groups"):
		var route := String(state.flags.get("recovery_route", ""))
		var route_groups: Dictionary = config["route_groups"]
		var route_group: GroupDef = group_db.get(StringName(route_groups.get(route, "")))
		if route_group == null or route_group.type != &"cards":
			return []
		selected_config["cards"] = route_group.members
	config = selected_config
	var candidates: Array[StringName] = []
	var limit := maxi(1, int(config.get("option_count", 3)))
	for raw_id in config.get("cards", []):
		var id := StringName(raw_id)
		if candidates.size() < limit and not candidates.has(id) and _event_card_available(id):
			candidates.append(id)
	var fallback: Array[StringName] = []
	var group: GroupDef = group_db.get(StringName(config.get("fallback_group", "")))
	if group != null and group.type == &"cards":
		for id in group.members:
			if not candidates.has(id) and not fallback.has(id) and _event_card_available(id):
				fallback.append(id)
	while candidates.size() < limit and not fallback.is_empty():
		var id: StringName = rng.pick(fallback)
		fallback.erase(id)
		candidates.append(id)
	if candidates.is_empty():
		return []
	var options: Array[Reward] = []
	for id in candidates:
		options.append(Reward.new(Reward.Type.CARD, id, _reward_label(Reward.Type.CARD, id)))
	state.flags["reward_batch"] = int(state.flags.get("reward_batch", 0)) + 1
	state.pending_rewards.append({
		"type": Reward.Type.CARD, "options": options,
		"token": "event:%d:%s" % [int(state.flags["reward_batch"]), definition.id],
		"event": definition.id, "title": definition.title,
		"destination": config.get("destination", "hand"), "resume_after_turn": resume_after_turn,
	})
	return [Event.new(Event.Kind.REWARD_OFFERED, {"groups": state.pending_rewards.duplicate(true)})]


func _event_card_available(id: StringName) -> bool:
	var card: CardDef = card_db.get(id)
	if card == null:
		return false
	if card.recovery_route == &"":
		return _reward_available(Reward.Type.CARD, id)
	if card.rarity != &"special" or not card.available_in_chapter(state):
		return false
	return not card.once_per_run or not state.owns_or_enacted(id)


func reward_option_available(group: Dictionary, reward: Reward) -> bool:
	if group.has("event") and reward.type == Reward.Type.CARD:
		return _event_card_available(reward.id)
	return _reward_available(reward.type, reward.id)


func event_choice_available(choice_index: int) -> bool:
	if state.pending_event == &"" or not event_db.has(state.pending_event):
		return false
	var definition: EconomyEventDef = event_db[state.pending_event]
	if not definition.has_choices():
		return _effects_affordable(event_effects(definition.effects))
	if choice_index < 0 or choice_index >= definition.choices.size():
		return false
	var choice := definition.choices[choice_index]
	var route := choice.recovery_route
	if route != &"" and (_scenario == null or not _scenario.recovery_routes.has(String(route)) or state.flags.has("recovery_route")):
		return false
	if not _choice_conditions_met(choice):
		return false
	return _effects_affordable(event_effects(choice.effects))


func event_choice_lock_reason(choice_index: int) -> String:
	if state.pending_event == &"" or not event_db.has(state.pending_event):
		return ""
	var definition: EconomyEventDef = event_db[state.pending_event]
	if not definition.has_choices() or choice_index < 0 or choice_index >= definition.choices.size():
		return ""
	var choice := definition.choices[choice_index]
	var route := choice.recovery_route
	if route != &"" and (_scenario == null or not _scenario.recovery_routes.has(String(route)) or state.flags.has("recovery_route")):
		return "复苏路线已确定"
	for cabinet_id in choice.requires_cabinets:
		if not _has_cabinet(cabinet_id):
			var cabinet_name: String = cabinet_db[cabinet_id].display_name if cabinet_db.has(cabinet_id) else String(cabinet_id)
			return "需任命内阁：%s" % cabinet_name
	if not _flags_match(choice.requires_flags, choice.forbids_flags):
		return choice.lock_reason if choice.lock_reason != "" else "前置条件未满足"
	if not _effects_affordable(event_effects(choice.effects)):
		return "预算不足"
	return ""


func can_spend_budget(amount: int) -> bool:
	return amount <= 0 or state.budget - amount >= budget_floor()


func budget_floor() -> int:
	return -annual_income() if StatusRules.allows_deficit(state) else 0


func _effects_affordable(effects: Array) -> bool:
	if effects.is_empty():
		return true
	# Resolve the whole effect list against an isolated simulation so earlier
	# effects can change the indicator values and modifiers that later branches read.
	var preview := _clone_for_preview()
	for effect: Effect in effects:
		preview.resolver.resolve(effect, preview.state, preview.rng)
	return preview.state.budget >= mini(state.budget, preview.budget_floor())


func _end_turn() -> Array[Event]:
	if state.pending_event != &"":
		return []
	if turns.phase != TurnStateMachine.Phase.MAIN:
		return []
	if not _skip_card_choices and not state.hand.is_empty() and StatusRules.has_rule(state, &"retain_card"):
		state.flags["pending_retain"] = true
		return []
	return _finish_turn()


func _choose_retained_card(params: Dictionary) -> Array[Event]:
	if not state.flags.get("pending_retain", false):
		return []
	var index := int(params.get("hand_index", -1))
	if index < -1 or index >= state.hand.size():
		return []
	var retained: StringName = state.hand[index] if index >= 0 else &""
	if index >= 0:
		state.hand.remove_at(index)
	state.flags.erase("pending_retain")
	return _finish_turn(retained)


func _choose_review_card(params: Dictionary) -> Array[Event]:
	if not state.flags.get("pending_review", false):
		return []
	var index := int(params.get("hand_index", -1))
	if index < -1 or index >= state.hand.size():
		return []
	state.flags.erase("pending_review")
	var events: Array[Event] = []
	if index >= 0:
		state.discard.append(state.hand[index])
		state.hand.remove_at(index)
		events.append_array(_draw(2))
	events.append_array(_schedule_event())
	return events


func _choose_discard_card(params: Dictionary) -> Array[Event]:
	var requests: Array = state.flags.get("pending_discard_draw", [])
	if requests.is_empty():
		return []
	var index := int(params.get("hand_index", -1))
	if index < 0 or index >= state.hand.size():
		return []
	var request: Dictionary = requests.pop_front()
	state.discard.append(state.hand[index])
	state.hand.remove_at(index)
	if requests.is_empty():
		state.flags.erase("pending_discard_draw")
	else:
		state.flags["pending_discard_draw"] = requests
	return _draw(int(request.get("draw_count", 2)))


func _finish_turn(retained: StringName = &"") -> Array[Event]:
	var events: Array[Event] = []
	turns.enter(TurnStateMachine.Phase.TURN_END)
	for card_id in state.hand:
		state.discard.append(card_id)
	state.hand.clear()
	if retained != &"":
		state.hand.append(retained)
	for modifier in StatusRules.active_modifiers(state):
		if modifier.rule == &"save_political":
			modifier.data["saved"] = mini(modifier.amount * modifier.stacks, maxi(0, state.political_capital))
	var settled_growth := float(economy.derived[&"growth"].call(state, economy))
	events.append_array(economy.tick(state, rng))
	events.append(Event.new(Event.Kind.TURN_ENDED, {"turn": state.turn}))
	events = trigger_engine.process(events, state, resolver, rng, _iteration_limit())
	for modifier in StatusRules.active_modifiers(state):
		# A replay can finish a manual chain, but cannot renew itself on a skipped turn.
		if modifier.rule == &"last_card_next_turn" and int(state.flags.get("hand_cards_played_this_turn", 0)) > 0:
			modifier.data["queued_card"] = state.played_cards_this_turn.back()
			modifier.data["queued_turn"] = state.turn + 1
			events.append(StatusRules.mark_triggered(modifier, state))
	events.append_array(_settle_market_worry(settled_growth))
	_settle_supply(events)
	CabinetRules.on_settlement(self, events)
	events.append_array(_advance_modifiers())
	economy.refresh_derived(state)
	events.append_array(_check_end_conditions())
	if state.run_status != GameState.RunStatus.RUNNING:
		return events
	events.append_array(_schedule_turn_end_event())
	if state.pending_event != &"":
		return events
	events.append_array(_continue_after_turn())
	return events


# Supply only cools excess inflation. Settle before projects expire, including
# on the final turn. Advancing or purging a modifier is not a completion.
func _cool_excess(amount: float, events: Array[Event]) -> void:
	var excess := float(state.indicators.get(&"inflation", 0.0)) - 4.0
	if excess > 0.0:
		events.append_array(resolver.resolve(Effect.new(Effect.Kind.ADJUST_INDICATOR, {
			"target": "inflation", "amount": -minf(amount, excess),
		}), state, rng))


func _settle_supply(events: Array[Event]) -> void:
	var completions := 0
	for project in state.modifiers:
		if project.remaining_turns == 1 and resolver.is_project(project, state):
			completions += 1
	for status in StatusRules.active_modifiers(state):
		match status.rule:
			&"completion_budget":
				if completions > 0:
					events.append(StatusRules.mark_triggered(status, state))
					events.append_array(resolver.resolve(Effect.new(Effect.Kind.GAIN_BUDGET, {
						"amount": status.amount * mini(2, completions) * status.stacks,
					}), state, rng))
			&"completion_supply":
				if completions > 0 and state.indicators.inflation > 4:
					events.append(StatusRules.mark_triggered(status, state))
					_cool_excess(0.25 * mini(2, completions), events)
			&"fiscal_reserve":
				if state.budget >= 6 and state.indicators.inflation > 4 and resolver._scale_count(state, "policy_investment_switches") >= 3:
					events.append(StatusRules.mark_triggered(status, state))
					_cool_excess(0.4, events)


func _continue_after_turn() -> Array[Event]:
	# A final-year settlement ends the run before offering any further rewards.
	if state.turn_in_year >= int(rules.get("turns_per_year", 8)) and _scenario.goal != null \
		and _scenario.goal.deadline_years > 0 and state.year >= _scenario.goal.deadline_years:
		return _end_year()
	var events := _offer_turn_reward()
	if not state.pending_rewards.is_empty():
		return events
	if state.turn_in_year >= int(rules.get("turns_per_year", 8)):
		events.append_array(_end_year())
	else:
		events.append_array(_start_turn())
	return events


func _offer_turn_reward() -> Array[Event]:
	if _skip_card_choices or state.turn <= 0 or state.turn % TURN_REWARD_INTERVAL != 0 \
		or int(state.flags.get("turn_reward_offered", -1)) == state.turn:
		return []
	state.flags["turn_reward_offered"] = state.turn
	# Type odds are always 4:1:4, even if a pool is empty or aid storage is full.
	var roll := rng.next_int(9)
	var type := Reward.Type.CARD if roll < 4 else (Reward.Type.CABINET if roll == 4 else Reward.Type.AID)
	var pool := card_reward_pool if type == Reward.Type.CARD else (cabinet_reward_pool if type == Reward.Type.CABINET else aid_reward_pool)
	state.flags["reward_batch"] = int(state.flags.get("reward_batch", 0)) + 1
	var groups: Array[Dictionary] = []
	_add_reward_group(groups, type, pool, 2 if type == Reward.Type.CABINET else 3)
	if groups.is_empty():
		groups.append({"type": type, "options": [], "token": "%d:turn" % int(state.flags["reward_batch"])})
	var group: Dictionary = groups[0]
	group["turn_reward"] = true
	group["title"] = "回合奖励 · %s" % {Reward.Type.CARD: "卡牌", Reward.Type.CABINET: "内阁", Reward.Type.AID: "援助"}[type]
	state.pending_rewards = groups
	return [Event.new(Event.Kind.REWARD_OFFERED, {"groups": groups.duplicate(true)})]


func _update_crisis_modifiers() -> Array[Event]:
	var events: Array[Event] = []
	for modifier in state.modifiers.duplicate():
		if modifier.scope != Modifier.SCOPE_SPECIAL or modifier.rule != &"negative_growth_confidence":
			continue
		var expire_turn := int(modifier.data.get("expire_turn", 0))
		if expire_turn > 0 and state.turn >= expire_turn:
			state.modifiers.erase(modifier)
			events.append(Event.new(Event.Kind.MODIFIER_EXPIRED, {"scope": modifier.scope, "target": modifier.target, "source": modifier.source}))
			continue
		var weaken_turn := int(modifier.data.get("weaken_turn", 0))
		if weaken_turn > 0 and state.turn >= weaken_turn and not modifier.data.get("weakened", false):
			modifier.data["weakened"] = true
			events.append(Event.new(Event.Kind.MODIFIER_APPLIED, {"scope": modifier.scope, "target": modifier.target,
				"op": modifier.op, "source": modifier.source, "weakened": true}))
	return events


func _start_turn_recovery_modifiers() -> Array[Event]:
	var events: Array[Event] = []
	for modifier in StatusRules.active_modifiers(state):
		if modifier.rule == &"confidence_growth_start" and economy.value(state, &"confidence") >= float(modifier.data.get("threshold", 60)):
			events.append(StatusRules.mark_triggered(modifier, state))
			events.append_array(resolver.resolve(Effect.new(Effect.Kind.APPLY_MODIFIER, {
				"scope": "coefficient", "target": "gdp_auto", "value": float(modifier.data.get("growth", 0.3)) * modifier.stacks,
				"duration": 1, "source": String(modifier.source),
			}), state, rng))
	return events


func _activate_market_worry() -> Array[Event]:
	for modifier in StatusRules.active_modifiers(state):
		if modifier.rule != &"growth_confidence_bonus":
			continue
		var first := int(modifier.data.get("worry_start_turn", 9))
		var last := int(modifier.data.get("last_turn", 16))
		if state.turn >= first and state.turn <= last and StatusRules.find_modifier(state, &"market_worry") == null:
			return resolver.resolve(Effect.new(Effect.Kind.APPLY_MODIFIER, {
				"scope": "special", "target": "market_worry", "duration": -1, "stacks": 0,
			}), state, rng)
	return []


func _settle_market_worry(growth: float) -> Array[Event]:
	var events: Array[Event] = []
	for modifier in StatusRules.active_modifiers(state):
		if modifier.rule != &"market_overheating":
			continue
		if state.turn < int(modifier.data.get("first_turn", 9)) or state.turn > int(modifier.data.get("last_turn", 16)):
			continue
		if int(modifier.data.get("recorded_turn", -1)) == state.turn:
			continue
		modifier.data["recorded_turn"] = state.turn
		modifier.data["last_growth"] = growth
		modifier.data["last_confidence"] = economy.value(state, &"confidence")
		var added := int(economy.value(state, &"confidence") >= float(modifier.data.get("confidence_threshold", 90))) \
			+ int(growth >= float(modifier.data.get("growth_threshold", 1.0)) - 0.00000001)
		var maximum := int(modifier.data.get("max_stacks", 12))
		if added > 0 and modifier.stacks < maximum:
			modifier.stacks = mini(maximum, modifier.stacks + added)
			events.append(StatusRules.mark_triggered(modifier, state))
	return events


func card_costs(card_id: StringName) -> Dictionary:
	var card: CardDef = card_db.get(card_id)
	if card == null:
		return {}
	var costs := StatusRules.card_costs(card, state, resolver)
	costs["hand_requirement_met"] = true
	for effect in card.effects:
		if effect.kind == Effect.Kind.CHOOSE_DISCARD_DRAW and state.hand.size() < 2:
			costs["hand_requirement_met"] = false
	return costs


func _play_card(params: Dictionary) -> Array[Event]:
	var events: Array[Event] = []
	var card_id: StringName = params.get("card_id", &"")
	if not state.hand.has(card_id):
		return events
	var card: CardDef = card_db.get(card_id)
	if card == null:
		return events
	var costs := card_costs(card_id)
	if not costs.get("hand_requirement_met", true):
		return events
	var budget_cost := int(costs["budget"])
	var political_cost := int(costs["political"])
	if not can_spend_budget(budget_cost) or (political_cost > 0 and state.political_capital < political_cost):
		return events
	if costs.sources.has(&"first_card_discount"):
		# Compare final costs with the other discounts still in place.
		var without := StatusRules.card_costs(card, state, resolver, true)
		CabinetRules.credit(state, &"cabinet_finn", {
			"budget": without.budget - budget_cost,
			"political_capital": without.political - political_cost,
		})
	var exhausted := state.budget > 0 and budget_cost >= state.budget
	state.budget -= budget_cost
	state.political_capital -= political_cost
	if budget_cost != 0:
		events.append(Event.new(Event.Kind.RESOURCE_CHANGED, {"resource": &"budget", "amount": -budget_cost}))
	if political_cost != 0:
		events.append(Event.new(Event.Kind.RESOURCE_CHANGED, {"resource": &"political_capital", "amount": -political_cost}))
	for id in costs["sources"]:
		var modifier := StatusRules.find_modifier(state, id)
		if modifier != null:
			var discount := StatusRules.mark_triggered(modifier, state)
			discount.params["play_order"] = state.played_cards_this_turn.size() + 1
			events.append(discount)
	events.append_array(_resolve_played_card(card_id, false, null, 0, exhausted))
	return events


func _resolve_played_card(card_id: StringName, automatic: bool = false, trigger: Modifier = null, parent_order: int = 0, exhausted: bool = false) -> Array[Event]:
	var events: Array[Event] = []
	var card: CardDef = card_db.get(card_id)
	if card == null:
		return events
	var active_before := StatusRules.active_modifiers(state)
	state.cards_played_this_turn += 1
	if not automatic:
		state.flags["hand_cards_played_this_turn"] = int(state.flags.get("hand_cards_played_this_turn", 0)) + 1
	state.played_cards_this_turn.append(card_id)
	if automatic:
		var orders: Array = state.flags.get("automatic_play_orders", [])
		orders.append(state.played_cards_this_turn.size())
		state.flags["automatic_play_orders"] = orders
	if card.card_type == &"investment":
		state.investments_played_this_turn += 1
	if card.card_type == &"policy":
		state.flags["policies_played_this_turn"] = int(state.flags.get("policies_played_this_turn", 0)) + 1
	var types: Array = state.flags.get("types_played_this_turn", [])
	if not types.has(card.card_type):
		types.append(card.card_type)
	state.flags["types_played_this_turn"] = types
	if not automatic:
		state.hand.erase(card_id)
	var order := state.played_cards_this_turn.size()
	var played := Event.new(Event.Kind.CARD_PLAYED, {
		"card_id": card_id, "automatic": automatic, "turn": state.turn,
		"play_order": order,
	})
	if trigger != null:
		played.params["parent_order"] = parent_order
		played.params["status"] = trigger.target
		played.params["source_order"] = trigger.source_order(state.turn)
	events.append(played)
	var card_events := _resolve_card_effects(card, active_before)
	events.append_array(card_events)
	if card.requires_flag == &"arc_boom" and card.available_in_chapter(state):
		var projects: Dictionary = state.flags.get("demonstrated_projects", {})
		projects[card.id] = true
		state.flags["demonstrated_projects"] = projects
		if projects.size() >= 2 and not state.flags.has("story_demonstrated"):
			_record_story([&"story_demonstrated"], [], "《潮汐报》总编莫娜致函行政厅，申请把首轮示范项目的承建名录收入联邦改革特刊。")
	if card.card_type == &"policy":
		# Count the actual grant, including free and automatic plays, before status rewards.
		for event in card_events:
			if event.kind == Event.Kind.RESOURCE_CHANGED and event.params["resource"] == &"political_capital" and int(event.params["amount"]) > 0:
				state.flags["political_policies_played_this_turn"] = int(state.flags.get("political_policies_played_this_turn", 0)) + 1
				break
	var lowered_unemployment := _direct_indicator_changed(card_events, &"unemployment", false)
	var raised_confidence := _direct_indicator_changed(card_events, &"confidence", true)
	# Count the resolved card once, before status rewards and separate automatic copies.
	if lowered_unemployment or raised_confidence:
		var relief_orders: Array = state.flags.get("relief_orders", [])
		relief_orders.append(order)
		state.flags["relief_orders"] = relief_orders
	elif not state.flags.has("retraining_order"):
		# A fully clamped direct effect may supply a combo link, never an
		# actual improvement for advisers or other status triggers.
		for status in active_before:
			if status.rule != &"employment_training":
				continue
			for change in card_events:
				if change.kind == Event.Kind.INDICATOR_CHANGED and change.params.has("requested_delta") and is_zero_approx(change.params.delta):
					state.flags["retraining_order"] = order
					events.append(StatusRules.mark_triggered(status, state))
					_cool_excess(0.4, events)
					break
	if card.once_per_run:
		state.flags["enacted:" + String(card_id)] = true
		_remove_all_copies(card_id)
	elif not automatic:
		state.discard.append(card_id)
		state.played_discard_counts[card_id] = int(state.played_discard_counts.get(card_id, 0)) + 1
	var repeats: Array[Modifier] = []
	for modifier in active_before:
		match modifier.rule:
			&"next_investment_discount", &"next_investment_political_discount":
				if card.card_type == &"investment":
					modifier.stacks = 0
					if int(modifier.data.get("triggered_turn", -1)) != state.turn:
						events.append(StatusRules.mark_triggered(modifier, state))
			&"repeat_next_card":
				if not automatic and modifier.stacks > 0:
					repeats.append(modifier)
					modifier.stacks -= 1
			&"repeat_next_investment":
				if not automatic and card.card_type == &"investment" and modifier.stacks > 0:
					repeats.append(modifier)
					modifier.stacks -= 1
			&"third_card_draw":
				if state.cards_played_this_turn == 3:
					events.append_array(_trigger_draw_modifier(modifier, modifier.amount * modifier.stacks))
			&"investment_draw":
				if card.card_type == &"investment":
					var progress := int(modifier.data.get("progress", 0)) + 1
					if progress >= modifier.amount:
						progress -= modifier.amount
						events.append_array(_trigger_draw_modifier(modifier, modifier.stacks))
					modifier.data["progress"] = progress
			&"all_types_refund":
				if types.has(&"investment") and types.has(&"policy") and int(modifier.data.get("triggered_turn", -1)) != state.turn:
					events.append(StatusRules.mark_triggered(modifier, state))
					events.append_array(resolver.resolve(Effect.new(Effect.Kind.GAIN_POLITICAL_CAPITAL, {"amount": modifier.amount * modifier.stacks}), state, rng))
			&"next_turn_replay":
				# Only the first hand play is recorded; automatic plays never queue themselves.
				if not automatic and int(state.flags.get("hand_cards_played_this_turn", 0)) == 1:
					modifier.data["queued_card"] = card_id
					modifier.data["queued_turn"] = state.turn + 1
					events.append(StatusRules.mark_triggered(modifier, state))
			&"third_card_budget":
				if state.cards_played_this_turn == 3:
					events.append(StatusRules.mark_triggered(modifier, state))
					events.append_array(resolver.resolve(Effect.new(Effect.Kind.GAIN_BUDGET, {"amount": modifier.amount * modifier.stacks}), state, rng))
			&"first_job_confidence":
				if lowered_unemployment and int(modifier.data.get("triggered_turn", -1)) != state.turn:
					events.append(StatusRules.mark_triggered(modifier, state))
					events.append_array(resolver.resolve(Effect.new(Effect.Kind.ADJUST_INDICATOR, {"target": "confidence", "amount": modifier.amount * modifier.stacks}), state, rng))
			&"first_confidence_employment":
				if raised_confidence and int(modifier.data.get("triggered_turn", -1)) != state.turn:
					events.append(StatusRules.mark_triggered(modifier, state))
					events.append_array(resolver.resolve(Effect.new(Effect.Kind.ADJUST_INDICATOR, {"target": "unemployment", "amount": -float(modifier.data.get("reduction", 0.5)) * modifier.stacks}), state, rng))
	var cabinet_repeats := CabinetRules.on_play(self, card, card_events, automatic, exhausted, lowered_unemployment, raised_confidence, events)
	for event in events:
		if event.kind == Event.Kind.STATUS_TRIGGERED:
			event.params["play_order"] = order
	for repeat_source in repeats:
		events.append_array(_resolve_played_card(card_id, true, repeat_source, order))
	for id in cabinet_repeats:
		var replay := _resolve_played_card(card_id, true)
		replay[0].params["parent_order"] = order
		replay[0].params["cabinet_id"] = id
		CabinetRules.credit(state, id, {"replay": 1})
		events.append_array(replay)
	for modifier in state.modifiers.duplicate():
		if modifier.is_expired():
			state.modifiers.erase(modifier)
	return events


func _trigger_draw_modifier(modifier: Modifier, count: int) -> Array[Event]:
	var events: Array[Event] = [StatusRules.mark_triggered(modifier, state)]
	events.append_array(_draw(count))
	return events


func _resolve_card_effects(card: CardDef, active_before: Array[Modifier]) -> Array[Event]:
	var events: Array[Event] = []
	var previous := state.modifiers.duplicate()
	for effect in card.effects:
		events.append_array(resolver.resolve(effect, state, rng))
	# A source name alone cannot distinguish duplicate cards or last turn's grants.
	var new_growth: Array[Modifier] = []
	for modifier in state.modifiers:
		if not previous.has(modifier):
			modifier.granted_turn = state.turn
			modifier.granted_order = state.played_cards_this_turn.size()
			if card.is_project and resolver.is_limited_growth(modifier, state):
				modifier.data["project"] = true
				new_growth.append(modifier)
	# Only newly granted growth consumes the extension, including budget conversion.
	if not new_growth.is_empty():
		for status in active_before:
			if status.rule == &"first_growth_extension" and int(status.data.get("triggered_turn", -1)) != state.turn:
				for growth in new_growth:
					growth.remaining_turns += status.amount * status.stacks
				events.append(StatusRules.mark_triggered(status, state))
	return events


func _direct_indicator_changed(events: Array[Event], target: StringName, positive: bool) -> bool:
	for event in events:
		if event.kind == Event.Kind.INDICATOR_CHANGED and StringName(event.params.get("indicator", "")) == target:
			var delta := float(event.params.get("delta", 0))
			if (positive and delta > 0) or (not positive and delta < 0):
				return true
	return false


func _remove_all_copies(card_id: StringName) -> void:
	while state.hand.has(card_id):
		state.hand.erase(card_id)
	while state.deck.has(card_id):
		state.deck.erase(card_id)
	while state.discard.has(card_id):
		state.discard.erase(card_id)


func _use_aid(params: Dictionary) -> Array[Event]:
	var events: Array[Event] = []
	var aid_id: StringName = params.get("aid_id", &"")
	for index in range(state.aids.size()):
		var entry: Dictionary = state.aids[index]
		var definition: AidDef = entry["def"]
		if definition.id != aid_id or int(entry["uses"]) <= 0:
			continue
		for effect in definition.effects:
			events.append_array(resolver.resolve(effect, state, rng))
		state.aids.remove_at(index)
		events.append(Event.new(Event.Kind.AID_USED, {"aid": aid_id}))
		CabinetRules.on_aid(self, events)
		for modifier in StatusRules.active_modifiers(state):
			if modifier.rule == &"aid_card_repeat" and int(modifier.data.get("used_turn", -1)) != state.turn:
				modifier.data["used_turn"] = state.turn
				events.append_array(resolver.resolve(Effect.new(Effect.Kind.APPLY_MODIFIER, {
					"scope": "special", "target": "replay", "stacks": modifier.stacks, "duration": 1, "source": String(modifier.source),
				}), state, rng))
		break
	return events


func _end_year() -> Array[Event]:
	var events: Array[Event] = []
	events.append(Event.new(Event.Kind.YEAR_ENDED, {"year": state.year}))
	events = trigger_engine.process(events, state, resolver, rng, _iteration_limit())
	economy.refresh_derived(state)
	events.append_array(_check_end_conditions())
	if state.run_status != GameState.RunStatus.RUNNING:
		return events
	var deadline := _scenario.goal.deadline_years if _scenario.goal != null else 0
	if deadline > 0 and state.year >= deadline:
		state.run_status = GameState.RunStatus.LOST
		state.flags["loss_reason"] = "deadline"
		events.append(Event.new(Event.Kind.RUN_LOST, {"reason": "deadline"}))
		return events
	events.append_array(_offer_rewards_or_finish())
	return events


func _grant_turn_resources(events: Array[Event]) -> void:
	var previous := state.political_capital
	state.political_capital = political_capital_per_turn()
	for modifier in StatusRules.active_modifiers(state):
		if modifier.rule == &"save_political":
			state.political_capital += int(modifier.data.get("saved", 0))
			modifier.data.erase("saved")
	var changes: Array[Event] = [Event.new(Event.Kind.RESOURCE_CHANGED, {"resource": &"political_capital", "amount": state.political_capital - previous})]
	events.append_array(trigger_engine.process(changes, state, resolver, rng, _iteration_limit()))


func political_capital_per_turn() -> int:
	return maxi(0, int(rules.get("political_capital_per_turn", 0)) + int(economy.value(state, &"political_capital_gain")))


func fiscal_value(target: StringName, base: float) -> float:
	return modified_value(Modifier.SCOPE_FISCAL, target, base)


func modified_value(scope: StringName, target: StringName, base: float) -> float:
	return Modifier.apply_all(state.modifiers, scope, target, base, state.turn)


func annual_income() -> int:
	return maxi(0, int(floor(fiscal_value(&"annual_income", state.base_annual_income))))


func budget_retention() -> float:
	return clampf(fiscal_value(&"budget_retention", state.base_budget_retention), 0.0, 1.0)


func _grant_year_resources() -> Array[Event]:
	var events: Array[Event] = []
	var previous_budget := state.budget
	var carried_budget := state.budget if state.budget < 0 else int(floor(state.budget * budget_retention()))
	var income := annual_income()
	state.budget = carried_budget + income
	if _has_cabinet(&"arcadia_cab_treasury"):
		var treasury: CabinetDef = cabinet_db[&"arcadia_cab_treasury"]
		var others := state.modifiers.filter(func(m: Modifier): return m.source != treasury.display_name)
		var without := Modifier.apply_all(others, Modifier.SCOPE_FISCAL, &"annual_income", state.base_annual_income, state.turn)
		CabinetRules.credit(state, treasury.id, {"budget": income - maxi(0, floori(without))})
	events.append(Event.new(Event.Kind.RESOURCE_CHANGED, {"resource": &"budget", "amount": state.budget - previous_budget}))
	# Fiscal duration counts income payments, never turns.
	for modifier in state.modifiers.duplicate():
		if modifier.scope == Modifier.SCOPE_FISCAL:
			modifier.advance_turn()
			if modifier.is_expired():
				state.modifiers.erase(modifier)
				events.append(Event.new(Event.Kind.MODIFIER_EXPIRED, {"target": modifier.target, "scope": modifier.scope, "source": modifier.source}))
	return events


func _offer_rewards_or_finish() -> Array[Event]:
	var events: Array[Event] = []
	state.pending_rewards = _build_year_end_rewards()
	if state.pending_rewards.is_empty():
		events.append_array(_finish_year_setup())
		return events
	events.append(Event.new(Event.Kind.REWARD_OFFERED, {"groups": state.pending_rewards.duplicate(true)}))
	return events


func _finish_year_setup() -> Array[Event]:
	var events: Array[Event] = []
	if state.flags.get("opening_setup", false):
		state.flags.erase("opening_setup")
		events.append_array(_grant_year_resources())
		events = trigger_engine.process(events, state, resolver, rng, _iteration_limit())
		events.append_array(_start_turn(true, events.size()))
		return events
	events.append_array(_advance_year())
	return events


func _choose_reward(params: Dictionary) -> Array[Event]:
	var events: Array[Event] = []
	if state.pending_rewards.is_empty():
		return events
	for group in state.pending_rewards:
		if group.get("removal_pending", false):
			return events
	var picks: Array = params.get("picks", [])
	if state.pending_rewards[0].has("event") or state.pending_rewards[0].get("turn_reward", false):
		return _claim_reward({"group_index": 0, "option_index": int(picks[0]) if not picks.is_empty() else -1})
	for group_index in range(state.pending_rewards.size()):
		var group: Dictionary = state.pending_rewards[group_index]
		var options: Array = group.get("options", [])
		var pick := int(picks[group_index]) if group_index < picks.size() else -1
		if pick < 0 or pick >= options.size():
			continue
		events.append_array(_grant_reward(options[pick]))
	state.pending_rewards.clear()
	events.append(Event.new(Event.Kind.REWARD_CHOSEN, {"picks": picks}))
	events = trigger_engine.process(events, state, resolver, rng, _iteration_limit())
	economy.refresh_derived(state)
	events.append_array(_finish_year_setup())
	return events


func _claim_reward(params: Dictionary) -> Array[Event]:
	var events: Array[Event] = []
	for pending in state.pending_rewards:
		if pending.get("removal_pending", false):
			return events
	var group_index := int(params.get("group_index", -1))
	if group_index < 0 or group_index >= state.pending_rewards.size():
		return events
	var token := str(params.get("token", ""))
	if token != "" and token != str(state.pending_rewards[group_index].get("token", "")):
		return events
	var group: Dictionary = state.pending_rewards[group_index]
	var options: Array = group.get("options", [])
	var option_index := int(params.get("option_index", -1))
	if option_index < -1 or option_index >= options.size():
		return events
	if option_index == -1 and not group.get("turn_reward", false) \
		and int(group.get("type", -1)) == Reward.Type.CARD and not removable_cards().is_empty():
		group["removal_pending"] = true
		return events
	if option_index >= 0:
		var reward: Reward = options[option_index]
		if not reward_option_available(group, reward):
			return events
		events.append_array(_grant_reward(reward, StringName(group.get("destination", "deck")), group.has("event")))
	return _finish_reward_group(group_index, option_index, events)


func removable_cards() -> Array[StringName]:
	var result: Array[StringName] = []
	for pile in [state.deck, state.hand, state.discard]:
		for id in pile:
			if card_db.has(id):
				result.append(id)
	return result


func _choose_removed_card(params: Dictionary) -> Array[Event]:
	var group_index := int(params.get("group_index", -1))
	if group_index < 0 or group_index >= state.pending_rewards.size():
		return []
	var group: Dictionary = state.pending_rewards[group_index]
	if group.get("turn_reward", false) or not group.get("removal_pending", false) or str(params.get("token", "")) != str(group.get("token", "")):
		return []
	var id := StringName(params.get("card_id", ""))
	var events: Array[Event] = []
	if id != &"":
		if not removable_cards().has(id):
			return []
		for pile in [state.deck, state.hand, state.discard]:
			if pile.has(id):
				pile.erase(id)
				break
		events.append(Event.new(Event.Kind.CARD_REMOVED, {"card_id": id}))
	return _finish_reward_group(group_index, -1, events)


func _finish_reward_group(group_index: int, option_index: int, prior_events: Array[Event]) -> Array[Event]:
	var events: Array[Event] = prior_events.duplicate()
	var group: Dictionary = state.pending_rewards[group_index]
	state.pending_rewards.remove_at(group_index)
	events.append(Event.new(Event.Kind.REWARD_CHOSEN, {"group_index": group_index, "option_index": option_index}))
	events = trigger_engine.process(events, state, resolver, rng, _iteration_limit())
	economy.refresh_derived(state)
	events.append_array(_check_end_conditions(false))
	if state.pending_rewards.is_empty() and state.run_status == GameState.RunStatus.RUNNING:
		if group.get("turn_reward", false):
			events.append_array(_continue_after_turn())
		elif group.has("event"):
			if group.get("resume_after_turn", false):
				events.append_array(_continue_after_turn())
			else:
				turns.enter(TurnStateMachine.Phase.MAIN)
		else:
			events.append_array(_finish_year_setup())
	return events


func _advance_year() -> Array[Event]:
	var events: Array[Event] = []
	state.turn_in_year = 0
	state.year += 1
	events.append_array(_grant_year_resources())
	events = trigger_engine.process(events, state, resolver, rng, _iteration_limit())
	events.append_array(_start_turn(true, events.size()))
	return events


func _grant_reward(reward: Reward, destination: StringName = &"deck", event_reward: bool = false) -> Array[Event]:
	var events: Array[Event] = []
	var available := _event_card_available(reward.id) if event_reward and reward.type == Reward.Type.CARD else _reward_available(reward.type, reward.id)
	if not available:
		return events
	match reward.type:
		Reward.Type.CARD:
			if destination == &"hand":
				state.hand.append(reward.id)
			else:
				state.deck.append(reward.id)
			events.append(Event.new(Event.Kind.CARD_GAINED, {"card_id": reward.id}))
		Reward.Type.CABINET:
			events.append_array(_appoint_cabinet(reward.id))
		Reward.Type.AID:
			events.append_array(_gain_aid(reward.id))
	return events


func _appoint_cabinet(cabinet_id: StringName) -> Array[Event]:
	var events: Array[Event] = []
	if not cabinet_db.has(cabinet_id):
		return events
	for cabinet in state.cabinets:
		if cabinet.id == cabinet_id:
			return events
	var definition: CabinetDef = cabinet_db[cabinet_id]
	state.cabinets.append(definition)
	state.cabinet_stats[cabinet_id] = {"count": 0, "turn": -1, "totals": {}}
	events.append(Event.new(Event.Kind.CABINET_APPOINTED, {"cabinet": cabinet_id}))
	var appointment: Array[Event] = []
	for effect in definition.modifiers:
		appointment.append_array(resolver.resolve(effect, state, rng))
	CabinetRules.credit_events(state, cabinet_id, appointment)
	events.append_array(appointment)
	for index in definition.triggers.size():
		var trigger: Trigger = definition.triggers[index]
		events.append_array(resolver.resolve(Effect.new(Effect.Kind.APPLY_MODIFIER, {
			"scope": "special", "target": "%s_trigger_%d" % [definition.id, index], "rule": "event_effects",
			"duration": -1, "source": definition.display_name,
			"data": {"on_kind": trigger.on_kind, "effects": trigger.effects, "cabinet_id": cabinet_id},
		}), state, rng))
	var legendary_count := 0
	for cabinet in state.cabinets:
		if cabinet.rarity == &"legendary":
			legendary_count += 1
	if legendary_count >= 2 and card_db.has(&"special_national_strategy"):
		events.append_array(resolver.resolve(Effect.new(Effect.Kind.GAIN_CARD, {
			"card": "special_national_strategy",
		}), state, rng))
	return events


func aid_capacity() -> int:
	return maxi(0, int(rules.get("aid_capacity", 3)))


func aid_count() -> int:
	return state.aids.size()


func aid_gain_amount(aid_id: StringName) -> int:
	var definition: AidDef = aid_db.get(aid_id)
	if definition == null:
		return 0
	return mini(maxi(0, definition.uses), maxi(0, aid_capacity() - aid_count()))


func _gain_aid(aid_id: StringName) -> Array[Event]:
	var events: Array[Event] = []
	if not aid_db.has(aid_id):
		return events
	var definition: AidDef = aid_db[aid_id]
	var amount := aid_gain_amount(aid_id)
	if amount <= 0:
		return events
	# Grant separate single-use items, including duplicates of the same type.
	for i in amount:
		state.aids.append({"def": definition, "uses": 1})
	events.append(Event.new(Event.Kind.AID_GAINED, {"aid": aid_id, "amount": amount}))
	return events


func current_goal() -> GoalDef:
	if _chapter_goal != null:
		return _chapter_goal
	return _scenario.goal if _scenario != null else null


func _review_recovery(goal: GoalDef) -> Event:
	var passed := goal.is_achieved(state, economy) and not state.flags.has("arc_intervention")
	var branch := "arc_boom" if passed else "arc_reform"
	var gdp := economy.value(state, &"gdp")
	# Resolve the former five-year ending before setting the new chapter flags.
	if passed:
		for ending in _scenario.endings:
			if ending.matches(state, economy, true):
				state.flags["review_ending"] = ending.id
				break
	state.flags[branch] = true
	state.flags["review_gdp"] = gdp
	_chapter_goal = goal.continuation(branch, gdp)
	var line := "复苏评审通过，取得腾飞授权。" if passed else ("临时托管期满，议会按约授予两年改革任期。" if state.flags.has("arc_intervention") else "复苏评审未通过，议会授予两年改革任期。")
	_record_story([], [], "议长在复苏评估报告末页加盖国印，正式颁发两年腾飞授权。" if passed else "劳工与各州联合请愿书送抵议席，内阁最终以一票之差惊险留任。")
	return Event.new(Event.Kind.CUSTOM, {"chapter": line})


func _intervene(review: Dictionary) -> Array[Event]:
	# A single caretaker mandate after choosing a route. Only restore distressed
	# indicators; cards, fiscal liabilities and the player's decisions carry over.
	state.flags["arc_intervention"] = true
	var line := "议会启动临时托管，保留原内阁与财政状态。第五年末评审后转入改革，再次触及危机线将下台。"
	_record_story([], [], "议会派来的托管员在内阁长桌旁加了一把椅子。旧账簿一册也没撤走。")
	var events: Array[Event] = [Event.new(Event.Kind.CUSTOM, {"chapter": line})]
	for key in review.intervention:
		var limits: Array = review.intervention[key]
		var value := economy.value(state, StringName(key))
		var delta := clampf(value, limits[0], limits[1]) - value
		if not is_zero_approx(delta):
			events.append_array(resolver.resolve(Effect.new(Effect.Kind.ADJUST_INDICATOR, {
				"target": key, "amount": delta,
			}), state, rng))
	economy.refresh_derived(state)
	return events


func _check_end_conditions(allow_win: bool = true) -> Array[Event]:
	var events: Array[Event] = []
	if state.run_status != GameState.RunStatus.RUNNING or _scenario == null or _scenario.goal == null:
		return events
	var goal := current_goal()
	if goal.is_failed(state, economy) and goal.review.has("intervention") and state.flags.has("recovery_route") and not state.flags.has("arc_intervention"):
		events.append_array(_intervene(goal.review))
	if goal.is_failed(state, economy):
		state.run_status = GameState.RunStatus.LOST
		state.flags["loss_reason"] = "loss_condition"
		events.append(Event.new(Event.Kind.RUN_LOST, {"reason": "loss_condition"}))
		return events
	if not allow_win:
		return events
	if not goal.review.is_empty():
		if state.turn >= int(goal.review.turn):
			events.append(_review_recovery(goal))
		return events
	if goal.after_turn > 0 and state.turn <= goal.after_turn:
		return events
	if goal.is_achieved(state, economy):
		state.run_status = GameState.RunStatus.WON
		events.append(Event.new(Event.Kind.RUN_WON, {"reason": "goal_achieved"}))
	return events


func resolve_ending() -> EndingDef:
	if _scenario == null or state.run_status == GameState.RunStatus.RUNNING:
		return null
	var won := state.run_status == GameState.RunStatus.WON
	for ending in _scenario.endings:
		if ending.matches(state, economy, won):
			return ending
	return null


func _allowed_groups(type: String) -> Array:
	if _scenario == null:
		return []
	if _scenario.groups.has(type):
		return _scenario.groups[type]
	return _scenario.groups.get("*", [])


func _member_allowed(type: String, id: StringName) -> bool:
	var allowed: Array = _allowed_groups(type)
	if allowed.is_empty():
		return true
	var type_name := StringName(type)
	for group_id in allowed:
		if not group_db.has(group_id):
			continue
		var group: GroupDef = group_db[group_id]
		if group.type == type_name and group.contains(id):
			return true
	return false


func _build_year_end_rewards() -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	state.flags["reward_batch"] = int(state.flags.get("reward_batch", 0)) + 1
	var option_count := int(rules.get("reward_option_count", 0))
	if option_count <= 0:
		return groups
	var card_groups := maxi(1, int(rules.get("card_reward_groups", 1)))
	for i in card_groups:
		_add_reward_group(groups, Reward.Type.CARD, card_reward_pool, option_count)
	_add_reward_group(groups, Reward.Type.CABINET, cabinet_reward_pool, 2)
	_add_reward_group(groups, Reward.Type.AID, aid_reward_pool, option_count)
	return groups


func _add_reward_group(groups: Array[Dictionary], type: int, pool: Array[StringName], count: int) -> void:
	var available: Array[StringName] = []
	for id in pool:
		if _reward_available(type, id):
			if type == Reward.Type.CARD and card_db[id].once_per_run:
				var already_offered := false
				for group in groups:
					for option: Reward in group["options"]:
						if option.type == type and option.id == id:
							already_offered = true
				if already_offered:
					continue
			available.append(id)
	if available.is_empty():
		return
	var options: Array = []
	var candidates := available.duplicate()
	while options.size() < count and not candidates.is_empty():
		var id: StringName = _pick_rarity_reward(candidates, cabinet_db if type == Reward.Type.CABINET else card_db) if type in [Reward.Type.CARD, Reward.Type.CABINET] else rng.pick(candidates)
		if id == &"":
			break
		candidates.erase(id)
		options.append(Reward.new(type, id, _reward_label(type, id)))
	if not options.is_empty():
		groups.append({"type": type, "options": options, "token": "%d:%d" % [int(state.flags.get("reward_batch", 0)), groups.size()]})


func base_rarity_weight(rarity: StringName) -> float:
	var defaults := {"common": 5.0, "rare": 2.0, "legendary": 1.0}
	return float(rules.get("card_rarity_weights", {}).get(String(rarity), defaults.get(String(rarity), 0.0)))


func rarity_weight(rarity: StringName) -> float:
	if not CardDef.REWARD_RARITIES.has(rarity):
		return 0.0
	return maxf(0.0, modified_value(Modifier.SCOPE_REWARD, rarity, base_rarity_weight(rarity)))


func _pick_reward_card(candidates: Array) -> StringName:
	return _pick_rarity_reward(candidates, card_db)


# Only affect the draw inside a tier. The early partner remains relevant
# even when the player chooses a different recovery route.
func _combo_weight(id: StringName) -> int:
	var route := String(state.flags.get("recovery_route", ""))
	if route.is_empty() or not String(id).begins_with("combo_"):
		return 1
	var family := String(id).get_slice("_", 1)
	if family == route:
		return 3
	return 2 if state.flags.get("story_partner_" + family, false) else 1


func _pick_rarity_reward(candidates: Array, definitions: Dictionary) -> StringName:
	# Cards and cabinets share the exact same effective rarity weights.
	# Empty/zero-weight tiers are excluded; card counts never skew tier odds.
	var buckets := {}
	var total := 0.0
	for rarity in CardDef.REWARD_RARITIES:
		var cards: Array[StringName] = []
		for id in candidates:
			if definitions.has(id) and definitions[id].rarity == rarity:
				var weight := _combo_weight(id) if definitions[id] is CardDef else 1
				for ticket in weight:
					cards.append(id)
		if not cards.is_empty() and rarity_weight(rarity) > 0.0:
			buckets[rarity] = cards
			total += rarity_weight(rarity)
	if total <= 0.0:
		return &""
	var roll := rng.next_float() * total
	for rarity in buckets:
		roll -= rarity_weight(rarity)
		if roll < 0.0:
			return rng.pick(buckets[rarity])
	return rng.pick(buckets.values().back())


func _reward_turn() -> int:
	if state.flags.get("opening_setup", false):
		return 1
	if turns.phase == TurnStateMachine.Phase.TURN_END and state.turn_in_year >= int(rules.get("turns_per_year", 8)):
		return state.turn + 1
	return state.turn


func _reward_available(type: int, id: StringName) -> bool:
	match type:
		Reward.Type.CARD:
			if card_db.has(id) and _reward_turn() < card_db[id].reward_min_turn:
				return false
			if card_db.has(id) and card_db[id].once_per_run and state.owns_or_enacted(id):
				return false
			return card_db.has(id) and CardDef.REWARD_RARITIES.has(card_db[id].rarity) and _member_allowed("cards", id)
		Reward.Type.CABINET:
			for cabinet in state.cabinets:
				if cabinet.id == id:
					return false
			return cabinet_db.has(id) and CardDef.REWARD_RARITIES.has(cabinet_db[id].rarity) and _member_allowed("cabinets", id)
		Reward.Type.AID:
			return aid_gain_amount(id) > 0 and _member_allowed("aids", id)
	return false


func _reward_label(type: int, id: StringName) -> String:
	match type:
		Reward.Type.CARD:
			var card: CardDef = card_db[id]
			return card.display_name if card.display_name != "" else String(id)
		Reward.Type.CABINET:
			var cabinet: CabinetDef = cabinet_db[id]
			return cabinet.display_name if cabinet.display_name != "" else String(id)
		Reward.Type.AID:
			var aid: AidDef = aid_db[id]
			return aid.display_name if aid.display_name != "" else String(id)
	return String(id)


func _draw(count: int) -> Array[Event]:
	return EffectResolver.draw_cards(state, rng, count)


func _advance_modifiers() -> Array[Event]:
	var events: Array[Event] = []
	var kept: Array[Modifier] = []
	for modifier in state.modifiers:
		if modifier.scope != Modifier.SCOPE_FISCAL and modifier.is_active(state.turn):
			modifier.advance_turn()
		if modifier.is_expired():
			events.append(Event.new(Event.Kind.MODIFIER_EXPIRED, {
				"target": modifier.target,
				"scope": modifier.scope,
				"source": modifier.source,
			}))
		else:
			kept.append(modifier)
	state.modifiers = kept
	return events


func _iteration_limit() -> int:
	return int(rules.get("trigger_iteration_limit", 0))
