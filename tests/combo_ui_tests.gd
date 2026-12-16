extends SceneTree

var failures := 0
var capture := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture=") and DisplayServer.get_name() != "headless":
			capture = arg.trim_prefix("--capture=")
			DirAccess.make_dir_recursive_absolute(capture)
	call_deferred("_run")


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _frames() -> void:
	for i in 8:
		await process_frame


func _run() -> void:
	var main = load("res://presentation/main.tscn").instantiate()
	root.add_child(main)
	main.controller.rules["random_event_chance"] = 0.0
	main._on_start_requested(&"example_country")
	var ui: GameUI = main._screen
	ui._dispatch(Command.choose_reward([]))
	var sim := ui.controller.simulation
	var bar := ui._combo_bar
	var meters := bar._meters
	var launch := &"combo_construction_launch"
	var payday := &"combo_employment_payday"
	var clearing := &"combo_fiscal_clearing"
	var deal_deadline := Time.get_ticks_msec() + 6000
	while ui._pile_motion_active and Time.get_ticks_msec() < deal_deadline:
		await process_frame
	await _frames()
	_expect(meters.size() == 3, "All three combo finishers have a counter")
	if meters.size() != 3:
		quit(1)
		return
	for meter: Label in meters.values():
		_expect(meter.text.contains("0/") and not meter.tooltip_text.is_empty(), "Empty counter explains its condition")
	_expect(ui._discard_pile.mouse_filter != Control.MOUSE_FILTER_IGNORE and "下回合" in ui._discard_pile.tooltip_text, "Discard pile explains shuffle timing")
	sim.state.budget = 100
	sim.state.political_capital = 30
	for id in [&"starter_infrastructure", &"policy_procedural_motion", &"starter_training"]:
		sim.state.hand.append(id)
		sim.apply_command(Command.play_card(id))
	sim.state.hand.assign([launch, payday, clearing])
	ui._render()
	_expect(meters[launch].text.ends_with("1/4"), "One live project")
	_expect(meters[payday].text.ends_with("1/3"), "One employment card")
	_expect(meters[clearing].text.ends_with("2/4"), "Investment, policy, investment makes two switches")
	for i in 4:
		sim.state.hand.append(&"starter_infrastructure")
		sim.apply_command(Command.play_card(&"starter_infrastructure"))
	ui._render()
	_expect(meters[launch].text.ends_with("4/4"), "Project display stops at the payout cap")
	root.size = Vector2i(1280, 720)
	ui._toggle_sidebar(true)
	await _frames()
	for id in [launch, payday, clearing]:
		var previous := float(sim.state.indicators[&"gdp"])
		var title: String = sim.card_db[id].display_name
		ui._hand_box.get_child(0).pressed.emit()
		_expect(not bar._payout.text.begins_with(title), "Finisher must land before showing its payout")
		var deadline := Time.get_ticks_msec() + 6000
		while not bar._payout.text.begins_with(title) and Time.get_ticks_msec() < deadline:
			await process_frame
		await _frames()
		var delta := float(sim.state.indicators[&"gdp"]) - previous
		_expect(delta > 0 and bar._payout.visible and bar._payout.text.ends_with(TextFormatter.signed(delta)), "The burst uses the resolved GDP delta for %s" % id)
		_expect(root.get_visible_rect().encloses(bar.get_global_rect()) and bar.get_global_rect().end.x <= ui._sidebar.global_position.x, "Combo strip fits beside the open log")
		_expect(bar.get_global_rect().end.y <= ui._played_table.global_position.y, "Combo strip never overlaps played cards")
		if not capture.is_empty():
			await RenderingServer.frame_post_draw
			_expect(root.get_texture().get_image().save_png(capture.path_join("%s.png" % id)) == OK, "Save the payout screenshot")
	_expect(meters[clearing].text.ends_with("4/4"), "The clearing card itself completes the last switch")
	await create_timer(1.55).timeout
	_expect(not bar._payout.visible, "Payout clears without another command")
	sim.apply_command(Command.end_turn())
	ui._render()
	_expect(meters[launch].text.ends_with("4/4") and meters[payday].text.ends_with("0/3") and meters[clearing].text.ends_with("0/4"), "Only active projects carry over")
	var audio := SfxAudio.ensure(main)
	main.free()
	audio.free()
	await process_frame
	print("COMBO UI TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
