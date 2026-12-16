extends SceneTree
## Deterministic hands for capped bursts, attribution and discard accounting.

var controller: GameController
var sim: Simulation
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		errors += 1
		push_error(message)


func _prepare() -> void:
	sim.start_run(&"example_country")
	sim.apply_command(Command.choose_reward([]))
	sim.state.hand.clear()
	sim.state.deck.clear()
	sim.state.discard.clear()
	sim.state.budget = 50
	sim.state.political_capital = 12


func _play(id: StringName) -> Array[Event]:
	sim.state.hand.append(id)
	var events := sim.apply_command(Command.play_card(id))
	_check(not events.is_empty(), "Failed to play %s" % id)
	return events


func _payouts(events: Array[Event], expected: float, sources: Array, copies: int = 1) -> void:
	var hits := 0
	for event in events:
		if event.kind == Event.Kind.INDICATOR_CHANGED and event.params.indicator == &"gdp":
			hits += 1
			_check(is_equal_approx(event.params.delta, expected), "Flat GDP payout must match the cap")
			_check(event.params.get("source_orders", []) == sources, "Only contributing plays should light up")
	_check(hits == copies, "Unexpected number of GDP settlements")


func _construction() -> void:
	_prepare()
	for i in 5:
		_play(&"combo_construction_yard")
	var project: Modifier = sim.state.modifiers.back()
	for i in 3:
		_play(&"investment_project_extension")
	_check(project.remaining_turns == 5, "Each project can be renewed for at most two extra turns")
	sim.apply_command(Command.end_turn())
	_check(sim.resolver._scale_count(sim.state, "active_growth_mods") == 5, "Five construction projects persist across turns")
	_play(&"combo_construction_cranes")
	var budget := sim.state.budget
	var gdp := float(sim.state.indicators.gdp)
	var inflation := float(sim.state.indicators.inflation)
	_payouts(_play(&"combo_construction_launch"), 8, [0, 0, 0, 0], 2)
	_check(sim.state.budget == budget - 3 and is_equal_approx(sim.state.indicators.gdp, gdp + 16), "One payment, two launches")
	_check(is_equal_approx(sim.state.indicators.inflation, inflation + 1.2), "Both copies also pay the inflation cost")


func _employment() -> void:
	_prepare()
	_play(&"combo_construction_cranes")
	_play(&"combo_employment_canteen")
	_check(sim.state.flags.relief_orders == [2, 3], "Each play counts once even when both indicators change")
	_play(&"combo_employment_night_shift")
	_play(&"combo_employment_canteen")
	_payouts(_play(&"combo_employment_payday"), 9, [2, 3, 4])
	sim.apply_command(Command.end_turn())
	_check(sim.state.flags.relief_orders.is_empty(), "A new turn starts with no relief plays")
	sim.state.indicators[&"confidence"] = 100.0
	sim.state.indicators[&"unemployment"] = 0.5
	_play(&"combo_employment_canteen")
	_check(sim.state.flags.relief_orders.is_empty(), "Clamped changes cannot fuel a payout")
	_prepare()
	_play(&"route_employment_national_jobs")
	_check(is_equal_approx(sim.state.modifiers.back().value, 0.55), "The job program cannot count its own first effect")


func _fiscal() -> void:
	_prepare()
	_play(&"combo_employment_night_shift")
	_play(&"combo_fiscal_manifest")
	_play(&"investment_inventory_restock")
	_play(&"combo_fiscal_telegraph")
	var id := &"combo_fiscal_clearing"
	sim.state.hand.append(id)
	var forecast := sim.forecast_after_card(id)
	_check(is_equal_approx(forecast.immediate.indicators.gdp, 110.0), "The preview counts the pending investment")
	_check(sim.state.indicators.gdp == 100 and sim.state.played_cards_this_turn.size() == 4, "Preview must leave live state intact")
	_payouts(sim.apply_command(Command.play_card(id)), 10, [1, 2, 3, 4])
	_play(&"combo_fiscal_manifest")
	_payouts(_play(id), 10, [1, 2, 3, 4])
	_prepare()
	_play(&"starter_small_business")
	_play(&"combo_fiscal_manifest")
	_play(&"starter_efficiency")
	_payouts(_play(id), 2.5, [1])


func _route(index: int) -> void:
	_prepare()
	sim.state.pending_event = &"arcadia_ev_recovery_direction"
	# Use the real event effects on a controlled hand, without chapter gates.
	var choice := (sim.event_db[sim.state.pending_event] as EconomyEventDef).choices[index]
	sim.state.pending_event = &""
	sim.state.flags["recovery_route"] = choice.recovery_route
	for effect in choice.effects:
		sim.resolver.resolve(effect, sim.state, sim.rng)
	sim.state.indicators.inflation = 8.0


