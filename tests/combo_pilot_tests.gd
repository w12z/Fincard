extends SceneTree

const Pilot := preload("res://tests/combo_pilot.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	var controller := GameController.new()
	root.add_child(controller)
	controller.rules.random_event_chance = 0.0
	var sim := controller.simulation
	var adaptive := Pilot.new(sim, "employment", 12, true)
	var baseline := Pilot.new(sim, "employment")
	var s := sim.state
	for passed in [true, false]:
		sim.start_run(&"arcadia")
		sim.apply_command(Command.choose_reward([]))
		s.turn = 40
		s.flags.recovery_route = &"employment"
		s.indicators.gdp = 300.0 if passed else 200.0
		s.indicators.unemployment = 0.5
		s.indicators.confidence = 100.0
		s.indicators.inflation = 8.0
		sim._check_end_conditions()
		s.turn = 41
		s.indicators.gdp = 494.0
		_expect(not adaptive._protect_prices(), "Don't abandon a GDP shortfall or assume a reform inflation cap")
		s.indicators.gdp = 495.0
		_expect(adaptive._protect_prices() == passed, "Protect prices at the frozen boom target only")
		if not passed:
			continue
		_expect(adaptive._direct_delta(&"gdp", 5.0, true) == 24.75, "Scale a percentage against current GDP")
		_expect(is_zero_approx(adaptive._score(sim.card_db[&"combo_employment_canteen"].effects)), "Capped indicators yield no direct relief")
		s.indicators.unemployment = 0.75
		_expect(is_equal_approx(adaptive._direct_delta(&"unemployment", -1.0, false), -0.25), "Use only the attainable improvement")
		s.budget = 30
		s.political_capital = 10
		s.aids.clear()
		s.hand.assign([&"after_employment_boom_dividend", &"arcadia_policy_bond_yield"])
		_expect(baseline.next_command().params.get("card_id") == &"after_employment_boom_dividend", "Legacy prefers GDP")
		_expect(adaptive.next_command().params.get("card_id") == &"arcadia_policy_bond_yield", "Adaptive prefers cooling once GDP qualifies")
		_expect(s.hand.size() == 2 and s.indicators.gdp == 495.0, "Scoring leaves the live state untouched")
	controller.free()
	print("COMBO PILOT TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(int(failures != 0))
