extends SceneTree

var controller: GameController
var sim: Simulation
var s: GameState
var failures := 0
var checked := {}


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		failures += 1


func _setup(ids: Array) -> void:
	controller.start_run(&"arcadia")
	sim.apply_command(Command.choose_reward([]))
	_expect(s.cabinet_stats.is_empty(), "New run resets adviser contributions")
	s.hand.clear()
	s.deck.clear()
	s.discard.clear()
	for i in 36:
		s.deck.append(&"starter_training")
	s.budget = 100
	s.political_capital = 30
	for id in ids:
		sim._appoint_cabinet(id)


func _play(id: StringName) -> void:
	s.hand.append(id)
	var events := sim.apply_command(Command.play_card(id))
	_expect(events.any(func(e: Event): return e.kind == Event.Kind.CARD_PLAYED), "Expected to play %s" % id)


func _check(id: StringName, key: String, expected: float) -> void:
	var stats: Dictionary = s.cabinet_stats[id]
	var value: float = stats.totals.get(key, 0.0)
	_expect(is_equal_approx(value, expected), "%s: expected %s = %s, got %s" % [id, key, expected, value])
	if not is_zero_approx(expected):
		_expect(stats.count > 0 and stats.turn >= 0 and CabinetRules.summary(stats).contains(CabinetRules.LABELS[key]), "Visible contribution for %s" % id)
		checked[id] = true


func _construction() -> void:
	_setup(["cabinet_foundry", "cabinet_grid", "cabinet_pier", "arcadia_cab_interior"])
	for id in [&"starter_small_business", &"investment_inventory_restock", &"combo_employment_orders", &"policy_stimulus_multiplier"]:
		_play(id)
		s.modifiers.back().remaining_turns = 1
	_expect(sim.resolver._scale_count(s, "active_growth_mods") == 0, "Temporary growth alone never starts a project")
	_check(&"cabinet_foundry", "extension", 0)
	_check(&"cabinet_grid", "gdp", 0)
	sim._resolve_played_card(&"combo_fiscal_drydock", true)
	_expect(sim.resolver._scale_count(s, "active_growth_mods") == 1, "An automatic drydock builds a real cross-route project")
	_check(&"cabinet_foundry", "extension", 2)
	_check(&"cabinet_grid", "gdp", 0)
	sim.apply_command(Command.end_turn())
	_check(&"cabinet_pier", "budget", 0)
	_check(&"arcadia_cab_interior", "budget", 0)
	_expect(sim.resolver._scale_count(s, "active_growth_mods") == 1, "Only the renewed project remains after settlement")
	_setup(["cabinet_tracks", "cabinet_foundry", "cabinet_grid", "cabinet_shipwright"])
	var original := s.cabinet_stats.duplicate(true)
	s.hand.append(&"combo_construction_yard")
	var preview := sim.forecast_after_card(&"combo_construction_yard")
	_expect(preview.immediate.cabinet_stats.cabinet_foundry.totals.extension == 2, "Forecast includes extension")
	_expect(s.cabinet_stats == original, "Forecast cannot credit or consume a real activation")
	_play(&"combo_construction_yard")
	sim._resolve_played_card(&"combo_construction_yard", true)
	_play(&"combo_construction_yard")
	_check(&"cabinet_shipwright", "replay", 0)
	_play(&"combo_construction_yard")
	_check(&"cabinet_shipwright", "replay", 1)
	_check(&"cabinet_tracks", "budget", 2)
	_check(&"cabinet_grid", "gdp", 5)
	_check(&"cabinet_grid", "inflation", 0.3)
	_check(&"cabinet_foundry", "extension", 2)
	_expect(s.cards_played_this_turn == 5 and s.modifiers.back().remaining_turns == 3, "Free replay runs once and does not get the first project's extension")
	_setup(["cabinet_pier", "arcadia_cab_interior", "cabinet_reserve"])
	for index in 4:
		_play(&"combo_construction_yard")
		s.modifiers.back().remaining_turns = 1
	s.political_capital = 3
	var next := sim.forecast_next_turn()
	sim.apply_command(Command.end_turn())
	_expect(s.cabinet_stats == next.cabinet_stats and s.budget == next.budget, "Completion settlement matches forecast")
	_check(&"cabinet_pier", "budget", 3)
	_check(&"cabinet_pier", "confidence", 3)
	_check(&"arcadia_cab_interior", "budget", 1)
	_check(&"cabinet_reserve", "budget", 2)


