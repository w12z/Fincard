extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error(what)


func _idle(ui: GameUI) -> void:
	for i in 600:
		if not ui._flight_active and not ui._pile_motion_active and not ui._settlement_active:
			return
		await process_frame
	_check(false, "Animation failed to finish")


func _run() -> void:
	var baseline := ""
	for mode in [0, 1, 2, 3, 4]:
		var c := GameController.new()
		c.seed_value = 17
		root.add_child(c)
		c.rules["random_event_chance"] = 0
		var ui := GameUI.new()
		ui.theme = UiTheme.build()
		ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.add_child(ui)
		ui.setup(c, &"arcadia")
		var pace := ui.find_child("Pace", true, false) as OptionButton
		pace.select(mode)
		pace.item_selected.emit(mode)
		ui._dispatch(Command.choose_reward([]))
		await _idle(ui)
		var sim := c.simulation
		var s := sim.state
		sim._appoint_cabinet(&"cabinet_shipwright")
		s.budget = 60
		s.political_capital = 12
		s.hand.assign([&"starter_infrastructure", &"starter_small_business", &"combo_construction_launch"])
		ui._render()
		for i in 3:
			await process_frame
			var card := ui._hand_box.get_child(0) as CardButton
			ui._play_card_from_hand(card.preview_card.id, card)
			_check(ui._flight_active == (mode != 4 and mode & 1 == 0), "Play speed affects the manual flight only")
			await _idle(ui)
		_check(s.played_cards_this_turn.size() == 4 and ui._played_table._cards.size() == 4, "Three investments and one automatic replay")
		_check(s.gdp_history.size() == 3 and s.gdp_history.back().source.ends_with("自动"), "Both investment payouts appear in GDP history")
		_check(s.gdp_history.back().gdp == s.indicators[&"gdp"], "Actual line ends on realized GDP")
		var before := s.gdp_history.duplicate(true)
		sim.forecast_next_turn()
		_check(s.gdp_history == before, "Forecast leaves actual history untouched")
		ui._dispatch(Command.end_turn())
		_check(ui._settlement_active == (mode != 4 and mode & 2 == 0), "Settlement speed independent of play speed")
		await _idle(ui)
		_check(s.turn == 2 and s.gdp_history.back().source == "回合结算", "Settlement records an actual point")
		ui._dispatch(Command.end_turn())
		await _idle(ui)
		_check(s.pending_event == &"bay_ev_partners" and ui._overlay_root.visible, "No mode skips the first event")
		var result := JSON.stringify([s.hand, s.deck, s.budget, s.indicators, s.cabinet_stats, s.gdp_history, str(sim.rng._state)])
		if baseline == "":
			baseline = result
		_check(result == baseline, "Playback speed must not change the run")
		for frame in 8:
			await process_frame
		var audio := SfxAudio.ensure(ui)
		ui.free()
		c.free()
		audio.free()
		await create_timer(0.10).timeout
	print("PACE TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
