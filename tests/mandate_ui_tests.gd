extends SceneTree

var failures := 0
var capture := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture=") and DisplayServer.get_name() != "headless":
			capture = arg.trim_prefix("--capture=")
	_run.call_deferred()


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _inspect(file: String) -> void:
	for i in 10:
		await process_frame
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		_expect(root.get_texture().get_image().save_png(capture.path_join(file + ".png")) == OK, "Write " + file)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var main = load("res://presentation/main.tscn").instantiate()
	root.add_child(main)
	main.controller.rules.random_event_chance = 0.0
	main._on_start_requested(&"arcadia")
	var ui: GameUI = main._screen
	ui._dispatch(Command.choose_reward([]))
	while ui._pile_motion_active:
		await process_frame
	var sim := ui.controller.simulation
	var s := sim.state
	_expect("40" in ui._goal_button.text, "First-term target is the review")
	s.turn = 40
	s.year = 5
	s.turn_in_year = 8
	s.flags.recovery_route = &"construction"
	s.indicators.gdp = 320.0
	s.indicators.unemployment = 4.0
	s.indicators.confidence = 80.0
	sim.apply_command(Command.end_turn())
	ui._render()
	await _inspect("review")
	var summary := ui._overlay_box.find_child("ReviewSummary", true, false) as RichTextLabel
	_expect(summary != null and "公共建设" in summary.text and "终审" in summary.text, "Review explains the new targets")
	sim.apply_command(Command.resolve_event(-1))
	for i in 3:
		if not s.pending_rewards.is_empty():
			sim.apply_command(Command.choose_reward([]))
	sim.apply_command(Command.resolve_event(0))
	ui._render()
	ui._toggle_sidebar(true)
	var history := ui.find_child("ChronicleToggle", true, false) as Button
	history.button_pressed = true
	ui._goal_button.button_pressed = true
	await _inspect("chronicle")
	_expect("腾飞" in ui._goal_button.text and "56" in ui._goal_button.text, "The new goal is visible")
	_expect(ui._chronicle.is_visible_in_tree() and "复苏报告末页" in ui._chronicle.text and "腾飞授权" not in ui._chronicle.text and not ui._log.visible, "Review remains in the journal")
	ui._combo_bar.show_payout(&"after_construction_boom_cable", "+16")
	_expect(ui._combo_bar._payout.text == "跨海送电  GDP +16", "Late projects show the resolved payout")
	history.button_pressed = false
	ui._goal_button.button_pressed = false
	ui._toggle_sidebar(false)
	s.turn = 55
	s.year = 7
	s.turn_in_year = 7
	sim._schedule_event()
	ui._render()
	await _inspect("motion")
	var last := ui._overlay_box.get_child(-1) as Button
	_expect(last != null and last.disabled and "渡船阅览室" in last.tooltip_text and "锁定" not in last.text and last.find_child("ChoiceLock", true, false) != null, "Locked final motion explains prerequisites")
	var audio := SfxAudio.ensure(main)
	main.free()
	audio.free()
	await create_timer(0.15).timeout
	print("MANDATE UI TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(int(failures != 0))
