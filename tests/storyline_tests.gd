extends SceneTree

var controller: GameController
var failures: int = 0
const ROUTES := [&"construction", &"employment", &"fiscal"]
const PARTNERS := [&"combo_construction_yard", &"combo_employment_canteen", &"combo_fiscal_manifest"]
const FINISHERS := [&"combo_construction_launch", &"combo_employment_payday", &"combo_fiscal_clearing"]
const LETTERS := [&"bay_ev_shipyard", &"bay_ev_meal_tickets", &"bay_ev_duplicate"]


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _prepare(country: StringName = &"arcadia") -> Simulation:
	var sim := controller.simulation
	sim.rng = Rng.new(7)
	sim.start_run(country)
	sim.apply_command(Command.choose_reward([]))
	sim.state.budget = 100
	sim.state.political_capital = 100
	return sim


func _advance_to_turn(sim: Simulation, target_turn: int) -> void:
	for step in 100:
		if sim.state.turn >= target_turn or sim.state.run_status != GameState.RunStatus.RUNNING:
			return
		if not sim.state.pending_rewards.is_empty():
			sim.apply_command(Command.claim_reward(0, 0, str(sim.state.pending_rewards[0].get("token", ""))))
		elif sim.state.pending_event != &"":
			var definition: EconomyEventDef = sim.event_db[sim.state.pending_event]
			var pick := 0 if definition.has_choices() else -1
			sim.apply_command(Command.resolve_event(pick))
		else:
			sim.apply_command(Command.end_turn())
	_expect(false, "Story progression stalled on turn %d" % sim.state.turn)


func _test_partner_letters() -> void:
	for country in [&"example_country", &"arcadia"]:
		for index in ROUTES.size():
			var sim := _prepare(country)
			_advance_to_turn(sim, 3)
			_expect(sim.state.pending_event == &"bay_ev_partners", "Both ports meet the three partners")
			sim.apply_command(Command.resolve_event(index))
			_expect(sim.state.deck.back() == PARTNERS[index], "Partner supplies its starting card")
			_expect(sim.state.flags.has("story_partner_" + String(ROUTES[index])), "Record the chosen partner")
			if sim.state.pending_rewards.size() != 1:
				_expect(false, "Partner must offer one immediate pick")
				continue
			var group: Dictionary = sim.state.pending_rewards[0]
			_expect(group.options.size() == 3, "All three companion cards are available on turn three")
			for option: Reward in group.options:
				_expect(String(option.id).begins_with("combo_%s_" % ROUTES[index]), "Partner rewards match the path")
			sim.apply_command(Command.choose_reward([0]))
			_expect(sim.state.turn == 3 and sim.state.hand.back() == FINISHERS[index], "First pick is the finisher, available immediately")
			_advance_to_turn(sim, 7)
			_expect(sim.state.pending_event == LETTERS[index], "Only the chosen partner sends a letter")
			sim.apply_command(Command.resolve_event(0))
			_expect(sim.state.flags.has("story_bay_shared"), "Joint settlement is recorded")
			if country == &"example_country":
				sim.state.run_status = GameState.RunStatus.WON
				_expect(sim.resolve_ending().id == &"example_win_bay", "New Harbor recalls the first contract")


func _test_receipts() -> void:
	for curbed in [true, false]:
		for tightened in [true, false]:
			var sim := _prepare()
			sim.state.turn = 5
			sim._schedule_event()
			sim.apply_command(Command.resolve_event(int(curbed)))
			sim.state.turn = 11
			sim._schedule_event()
			sim.apply_command(Command.resolve_event(int(tightened)))
			sim.state.turn = 14
			sim._schedule_event()
			_expect(sim.state.pending_event == &"arcadia_ev_three_receipts", "Hearing precedes the crash")
			_expect(sim.event_choice_available(2) == (curbed and tightened), "Recovery requires both records")
			sim.apply_command(Command.resolve_event(2 if curbed and tightened else 1))
			sim.state.turn = 35
			sim._schedule_event()
			_expect(sim.state.pending_event == &"arcadia_ev_charter", "The charter precedes the first victory check")
			_expect(sim.event_choice_available(1) == (curbed and tightened), "Recovered deposits can secure the charter")
			sim.state.budget = 0
			_expect(not sim.event_choice_available(1) and sim.event_choice_available(2), "A free fallback survives an empty treasury")


