extends SceneTree

var failures := 0
var controller: GameController
var capture_directory := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture_directory = arg.trim_prefix("--capture=")
	call_deferred("_run")


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _prepare(scenario: StringName = &"arcadia") -> Simulation:
	controller.start_run(scenario)
	var sim := controller.simulation
	sim.apply_command(Command.choose_reward([]))
	sim.state.budget = 100
	sim.state.political_capital = 20
	return sim


func _row(rows: Array, id: StringName) -> Dictionary:
	for row: Dictionary in rows:
		if StringName(row["id"]) == id:
			return row
	return {}


func _test_comparison() -> void:
	var sim := _prepare()
	var before := ForecastChange.capture(sim)
	var flags := sim.state.flags.duplicate(true)
	var rng := sim.rng.snapshot().next_int(1_000_000)
	var hand := sim.state.hand.duplicate()
	ForecastChange.capture(sim)
	_expect(sim.state.flags == flags and sim.state.hand == hand and sim.rng.snapshot().next_int(1_000_000) == rng, "Comparison snapshot is read-only")
	sim.state.hand.append(&"starter_small_business")
	sim.apply_command(Command.play_card(&"starter_small_business"))
	var next := sim.forecast_next_turn()
	var change := ForecastChange.compare(sim, before, next, &"starter_small_business")
	var gdp := _row(change["rows"], &"gdp")
	_expect(is_equal_approx(gdp["before"], before["forecast"][&"gdp"]) and is_equal_approx(gdp["after"], sim.economy.value(next, &"gdp")), "GDP comparison uses before and after forecast values, not immediate delta")
	_expect(is_equal_approx(gdp["delta"], 0.512), "Small-business card improves the GDP forecast by its exact marginal effect")
	_expect(change["highlight"].has("potential") and change["highlight"].has("growth") and change["highlight"].has("next_gdp") and not change["highlight"].has("interest"), "Only affected graph nodes and their path are highlighted")
	_expect(change["term_changes"]["gdp"].has("term_growth"), "Local formula records the changed contribution")
	_expect(is_equal_approx(change["drivers"][0]["delta"], 0.4), "Potential growth driver is shown independently from predicted GDP")
	sim = _prepare()
	sim.resolver.resolve(Effect.from_dict({"kind": "apply_modifier", "params": {"scope": "special", "target": "replay", "duration": 1}}), sim.state, sim.rng)
	before = ForecastChange.capture(sim)
	sim.state.hand.append(&"arcadia_relief_dole")
	sim.apply_command(Command.play_card(&"arcadia_relief_dole"))
	change = ForecastChange.compare(sim, before, sim.forecast_next_turn(), &"arcadia_relief_dole")
	_expect(sim.state.cards_played_this_turn == 2 and change["name"] == "直接救济金", "Two counted plays form one before/after comparison for the manual card")
	var confidence_driver := false
	for driver: Dictionary in change["drivers"]:
		if driver["name"] == "当前信心":
			confidence_driver = is_equal_approx(driver["delta"], 14)
	_expect(confidence_driver, "Immediate double-play effect is included without double-attributing follow-up changes")
	sim = _prepare()
	before = ForecastChange.capture(sim)
	sim.state.hand.append(&"policy_procedural_motion")
	sim.apply_command(Command.play_card(&"policy_procedural_motion"))
	change = ForecastChange.compare(sim, before, sim.forecast_next_turn(), &"policy_procedural_motion")
	_expect(change["rows"].is_empty() and change["highlight"].is_empty(), "A resource-only card does not invent an economic forecast change")
	sim.apply_command(Command.end_turn())
	_expect(ForecastChange.compare(sim, before, sim.forecast_next_turn(), &"policy_procedural_motion").is_empty(), "Comparisons cannot cross turn boundaries")


