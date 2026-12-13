extends SceneTree

var failures := 0
var capture := ""
var ui: GameUI
var sim: Simulation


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


func _idle() -> void:
	var until := Time.get_ticks_msec() + 8000
	while (ui._flight_active or ui._pile_motion_active or ui._settlement_active) and Time.get_ticks_msec() < until:
		await process_frame
	_expect(not ui._flight_active and not ui._pile_motion_active and not ui._settlement_active, "Animations must release input")
	for frame in 6:
		await process_frame


func _play(id: StringName) -> Dictionary:
	sim.state.hand.append(id)
	var events := sim.apply_command(Command.play_card(id))
	var plays := EffectFeedback.batches(events, sim, ui.controller.labels)
	_expect(plays.size() == 1, "Expected a single resolved play for %s" % id)
	return plays[0]


func _run() -> void:
	var main = load("res://presentation/main.tscn").instantiate()
	root.add_child(main)
	main.controller.rules["random_event_chance"] = 0.0
	main._on_start_requested(&"arcadia")
	ui = main._screen
	ui._dispatch(Command.choose_reward([]))
	await _idle()
	sim = main.controller.simulation
	sim.state.budget = 120
	sim.state.political_capital = 30
	_expect(_play(&"starter_small_business")["sources"].is_empty(), "An ordinary investment has no chain")
	_play(&"starter_infrastructure")
	_play(&"policy_procedural_motion")
	_play(&"starter_small_business")
	sim.state.hand.assign([&"investment_industrial_cluster", &"policy_combo_momentum", &"starter_training"])
	ui._render()
	await _idle()
	var before := sim.economy.coefficient(sim.state, &"gdp_auto")
	var first: CardButton = ui._hand_box.get_child(0)
	first.pressed.emit()
	if not capture.is_empty():
		# Use --fixed-fps 30 for a real-time preview of the landing through payout.
		for i in 66:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(capture.path_join("cluster-%02d.jpg" % i), 0.96)
			if i == 14:
				_check_cluster()
	else:
		await _idle()
		_check_cluster()
		await create_timer(1.9).timeout
	_expect(is_equal_approx(sim.economy.coefficient(sim.state, &"gdp_auto"), before + 1.2), "Animation never applies the scaled growth twice")
	_expect(ui._impact_layer.get_child_count() == 0 and ui._effect_feedback.get_child_count() == 0, "No residual chain, number or stamp")
	var extension := _play(&"investment_project_extension")
	_expect(extension["sources"].keys() == [1, 2, 4, 5], "Extensions use the specific projects actually extended")
	_expect(extension["cues"][0]["text"] == "+1 回合", "An extension is time, not another grant of growth")
	var refund := _play(&"route_construction_project_returns")
	_expect(refund["sources"].keys() == [1, 2] and refund["cues"][0]["text"] == "+4", "Capped refund stops after two investments")
	var multiplier := _play(&"policy_stimulus_multiplier")
	_expect(multiplier["sources"].keys() == [3, 7], "Only previous policies fuel the multiplier")
	root.size = Vector2i(1280, 720)
	sim.state.hand.assign([&"route_construction_joint_acceptance", &"starter_infrastructure", &"policy_combo_momentum"])
	ui._render()
	await _idle()
	ui._dispatch(Command.play_card(&"route_construction_joint_acceptance"))
	await _idle()
	ui._hand_box.get_child(0).pressed.emit()
	_expect(ui._flight_target.get_meta("play_order") == 10, "Manual flight lands before its automatic duplicate")
	await _idle()
	var chain = ui._impact_layer.get_node_or_null("ChainFeedback")
	_expect(chain != null and chain._target == ui._played_table._cards[10] and chain._sources == [ui._played_table._cards[8], ui._played_table._cards[9]], "Repeat links the consumed status card and manual play to the free copy")
	_expect(ui._played_table._cards[9].visible and ui._played_table._cards[10].visible, "Both copies are visible")
	if not capture.is_empty():
		await create_timer(0.36).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture.path_join("repeat-small.png"))
	ui._hand_box.get_child(0).pressed.emit()
	await _idle()
	_expect(sim.state.cards_played_this_turn == 12, "An immediate follow-up works while the previous chain fades")
	ui._dispatch(Command.end_turn())
	_expect(ui._impact_layer.get_child_count() == 0 and ui._effect_feedback.get_child_count() == 0, "Settlement clears pending bursts")
	await _idle()
	var audio := SfxAudio.ensure(main)
	main.free()
	audio.free()
	await process_frame
	print("CHAIN FEEDBACK TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)


func _check_cluster() -> void:
	var chain = ui._impact_layer.get_node_or_null("ChainFeedback")
	_expect(chain != null and chain.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Feedback appears without taking input")
	if chain != null:
		var cards := ui._played_table._cards
		_expect(chain._sources == [cards[0], cards[1], cards[3]], "Duplicate projects contribute separately; the unrelated policy stays quiet")
		_expect(chain._target == cards[4], "Cluster is the receiver, not one of its own sources")
