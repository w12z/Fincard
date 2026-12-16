extends SceneTree

var sim: Simulation
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _start(turn: int) -> GameState:
	sim.start_run(&"arcadia")
	sim.apply_command(Command.choose_reward([]))
	var s := sim.state
	s.turn = turn
	s.budget = 60
	s.political_capital = 12
	s.indicators.gdp = 300.0
	s.indicators.unemployment = 5.0
	s.indicators.confidence = 80.0
	if turn > 24:
		s.flags.recovery_route = &"construction"
	return s


func _crisis(rescue: bool) -> void:
	var s := sim.state
	var id := &"combo_construction_launch"
	s.hand.append(id)
	s.indicators.inflation = 17.5
	var before := s.flags.duplicate(true)
	var projected := sim.forecast_after_card(id)
	_expect(s.flags == before and s.indicators.inflation == 17.5, "Preview must not consume a rescue")
	sim.apply_command(Command.play_card(id))
	_expect(s.run_status == projected.immediate.run_status and s.indicators == projected.immediate.indicators, "Forecast must resolve the crisis at play time")
	if rescue:
		_expect(s.run_status == GameState.RunStatus.RUNNING and s.flags.has("arc_intervention") and s.indicators.inflation == 7, "First crisis after route selection gets relief")
	else:
		_expect(s.run_status == GameState.RunStatus.LOST and projected.next.run_status == s.run_status, "No relief before the mandate, twice, or in an extension")


func _run() -> void:
	var controller := GameController.new()
	root.add_child(controller)
	controller.rules.random_event_chance = 0.0
	sim = controller.simulation
	_start(23)
	_crisis(false)
	_start(30)
	_crisis(true)
	_crisis(false)
	var s := _start(30)
	_crisis(true)
	s.turn = 40
	sim._check_end_conditions()
	_expect(s.flags.has("arc_reform") and sim.current_goal().conditions[0].value == 265, "A rescued cabinet must reform even after a rebound")
	s = _start(40)
	var original := sim.current_goal()
	sim._check_end_conditions()
	var goal := sim.current_goal()
	_expect(goal != original and goal.conditions[0].value == 495 and s.flags.has("arc_boom"), "Freeze the GDP target at review")
	s.turn = 41
	_expect(sim._event_card_available(&"after_construction_boom_cable") and not sim._event_card_available(&"after_fiscal_boom_cable") and not sim._event_card_available(&"after_construction_reform_section"), "Cards must match both route and review")
	_crisis(false)
	s = _start(40)
	_expect(sim.current_goal() == original and not s.flags.has("review_gdp"), "Restart must discard chapter state")
	s.indicators.gdp = 285.0
	s.indicators.unemployment = 6.0
	s.indicators.confidence = 55.0
	sim._check_end_conditions()
	s.turn = 55
	s.indicators.gdp = 471.0
	s.indicators.inflation = 11.0
	sim._check_end_conditions()
	_expect(s.run_status == GameState.RunStatus.RUNNING and sim.current_goal().conditions[0].value == 471, "Round the target up and never finish before turn 56")
	s.turn = 56
	sim._check_end_conditions()
	_expect(s.run_status == GameState.RunStatus.WON, "Boundary values qualify")
	for partner in ["readers", "shipping", "streets"]:
		s = _start(46)
		s.flags["press_" + partner] = true
		_expect(sim._scheduled_event_for_phase(&"turn_start") == StringName("arcadia_ev_press_" + partner), "Press follow-up must respect the original decision")
		s.turn = 53
		sim._schedule_event()
		_expect(not sim.event_choice_available(0) and "46" in sim.event_choice_lock_reason(0), "The ferry library needs the published investigation")
		s.flags.press_open = true
		_expect(sim.event_choice_available(0), "A published investigation opens the library")
	controller.free()
	print("MANDATE TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(int(failures != 0))