func _check_waterfalls(sim: Simulation) -> void:
	var next := sim.forecast_next_turn()
	var flags := sim.state.flags.duplicate(true)
	var indicators := sim.state.indicators.duplicate(true)
	var rng := sim.rng.snapshot().next_int(1_000_000)
	for id in ["gdp", "inflation", "unemployment", "confidence"]:
		for all_terms in [true, false]:
			var data := EconomyWaterfall.build(sim, next, id, all_terms)
			var running := float(data["current"])
			var delta := 0.0
			for row: Dictionary in data["rows"]:
				if row["kind"] != "delta":
					continue
				_expect(is_equal_approx(running, row["from"]), "Waterfall bars start where the preceding bar ended")
				running += float(row["value"])
				delta += float(row["value"])
				_expect(is_equal_approx(running, row["to"]), "Floating bar endpoint represents the cumulative value")
				if not all_terms:
					_expect(not is_zero_approx(row["value"]), "Default chart omits zero contributions")
			_expect(is_equal_approx(running, data["future"]) and is_equal_approx(delta, data["delta"]), "Every chart bridges current to forecast exactly, including boundaries and triggers")
			_expect(is_equal_approx(data["future"], sim.economy.value(next, StringName(id))), "Final waterfall value comes from the real simulation forecast")
			_expect(data["unit"] == ("个百分点" if id in ["inflation", "unemployment"] else ("GDP" if id == "gdp" else "信心点")), "Contribution units distinguish rates from economic levels")
	_expect(sim.state.flags == flags and sim.state.indicators == indicators and sim.rng.snapshot().next_int(1_000_000) == rng, "Charts do not mutate economic values, queues, or randomness")


func _test_waterfalls() -> void:
	for scenario in [&"arcadia", &"example_country"]:
		_check_waterfalls(_prepare(scenario))
	var sim := _prepare()
	sim.state.indicators[&"confidence"] = 35
	sim.state.indicators[&"inflation"] = 12
	sim.state.indicators[&"unemployment"] = 18
	sim.state.budget = -10
	sim.state.turn = 24
	sim.state.turn_in_year = 8
	sim.state.year = 3
	sim.resolver.resolve(Effect.from_dict({"kind": "apply_modifier", "params": {"scope": "special", "target": "confidence_crash", "duration": -1}}), sim.state, sim.rng)
	sim._appoint_cabinet(&"arcadia_cab_labor")
	sim._appoint_cabinet(&"example_cabinet")
	_check_waterfalls(sim)
	var chart := EconomyWaterfall.build(sim, sim.forecast_next_turn(), "confidence")
	var found := false
	for row: Dictionary in chart["rows"]:
		if row["key"] == "later":
			found = is_equal_approx(row["value"], 1)
	_expect(found, "Vera appears as post-settlement net contribution, not a duplicated formula term")
	sim = _prepare()
	sim.state.indicators[&"confidence"] = 99.9
	sim.state.indicators[&"unemployment"] = 0.5
	sim.state.modifiers.append(Modifier.new(&"gdp_auto", Modifier.Op.ADD, 100, -1, &"测试", Modifier.SCOPE_COEFFICIENT))
	_check_waterfalls(sim)
	sim = _prepare()
	sim._appoint_cabinet(&"cabinet_rowan")
	sim.state.hand.append(&"arcadia_relief_dole")
	sim.apply_command(Command.play_card(&"arcadia_relief_dole"))
	_check_waterfalls(sim)


func _settle(ui: GameUI) -> void:
	while ui._flight_active or ui._pile_motion_active or ui._settlement_active:
		await process_frame
	for frame in 6:
		await process_frame


func _capture(name: String) -> void:
	if not capture_directory.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture_directory.path_join(name))