func _supply() -> void:
	_route(0)
	_play(&"route_construction_repayment_law")
	var law := StatusRules.find_modifier(sim.state, &"construction_repayment")
	_check(not law.is_active(sim.state.turn), "Contracts activate on the next turn")
	sim.apply_command(Command.end_turn())
	for i in 3:
		_play(&"combo_construction_yard")
		sim.state.modifiers.back().remaining_turns = 1
	var budget := sim.state.budget
	var forecast := sim.forecast_next_turn()
	_check(sim.state.budget == budget, "Forecast cannot claim live completion proceeds")
	var control := sim.state.snapshot()
	sim.economy.tick(control, sim.rng.snapshot())
	sim.apply_command(Command.end_turn())
	_check(sim.state.budget == budget + 4 and forecast.budget == sim.state.budget, "Only two natural completions pay out")
	_check(is_equal_approx(sim.state.indicators.inflation, control.indicators.inflation - 0.5), "Construction cools twice after growth")
	_route(1)
	sim.state.indicators.confidence = 100.0
	sim.state.indicators.unemployment = 0.5
	_play(&"combo_construction_cranes")
	_play(&"combo_employment_canteen")
	_check(sim.state.flags.relief_orders.is_empty() and sim.resolver._scale_count(sim.state, "relief_plays") == 1, "One training link, no actual relief from automatic copies")
	_check(is_equal_approx(sim.state.indicators.inflation, 7.6), "Training cools once")
	sim.state.indicators.confidence = 93.0
	_play(&"combo_employment_canteen")
	_payouts(_play(&"combo_employment_payday"), 6, [2, 4])
	sim.apply_command(Command.end_turn())
	_check(sim.resolver._scale_count(sim.state, "relief_plays") == 0, "Training resets at turn start")
	_route(2)
	for id in [&"starter_small_business", &"combo_fiscal_manifest", &"starter_training", &"policy_procedural_motion"]:
		_play(id)
	var events: Array[Event] = []
	sim.state.budget = 5
	sim._settle_supply(events)
	_check(events.is_empty(), "Insufficient fiscal reserve")
	sim.state.budget = 6
	sim.state.indicators.inflation = 4.1
	sim._settle_supply(events)
	_check(sim.state.budget == 6 and is_equal_approx(sim.state.indicators.inflation, 4.0), "Reserve doesn't consume budget or cool below four")


func _boom(index: int) -> void:
	_route(index)
	sim.state.turn = 44
	sim.state.flags.arc_boom = true
	sim.state.deck.clear()
	for i in 12:
		sim.state.deck.append(&"starter_training")


func _hybrids() -> void:
	_boom(0)
	_play(&"starter_infrastructure")
	var budget := sim.state.budget
	_play(&"combo_fiscal_drydock")
	_check(sim.state.budget == budget - 2, "A drydock cannot count itself for the refund")
	budget = sim.state.budget
	_play(&"combo_fiscal_drydock")
	_check(sim.state.budget == budget, "Two earlier projects fund the next drydock")
	_play(&"investment_local_procurement")
	_check(sim.state.budget == budget + 1 and sim.state.flags.relief_orders == [4], "Construction funds local employment")
	_play(&"combo_employment_canteen")
	budget = sim.state.budget
	_play(&"policy_stimulus_multiplier")
	_check(sim.state.budget == budget + 1, "Two relief plays unlock the multiplier rebate")
	_play(&"after_construction_boom_substation")
	_check(is_equal_approx(sim.state.modifiers.back().value, 1.5), "Substation uses both switches, including itself")
	sim.state.indicators.confidence = 50.0
	_play(&"after_construction_boom_cold_store")
	_check(is_equal_approx(sim.state.indicators.confidence, 60.0), "Cold storage uses prior improvements only")
	_boom(1)
	_play(&"arcadia_relief_works")
	_play(&"combo_employment_canteen")
	_play(&"after_employment_boom_workshop")
	_check(is_equal_approx(sim.state.indicators.inflation, 7.3) and is_equal_approx(sim.state.modifiers.back().value, 1.65), "Workshop links relief growth and supply")
	var count := sim.state.hand.size()
	_play(&"after_employment_boom_short_shift")
	_check(sim.state.hand.size() == count + 3, "Short shift draws three after two investments")
	_boom(2)
	_play(&"arcadia_relief_works")
	_play(&"combo_employment_canteen")
	_payouts(_play(&"after_fiscal_boom_counter"), 8, [1, 2])
	_play(&"starter_infrastructure")
	var political := sim.state.political_capital
	_play(&"after_fiscal_boom_offset")
	_check(sim.state.political_capital == political + 2, "Offset turns project capacity into political capital")


func _discard_lock() -> void:
	_prepare()
	var sort_card := &"policy_agenda_sorting"
	sim.state.hand.assign([&"starter_training"])
	_play(sort_card)
	sim.apply_command(Command.choose_discard_card(0))
	_check(sim.state.hand == [&"starter_training"] and sim.state.discard == [sort_card], "A free discard-draw cannot redraw itself")
	sim.state.discard.append(sort_card)
	_check(sim.state.draw_card(sim.rng) and sim.state.hand.has(sort_card), "Unplayed copies of the same ID can still be drawn")
	_check(not sim.state.draw_card(sim.rng), "The played copy remains locked across repeated shuffles")
	sim.apply_command(Command.end_turn())
	_check(sim.state.hand.count(sort_card) == 2, "Next turn unlocks both physical copies")


func _run() -> void:
	controller = GameController.new()
	controller.seed_value = 42
	root.add_child(controller)
	controller.rules.random_event_chance = 0
	sim = controller.simulation
	_construction()
	_employment()
	_fiscal()
	_supply()
	_hybrids()
	_discard_lock()
	controller.free()
	print("COMBO RULES %s (%d failures)" % ["PASS" if errors == 0 else "FAIL", errors])
	quit(int(errors != 0))
