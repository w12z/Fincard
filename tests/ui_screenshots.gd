extends SceneTree
## Visual review harness: walks the main screens and saves screenshots.
## Run windowed (no --headless) so a real frame is drawn:
##   godot --path . --script tests/ui_screenshots.gd -- --capture=<dir>

var failures := 0
var capture_directory := ""
var _guard: Timer


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture_directory = arg.trim_prefix("--capture=")
	call_deferred("_run")


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _frames(count: int = 6) -> void:
	for frame in count:
		await process_frame


func _capture(filename: String) -> void:
	if capture_directory.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png(capture_directory.path_join(filename))
	_expect(error == OK, "Screenshot failed: %s" % filename)


func _idle(ui: GameUI) -> void:
	var deadline := Time.get_ticks_msec() + 8000
	while (ui._pile_motion_active or ui._settlement_active or ui._flight_active) and Time.get_ticks_msec() < deadline:
		await process_frame
	await _frames()


func _check_hand(ui: GameUI) -> void:
	var previous := Rect2()
	for card in ui._hand_box.get_children():
		if not card is CardButton:
			continue
		var rect: Rect2 = card.get_global_rect()
		_expect(not rect.intersects(previous), "Hand cards must not mask their neighbours")
		_expect(ui._hand_scroll.get_global_rect().grow(1).encloses(rect), "Five complete proposals should be visible")
		var title := card.find_child("CardName", true, false) as Label
		_expect(title != null and title.size.y > 15, "Each hand card keeps a visible title")
		previous = rect


func _run() -> void:
	_guard = Timer.new()
	_guard.wait_time = 90.0
	_guard.one_shot = true
	_guard.autostart = true
	_guard.timeout.connect(func() -> void:
		push_error("Screenshot run timed out")
		quit(1)
	)
	root.add_child(_guard)
	# Use the actual shell, theme and sound controls.
	var main = load("res://presentation/main.tscn").instantiate()
	root.add_child(main)
	await _frames(8)
	await _capture("01-menu.png")
	var menu: ScenarioMenu = main._screen
	if menu != null and menu._country_buttons.has(&"arcadia"):
		menu._country_buttons[&"arcadia"].pressed.emit()
		await _frames(8)
		await _capture("02-country-profile.png")
	main._on_start_requested(&"arcadia")
	await _frames(8)
	var ui: GameUI = main._screen
	var controller: GameController = main.controller
	controller.rules["random_event_chance"] = 0.0
	await _capture("03-opening-meeting.png")
	ui._dispatch(Command.choose_reward([]))
	await _idle(ui)
	await _capture("04-main-idle.png")

	var sim := controller.simulation
	sim.state.budget = 120
	sim.state.political_capital = 12
	sim.state.hand.assign([&"starter_small_business", &"starter_infrastructure", &"starter_training", &"arcadia_relief_dole", &"policy_agenda_sorting"])
	ui._render()
	await _frames(8)
	var first: CardButton = ui._hand_box.get_child(0)
	first.mouse_entered.emit()
	await create_timer(0.3).timeout
	await _capture("05-hand-hover.png")
	first.mouse_exited.emit()
	await create_timer(0.2).timeout
	var full_size := root.size
	root.size = Vector2i(1280, 720)
	await _frames(10)
	_expect(root.get_visible_rect().encloses(ui._end_turn_button.get_global_rect()), "Small window keeps the turn action visible")
	await _capture("05-small.png")
	root.size = full_size
	await _frames(10)

	first.pressed.emit()
	await _frames(6)
	await _capture("06-card-flight.png")
	await _idle(ui)
	var landed := ui._played_table._cards.front() as CardButton
	var stamp := landed.get_node_or_null("ApprovalStamp") as Control
	_expect(stamp != null and landed.get_global_rect().has_point(stamp.global_position), "The approval mark lands inside the played card")
	await _capture("07-card-landed.png")
	for id in [&"starter_infrastructure", &"starter_training"]:
		ui._dispatch(Command.play_card(id))
		await _idle(ui)
	await _capture("08-table-three-cards.png")

	ui._dispatch(Command.end_turn())
	await create_timer(0.25).timeout
	await _capture("09-settlement.png")
	await _idle(ui)
	await _capture("10-next-turn.png")
	if ui._overlay_root.visible:
		await _capture("11-overlay.png")

	ui._sidebar_button.button_pressed = true
	await _frames(6)
	_expect(not ui._hand_scroll.get_h_scroll_bar().visible, "Five proposals should fit beside the open log: width %s, content %s" % [ui._hand_scroll.size, ui._hand_box.size])
	_check_hand(ui)
	await _capture("12-log-open.png")
	ui._sidebar_button.button_pressed = false
	if not ui._overlay_root.visible:
		sim.state.hand.assign([&"investment_inventory_restock", &"route_construction_key_projects", &"policy_countercyclical_surge", &"policy_combo_momentum", &"investment_fiscal_overdrive"])
		ui._render()
		await _frames(10)
		await _capture("12-long-cards.png")
		sim._appoint_cabinet(&"cabinet_rowan")
		sim._gain_aid(&"arcadia_aid_fireside")
		ui._render()
		root.size = Vector2i(1280, 720)
		await _frames(10)
		_expect(root.get_visible_rect().encloses(ui._end_turn_button.get_global_rect()), "Populated cabinet and long effects leave room for the turn action")
		await _capture("12-small-populated.png")
		ui._sidebar_button.button_pressed = true
		await _frames(14)
		_check_hand(ui)
		await _capture("12-small-long-log.png")
		ui._sidebar_button.button_pressed = false
		ui._set_pace(3)
		for id in [&"investment_fiscal_overdrive", &"policy_combo_momentum", &"route_construction_key_projects"]:
			ui._dispatch(Command.play_card(id))
		await _frames(12)
		await _capture("12-board-flight.png")
		await create_timer(1.6).timeout
		await _capture("12-board-long.png")
		sim.state.flags.pending_review = true
		ui._render()
		await _frames(12)
		await _capture("12-choose-hand.png")
		ui._dispatch(Command.choose_review_card(-1))
		ui._set_pace(0)
		root.size = full_size
		sim._fire_event(&"arcadia_ev_bank_panic")
		ui._render()
		await _frames(10)
		_expect(ui._overlay_root.visible, "Event choices appear above the active hand")
		await _capture("13-event.png")

	var audio := SfxAudio.ensure(main)
	main.free()
	audio.free()
	await create_timer(0.15).timeout
	await _frames(2)
	print("UI SCREENSHOTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