func _test_ui() -> void:
	var ui := GameUI.new()
	ui.theme = UiTheme.build()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	ui.setup(controller, &"arcadia")
	ui._dispatch(Command.choose_reward([]))
	await _settle(ui)
	_expect(ui._calculation_map.get_child_count() == 1, "No separate four-indicator shortcut row remains beneath the forecast")
	var preview := ui._calculation_map.open_button
	_expect(preview is DependencyThumbnail and preview.get_global_rect().end.x <= ui._decree_board.global_position.x, "The live graph fits in the left column")
	_expect(preview.global_position.y >= ui._growth_bar.get_global_rect().end.y, "Growth transmission sits below the indicators and their drivers")
	_check_table_space(ui)
	_expect(root.get_visible_rect().encloses(preview.get_global_rect()) and preview.size.x <= 310 and preview.node_rects.size() >= 5, "Thumbnail is compact, visible, and actually draws a small relationship graph")
	var thumbnail_point := preview.get_global_rect().get_center()
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = thumbnail_point
		click.global_position = thumbnail_point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		root.push_input(click, true)
	await _settle(ui)
	_expect(ui._calculation_map.overlay.visible and ui._calculation_map._focus == "" and ui._calculation_map._overview_charts.visible, "Clicking anywhere on the real thumbnail opens the full overview popup")
	ui._calculation_map.close_map()
	var preview_snapshot: Dictionary = preview.graph.duplicate(true)
	for id in ["gdp", "inflation", "unemployment", "confidence"]:
		_expect(ui._forecast.text.contains("[url=waterfall:" + id + "]"), "Each forecast indicator row links to its waterfall: %s" % id)
	for id in ["growth", "interest_rate", "budget", "political_capital"]:
		_expect(not ui._forecast.text.contains("[url=waterfall:" + id + "]"), "Rows without an indicator waterfall are not misleading links")
	# Exercise RichTextLabel's real metadata hit-testing, including wrapped rows.
	var details: Button = ui.find_child("ForecastDetails", true, false)
	_expect(not ui._forecast.is_visible_in_tree(), "Detailed figures start collapsed")
	details.button_pressed = true
	await _settle(ui)
	_expect(ui._forecast.is_visible_in_tree(), "Expanding the forecast exposes exact values")
	var gdp_offset := ui._forecast.get_parsed_text().find("国内生产总值")
	var line := ui._forecast.get_character_line(gdp_offset)
	var point := ui._forecast.global_position + Vector2(18, ui._forecast.get_line_offset(line) + ui._forecast.get_line_height(line) / 2)
	for pressed in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = point
		mouse.global_position = point
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = pressed
		root.push_input(mouse, true)
	await _settle(ui)
	_expect(ui._calculation_map.overlay.visible and ui._calculation_map._focus == "gdp" and ui._calculation_map.waterfall.visible, "Clicking the actual GDP forecast text opens its waterfall")
	ui._calculation_map.close_map()
	details.button_pressed = false
	ui._calculation_map.show_overview()
	await _settle(ui)
	var sim := controller.simulation
	sim.state.budget = 100
	sim.state.political_capital = 20
	sim.state.hand.assign([&"starter_small_business", &"starter_training", &"policy_agenda_sorting", &"arcadia_relief_dole"])
	ui._render()
	var before := ForecastChange.capture(sim)
	var preview_card: CardButton = ui._hand_box.get_child(0)
	preview_card.mouse_entered.emit()
	await _settle(ui)
	_expect(ui._forecast_change.visible and ui._forecast_change.data.is_empty(), "Preview is distinct from a committed comparison")
	_expect(ui._hover_next != null and sim.state.budget == 100 and sim.state.hand.size() == 4, "Hover forecasts without spending or playing the card")
	preview_card.mouse_exited.emit()
	_expect(not ui._forecast_change.visible and ui._hover_next == null, "Leaving restores the unplayed forecast")
	ui._hand_box.get_child(0).pressed.emit()
	await _settle(ui)
	_expect(ui._forecast_change.visible and ui._forecast_change.data["card_id"] == &"starter_small_business", "Actual hand-button path displays a comparison after its animation")
	_expect(preview.graph != preview_snapshot and preview._changed.has("growth"), "Thumbnail updates its values and changed-node highlights after a card play")
	var row := _row(ui._forecast_change.data["rows"], &"gdp")
	_expect(row["before"] == before["forecast"][&"gdp"], "Hand-button path captures forecast before dispatch, not after")
	var first := ui._forecast_change.data.duplicate(true)
	var builds := ui._forecast_build_count
	ui._render()
	var rendered_preview := preview.graph
	_expect(builds == ui._forecast_build_count and ui._forecast_change.data == first and preview.graph == rendered_preview, "Idle redraw never recomputes the preview or resets the last card comparison")
	await _capture("fincard-card-forecast-comparison.png")
	ui._calculation_map.open_map()
	await _settle(ui)
	_expect(ui._calculation_map.canvas._highlight.has("growth") and ui._calculation_map.canvas._highlight.has("next_gdp") and not ui._calculation_map.canvas._highlight.has("interest"), "Graph highlights only this play's changed nodes")
	var combined := ui._calculation_map
	_expect(combined._overview_charts.visible and combined.mini_waterfalls.size() == 4, "Overview always presents four miniature charts together")
	var previous_x := -1.0
	for id: String in ["gdp", "inflation", "unemployment", "confidence"]:
		var mini: ContributionWaterfall = combined.mini_waterfalls[id]
		_expect(mini.get_global_rect().position.y >= combined._viewport.get_global_rect().end.y and mini.global_position.x > previous_x, "Miniature charts are ordered side by side below the relationship map")
		previous_x = mini.global_position.x
		_expect(root.get_visible_rect().encloses(mini.get_global_rect()), "Miniature chart remains fully inside the overview")
		_expect(is_equal_approx(mini.data["future"], sim.economy.value(sim.forecast_next_turn(), StringName(id))), "Miniature values use the current live prediction")
	await _capture("fincard-overview-four-waterfalls.png")
	var mini_point: Vector2 = combined.mini_waterfalls["inflation"].get_global_rect().get_center()
	for pressed in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.position = mini_point
		mouse.global_position = mini_point
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = pressed
		root.push_input(mouse, true)
	await _settle(ui)
	_expect(combined._focus == "inflation" and combined.waterfall.visible and not combined._overview_charts.visible and not combined._dragging, "Clicking a miniature opens its full chart without starting a drag")
	combined.open_button.pressed.emit()
	await _settle(ui)
	_expect(combined._focus == "" and combined._overview_charts.visible and combined.canvas.visible, "Relationship-map entry always returns to the combined overview")
	ui._calculation_map.close_map()
	ui._dispatch(Command.play_card(&"starter_training"))
	await _settle(ui)
	_expect(ui._forecast_change.data["card_id"] == &"starter_training", "Next card replaces, rather than accumulates, the comparison")
	ui._dispatch(Command.play_card(&"not_in_hand"))
	_expect(ui._forecast_change.data["card_id"] == &"starter_training", "Rejected commands do not erase the last valid comparison")
	ui._dispatch(Command.play_card(&"policy_agenda_sorting"))
	await _settle(ui)
	_expect(not ui._pending_forecast_change.is_empty() and ui._forecast_change.visible and ui._forecast_change.data.is_empty(), "Discard-and-draw card waits for choice instead of showing a guessed forecast")
	_expect(preview.disabled and preview.graph["nodes"].is_empty(), "Thumbnail clears stale predictions while a required choice is pending")
	ui._dispatch(Command.choose_discard_card(0))
	await _settle(ui)
	_expect(ui._pending_forecast_change.is_empty() and ui._forecast_change.data["card_id"] == &"policy_agenda_sorting", "Finishing the card's choice completes its original before/after comparison")
	_expect(not preview.disabled and not preview.graph["nodes"].is_empty(), "Thumbnail recovers after finishing a card's required choice")
	sim._gain_aid(&"arcadia_aid_fireside")
	ui._dispatch(Command.use_aid(&"arcadia_aid_fireside"))
	await _settle(ui)
	_expect(not ui._forecast_change.visible and ui._forecast_change.data.is_empty(), "Later aid changes are never attributed to the last card")
	ui._dispatch(Command.play_card(&"starter_small_business"))
	await _settle(ui)
	ui._dispatch(Command.end_turn())
	await _settle(ui)
	_expect(not ui._forecast_change.visible and ui._calculation_map.canvas._highlight.is_empty(), "Turn end clears stale comparison and graph highlights")
	# A mixed-sign example demonstrates actual floating contribution bars.
	sim.state.indicators[&"confidence"] = 45
	sim.state.indicators[&"inflation"] = 5
	sim.state.indicators[&"unemployment"] = 8
	sim.economy.refresh_derived(sim.state)
	ui._render()
	var view := ui._calculation_map
	ui._forecast.meta_clicked.emit("waterfall:confidence")
	await _settle(ui)
	_expect(view.waterfall.visible and not view.canvas.visible and view.waterfall.data["title"] == "信心", "Metric shortcut opens a true graphical waterfall, not another table")
	_expect(view.waterfall._rects.size() == view.waterfall.data["rows"].size(), "Every contribution is drawn with a hoverable row")
	await _capture("fincard-confidence-waterfall.png")
	view._graph_button.pressed.emit()
	await _settle(ui)
	_expect(view.canvas.visible and not view.waterfall.visible, "Local dependency graph remains accessible alongside the waterfall")
	view._chart_button.pressed.emit()
	await _settle(ui)
	_expect(view.waterfall.visible and not view.canvas.visible, "Chart toggle returns to the contribution waterfall")
	var original_size := root.size
	root.size = Vector2i(1280, 800)
	await _settle(ui)
	_expect(root.get_visible_rect().encloses(view._viewport.get_global_rect()), "Waterfall viewport remains inside a smaller window")
	view.show_overview()
	await _settle(ui)
	_expect(view.canvas.visible and not view.waterfall.visible and view._focus == "", "Return to overview restores the uncluttered growth backbone")
	for mini: ContributionWaterfall in view.mini_waterfalls.values():
		_expect(root.get_visible_rect().encloses(mini.get_global_rect()) and mini.size.x >= 250, "All four compact waterfalls remain visible in the 1280-wide overview")
	await _capture("fincard-overview-four-waterfalls-compact.png")
	view.close_map()
	ui._sidebar_button.button_pressed = true
	await _settle(ui)
	_expect(root.get_visible_rect().encloses(preview.get_global_rect()) and ui._played_table.get_parent().size.x >= CardTable.CARD_SIZE.x, "Narrow layout with the log open keeps thumbnail and a playable card table visible")
	_expect(preview.get_global_rect().end.x <= ui._decree_board.global_position.x and not preview.get_global_rect().intersects(ui._hand_scroll.get_global_rect()), "The sidebar thumbnail stays clear of the hand and table")
	_check_table_space(ui)
	await _capture("fincard-thumbnail-compact.png")
	ui._goal_button.button_pressed = true
	await _settle(ui)
	var sidebar := ui.find_child("EconomySidebar", true, false) as ScrollContainer
	_expect(sidebar.get_global_rect().encloses(ui._goal_section.get_global_rect()), "Expanding goals reveals them even below the chart")
	ui._goal_button.button_pressed = false
	root.size = original_size
	ui.free()
	await process_frame


func _check_table_space(ui: GameUI) -> void:
	var board := ui._decree_board.get_global_rect()
	var plot := ui._gdp_timeline.get_global_rect()
	_expect(is_equal_approx(board.position.x, plot.position.x) and is_equal_approx(board.size.x, plot.size.x), "Chart spans the entire board")
	_expect(board.end.y + 6 <= plot.position.y and plot.end.y < ui._hand_scroll.global_position.y, "Board, timeline and hand have independent, separated rows")
	_expect(plot.size.x >= 1000 and plot.size.y >= 90, "The growth curve retains a legible drawing area")


func _run() -> void:
	controller = GameController.new()
	controller.seed_value = 7
	root.add_child(controller)
	controller.rules["random_event_chance"] = 0
	_test_comparison()
	_test_waterfalls()
	await _test_ui()
	controller.free()
	await create_timer(0.35).timeout
	print("FORECAST VISUALIZATION TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