func _test_act1_and_cabinet_gate() -> void:
	var sim := _prepare()
	_advance_to_turn(sim, 5)
	_expect(sim.state.pending_event == &"arcadia_ev_margin_boom", "Turn 5 must trigger Act 1 margin boom event")
	_expect(not sim.event_choice_available(2), "Fed-exclusive margin choice must lock without Federal Reserve cabinet")
	_expect("内阁" in sim.event_choice_lock_reason(2), "Lock reason must name required cabinet")
	sim._appoint_cabinet(&"arcadia_cab_fed")
	_expect(sim.event_choice_available(2), "Fed-exclusive margin choice unlocks after appointing Fed cabinet")
	sim.apply_command(Command.resolve_event(2))
	_expect(bool(sim.state.flags.get("story_fed_guided", false)), "Resolving choice must persist story flag")
	_expect(not sim.state.flags.get("story_chronicle", []).is_empty(), "Resolving choice must record story chronicle")
	_advance_to_turn(sim, 11)
	_expect(sim.state.pending_event == &"arcadia_ev_central_bank_debate", "Turn 11 must trigger central bank debate event")


func _test_delayed_followups() -> void:
	for save_banks in [true, false]:
		var sim := _prepare()
		sim.state.turn = 18
		sim._fire_event(&"arcadia_ev_bank_panic")
		sim.apply_command(Command.resolve_event(0 if save_banks else 1))
		var expected_flag := "story_saved_banks" if save_banks else "story_banks_failed"
		var expected_followup: StringName = &"arcadia_ev_depositor_relief" if save_banks else &"arcadia_ev_depositor_anger"
		_expect(bool(sim.state.flags.get(expected_flag, false)), "Bank panic choice sets story flag: %s" % expected_flag)
		var queued: Array = sim.state.flags.get("queued_events", [])
		_expect(queued.size() == 1 and int(queued[0]["turn"]) == 22 and queued[0]["event"] == expected_followup, "Followup queues 4 turns later")
		sim.state.turn = 22
		sim._schedule_event()
		_expect(sim.state.pending_event == expected_followup, "Queued followup triggers on turn 22: %s" % expected_followup)
		sim.apply_command(Command.resolve_event(-1 if save_banks else 0))
		_expect(sim.state.flags.has("story_credit_stabilized"), "Emergency aid or later compensation restores the bond")


func _test_route_scheduled_events() -> void:
	var expected_t27 := {
		&"construction": &"arcadia_ev_route_construction_audit",
		&"employment": &"arcadia_ev_route_employment_wages",
		&"fiscal": &"arcadia_ev_route_fiscal_deadlock",
	}
	var expected_t31 := {
		&"construction": &"arcadia_ev_route_construction_grid",
		&"employment": &"arcadia_ev_route_employment_revival",
		&"fiscal": &"arcadia_ev_route_fiscal_bonds",
	}
	var deferred_t31 := {
		&"construction": &"arcadia_ev_route_construction_blackout",
		&"employment": &"arcadia_ev_route_employment_walkout",
		&"fiscal": &"arcadia_ev_route_fiscal_stamps",
	}
	for route in expected_t27:
		for choice in [0, 2]:
			var sim := _prepare()
			sim.state.flags["recovery_route"] = route
			sim.state.turn = 27
			sim._schedule_event()
			_expect(sim.state.pending_event == expected_t27[route], "Turn 27 fires route-exclusive event for %s" % route)
			sim.apply_command(Command.resolve_event(choice))
			sim.state.turn = 31
			sim._schedule_event()
			var expected: StringName = expected_t31[route] if choice == 0 else deferred_t31[route]
			_expect(sim.state.pending_event == expected, "Turn 27 choice determines turn 31 event for %s" % route)
			sim.state.budget = 0
			_expect(sim.event_choice_available(-1 if choice == 0 else 1), "No route can stall at zero budget")