func _employment() -> void:
	_setup(["cabinet_hiring", "cabinet_canteen", "cabinet_wages", "cabinet_overtime", "arcadia_cab_labor", "cabinet_press"])
	_play(&"combo_employment_canteen")
	_check(&"cabinet_wages", "draw", 0)
	_check(&"cabinet_hiring", "budget", 2)
	_check(&"cabinet_canteen", "draw", 1)
	_check(&"arcadia_cab_labor", "gdp", 3)
	_play(&"policy_combo_momentum")
	_check(&"cabinet_press", "gdp", 2)
	_check(&"cabinet_wages", "draw", 1)
	_check(&"cabinet_overtime", "gdp", 0)
	_play(&"starter_training")
	_check(&"cabinet_overtime", "gdp", 6)
	_check(&"cabinet_canteen", "draw", 1)
	_setup(["cabinet_union", "cabinet_hiring"])
	s.indicators[&"unemployment"] = 0.75
	_play(&"starter_training")
	_check(&"cabinet_union", "gdp", 5)
	_play(&"starter_training")
	_check(&"cabinet_union", "gdp", 5)
	_check(&"cabinet_hiring", "budget", 2)
	_expect(s.flags.relief_orders.size() == 1, "Capped reduction does not count as actual job creation")
	_setup(["cabinet_canteen"])
	s.deck.clear()
	s.indicators[&"confidence"] = 99
	_play(&"starter_training")
	_check(&"cabinet_canteen", "draw", 0)
	_check(&"cabinet_canteen", "confidence", 1)


func _fiscal() -> void:
	_setup(["cabinet_customs", "cabinet_clearing", "cabinet_bond", "cabinet_exchange", "arcadia_cab_fed"])
	_play(&"starter_training")
	_play(&"arcadia_reform_austerity")
	_play(&"starter_training")
	_check(&"cabinet_clearing", "draw", 0)
	_play(&"arcadia_policy_bond_yield")
	_check(&"cabinet_customs", "political_capital", 1)
	_check(&"cabinet_bond", "budget", 3)
	_check(&"cabinet_clearing", "draw", 2)
	_check(&"arcadia_cab_fed", "draw", 1)
	_play(&"starter_efficiency")
	_check(&"cabinet_exchange", "political_capital", 2)
	_check(&"cabinet_exchange", "draw", 2)
	_setup(["cabinet_treasurer", "cabinet_survey", "arcadia_cab_treasury"])
	s.budget = 4
	_play(&"starter_infrastructure")
	_check(&"cabinet_treasurer", "budget", 4)
	_check(&"cabinet_survey", "budget", 2)
	_expect(s.budget == 6, "Refunds inspect the same post-payment balance")
	sim._grant_year_resources()
	_check(&"arcadia_cab_treasury", "budget", 8)


func _special() -> void:
	_setup(["cabinet_school", "cabinet_archive", "arcadia_cab_braintrust"])
	_play(&"starter_efficiency")
	_expect(s.cards_played_this_turn == 2 and not s.hand.has(&"starter_efficiency") and not s.discard.has(&"starter_efficiency"), "Reform repeats once without recreating it")
	_check(&"cabinet_archive", "replay", 1)
	_check(&"cabinet_school", "draw", 2)
	_check(&"arcadia_cab_braintrust", "political_capital", 2)
	_check(&"arcadia_cab_braintrust", "rare", 3)
	sim.apply_command(Command.end_turn())
	_play(&"arcadia_recover_sec")
	_check(&"cabinet_archive", "replay", 1)
	_check(&"cabinet_school", "draw", 4)
	_setup(["cabinet_finn", "cabinet_rowan", "example_cabinet"])
	_play(&"starter_small_business")
	sim.apply_command(Command.end_turn())
	_check(&"cabinet_rowan", "replay", 1)
	_check(&"example_cabinet", "budget", 1)
	_play(&"starter_small_business")
	_check(&"cabinet_finn", "budget", 2)
	_check(&"cabinet_finn", "political_capital", 2)
	_setup(["cabinet_relief", "arcadia_cab_agriculture"])
	sim._gain_aid(&"example_aid")
	sim._gain_aid(&"example_aid")
	sim.apply_command(Command.use_aid(&"example_aid"))
	sim.apply_command(Command.use_aid(&"example_aid"))
	_check(&"cabinet_relief", "political_capital", 1)
	_check(&"cabinet_relief", "draw", 1)
	_play(&"example_card")
	_check(&"arcadia_cab_agriculture", "confidence", 2)


func _run() -> void:
	controller = GameController.new()
	controller.seed_value = 7
	root.add_child(controller)
	controller.rules["random_event_chance"] = 0.0
	sim = controller.simulation
	s = sim.state
	_construction()
	_employment()
	_fiscal()
	_special()
	for c: CabinetDef in controller.cabinets.values():
		_expect(checked.has(c.id), "Missing contribution test: %s" % c.id)
		_expect(not c.rule_text.is_empty() and not c.specialty.is_empty(), "Missing public ability: %s" % c.id)
	controller.free()
	print("CABINET ABILITIES %s (%d advisers, %d failures)" % ["PASS" if failures == 0 else "FAIL", checked.size(), failures])
	quit(int(failures > 0))