func _test_route_to_charter() -> void:
	for index in ROUTES.size():
		var sim := _prepare()
		sim.state.turn = 24
		sim.state.year = 3
		sim.state.turn_in_year = 8
		sim.state.indicators[&"gdp"] = 500.0
		sim.state.indicators[&"confidence"] = 90.0
		sim.state.indicators[&"unemployment"] = 2.0
		sim.apply_command(Command.end_turn())
		_expect(sim.state.pending_event == &"arcadia_ev_recovery_direction", "Meeting targets cannot skip route selection")
		sim.apply_command(Command.resolve_event(index))
		_expect(sim.state.deck.has(FINISHERS[index]), "The route adds its finisher before annual rewards")
		_advance_to_turn(sim, 25)
		for turn in [25, 29, 33]:
			_advance_to_turn(sim, turn)
			sim.apply_command(Command.resolve_event(0))
			if sim.state.pending_rewards.size() != 1:
				_expect(false, "Missing route rewards on turn %d" % turn)
				break
			var options: Array = sim.state.pending_rewards[0].options
			_expect(options.size() == 3, "A complete route pick has three cards")
			for option: Reward in options:
				_expect(sim.card_db[option.id].recovery_route == ROUTES[index], "Reward must belong to selected route")
			sim.apply_command(Command.choose_reward([0]))
			_expect(sim.state.hand.back() == options[0].id, "Route card enters hand directly")
		_advance_to_turn(sim, 35)
		_expect(sim.state.pending_event == &"arcadia_ev_charter", "The charter opens before automatic victory")
		_expect(not sim.event_choice_available(0), "Joint operation requires witnesses")
		sim.state.flags["story_bay_shared"] = true
		_expect(not sim.event_choice_available(0), "A missing deposit still locks the charter")
		sim.state.flags["story_credit_stabilized"] = true
		sim.apply_command(Command.resolve_event(0))
		sim.apply_command(Command.end_turn())
		_expect(sim.state.run_status == GameState.RunStatus.RUNNING, "A charter opens the next part of the story")
		_advance_to_turn(sim, 40)
		sim.apply_command(Command.end_turn())
		_expect(sim.state.pending_event == &"arcadia_ev_review_boom", "Strong economy opens the parliamentary review")
		_expect(sim.state.flags.get("review_ending") == StringName("arcadia_win_bay_" + String(ROUTES[index])), "The charter changes the first term's headline")


func _test_endings() -> void:
	var cases := [
		{"won": true, "route": &"construction", "inflation": 3.0, "reason": &"", "expected": &"arcadia_win_construction"},
		{"won": true, "route": &"employment", "inflation": 3.0, "reason": &"", "expected": &"arcadia_win_employment"},
		{"won": true, "route": &"fiscal", "inflation": 3.0, "reason": &"", "expected": &"arcadia_win_fiscal"},
		{"won": true, "route": &"construction", "inflation": 9.0, "reason": &"", "expected": &"arcadia_win_overheated"},
		{"won": false, "route": &"", "inflation": -12.0, "reason": &"loss_condition", "expected": &"arcadia_loss_deflation"},
		{"won": false, "route": &"", "inflation": 18.0, "reason": &"loss_condition", "expected": &"arcadia_loss_hyperinflation"},
		{"won": false, "route": &"fiscal", "inflation": 2.0, "reason": &"deadline", "expected": &"arcadia_loss_deadline"},
	]
	for item in cases:
		var sim := _prepare()
		sim.state.run_status = GameState.RunStatus.WON if item["won"] else GameState.RunStatus.LOST
		if item["route"] != &"":
			sim.state.flags["recovery_route"] = item["route"]
		if item["reason"] != &"":
			sim.state.flags["loss_reason"] = item["reason"]
		sim.state.indicators[&"inflation"] = item["inflation"]
		var ending := sim.resolve_ending()
		_expect(ending != null and ending.id == item["expected"], "Ending mismatch: got %s expected %s" % [ending.id if ending != null else &"null", item["expected"]])


func _test_epilogue_ui() -> void:
	var ui := GameUI.new()
	ui.theme = UiTheme.build()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	ui.setup(controller, &"arcadia")
	ui._dispatch(Command.choose_reward([]))
	while ui._pile_motion_active:
		await process_frame
	var sim := controller.simulation
	sim.state.flags["recovery_route"] = &"construction"
	sim.state.flags["story_chronicle"] = ["第 5 回合 · 联储出面压降杠杆", "第 24 回合 · 内阁定下「公共建设」路线"]
	sim.state.indicators[&"inflation"] = 3.0
	sim.state.run_status = GameState.RunStatus.WON
	ui._overlay_signature = GameUI.UNSET_SIGNATURE
	ui._render()
	await process_frame
	var title := ui._overlay_box.get_child(0) as Label
	_expect(title != null and title.text == "钢筋与大坝的新纪元", "Epilogue modal must render matched ending title")
	ui.free()
	await process_frame


func _run() -> void:
	controller = GameController.new()
	controller.seed_value = 7
	root.add_child(controller)
	controller.rules["random_event_chance"] = 0
	_test_partner_letters()
	_test_receipts()
	_test_act1_and_cabinet_gate()
	_test_delayed_followups()
	_test_route_scheduled_events()
	_test_route_to_charter()
	_test_endings()
	await _test_epilogue_ui()
	controller.free()
	await process_frame
	print("STORYLINE TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
