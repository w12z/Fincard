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
	sim.state.budget = 50
	sim.state.political_capital = 20
	return sim


func _find(nodes: Array, key: String) -> Dictionary:
	for node: Dictionary in nodes:
		if node["key"] == key:
			return node
	for node: Dictionary in nodes:
		var found := _find(node["children"], key)
		if not found.is_empty():
			return found
	return {}


func _check_sums(nodes: Array) -> void:
	for node: Dictionary in nodes:
		var count := 0
		var sum := 0.0
		for child: Dictionary in node["children"]:
			if not child.get("context", false):
				count += 1
				sum += float(child["value"])
		if count > 0:
			_expect(is_equal_approx(sum, float(node["value"])), "Children sum to the displayed total: %s (%s / %s)" % [node["key"], sum, node["value"]])
		_check_sums(node["children"])


func _check(sim: Simulation) -> Array[Dictionary]:
	var indicators := sim.state.indicators.duplicate(true)
	var flags := sim.state.flags.duplicate(true)
	var deck := sim.state.deck.duplicate()
	var hand := sim.state.hand.duplicate()
	var discard := sim.state.discard.duplicate()
	var budget := sim.state.budget
	var political := sim.state.political_capital
	var rng := sim.rng.snapshot().next_int(1_000_000)
	var modifier_data: Array = []
	for modifier in sim.state.modifiers:
		modifier_data.append([modifier.remaining_turns, modifier.stacks, modifier.data.duplicate(true)])
	var next := sim.forecast_next_turn()
	var nodes := EconomyCalculation.branches(sim, next)
	var graph := EconomyDependencyGraph.build(sim, next)
	var ids := {}
	for node: Dictionary in graph["nodes"]:
		ids[node["id"]] = true
		_expect(node["id"] not in ["budget", "next_budget", "political", "political_capital", "annual_income"] and node["kind"] != "resource", "The diagram excludes budget, political points and fiscal transitions")
		for id in [&"gdp", &"inflation", &"unemployment", &"confidence"]:
			if node["id"] == "next_" + String(id):
				var expected := TextFormatter.fmt(sim.economy.value(next, id)) + ("%" if id in [&"inflation", &"unemployment"] else "")
				_expect(node["value"] == expected, "Simplifying the diagram preserves the actual economic forecast")
	for edge: Dictionary in graph["edges"]:
		_expect(ids.has(edge["from"]) and ids.has(edge["to"]), "Removing fiscal nodes leaves no dangling connections")
	_check_sums(nodes)
	for node in nodes:
		if node.has("indicator"):
			var id := StringName(node["indicator"])
			var future := sim.economy.value(next, id) if id not in [&"budget", &"political_capital"] else float(next.budget if id == &"budget" else next.political_capital)
			_expect(is_equal_approx(future, float(node["future"])) and is_equal_approx(future - float(node["current"]), float(node["value"])), "Tree final value and delta match authoritative forecast: %s" % id)
	_expect(sim.state.indicators == indicators and sim.state.flags == flags and sim.state.budget == budget and sim.state.political_capital == political, "Breakdown never mutates live values or trigger flags")
	_expect(sim.state.deck == deck and sim.state.hand == hand and sim.state.discard == discard and sim.rng.snapshot().next_int(1_000_000) == rng, "Breakdown never draws live cards or consumes live RNG")
	for index in sim.state.modifiers.size():
		var modifier: Modifier = sim.state.modifiers[index]
		_expect([modifier.remaining_turns, modifier.stacks, modifier.data] == modifier_data[index], "Breakdown never advances modifier durations or replay queues")
	_expect(EconomyForecast.from_state(sim, controller.labels, next, false) == EconomyForecast.text(sim, controller.labels, false), "Summary reuses the same forecast snapshot without changing output")
	return nodes


func _test_arithmetic() -> void:
	for scenario in [&"arcadia", &"example_country"]:
		var sim := _prepare(scenario)
		var nodes := _check(sim)
		_expect(not _find(nodes, "growth_now").is_empty() and not _find(nodes, "growth_next").is_empty(), "Current settlement and next-turn growth are separate")
		var growth := sim.economy.coefficient(sim.state, &"gdp_auto") + sim.economy.value(sim.state, &"confidence") / 100.0 - sim.economy.value(sim.state, &"interest_rate") / 10.0
		_expect(is_equal_approx(float(_find(nodes, "growth_now")["value"]), growth), "Baseline growth terms match effective inputs")
	var sim := _prepare()
	sim.state.indicators[&"confidence"] = 30
	sim.state.indicators[&"inflation"] = 12
	sim.state.indicators[&"unemployment"] = 18
	sim.state.budget = -10
	sim.state.turn = 24
	sim.state.turn_in_year = 8
	sim.state.year = 3
	sim.resolver.resolve(Effect.from_dict({"kind": "apply_modifier", "params": {"scope": "special", "target": "confidence_crash", "duration": -1}}), sim.state, sim.rng)
	sim._appoint_cabinet(&"arcadia_cab_agriculture")
	sim.state.modifiers.append(Modifier.new(&"u_revert", Modifier.Op.ADD, 0.02, -1, &"劳工权利法", Modifier.SCOPE_COEFFICIENT))
	var nodes := _check(sim)
	_expect(is_equal_approx(float(_find(_find(nodes, "confidence")["children"], "low")["value"]), -1.0), "Low-confidence spiral shows the halved actual penalty")
	_expect(is_equal_approx(float(_find(nodes, "deficit")["value"]), -2.0), "Deficit penalty is shown independently")
	_expect(not _find(nodes, "anchor").is_empty() and not _find(nodes, "extra").is_empty(), "Acquired reversion coefficients have their own branches")
	sim = _prepare()
	sim.state.indicators[&"confidence"] = 99.9
	sim.state.indicators[&"unemployment"] = 0.5
	sim.state.modifiers.append(Modifier.new(&"gdp_auto", Modifier.Op.ADD, 100, -1, &"增长测试", Modifier.SCOPE_COEFFICIENT))
	nodes = _check(sim)
	_expect(is_equal_approx(float(_find(nodes, "growth_now")["value"]), 8.0), "Growth cap is reflected in the calculation")
	_expect(not _find(_find(nodes, "confidence")["children"], "bounds").is_empty(), "Confidence clamp is not attributed to cabinet effects")
	sim = _prepare()
	sim.state.indicators[&"inflation"] = -4
	sim.state.modifiers.append(Modifier.new(&"gdp_auto", Modifier.Op.MUL, 1.5, 1, &"乘法来源", Modifier.SCOPE_COEFFICIENT))
	sim.state.modifiers.append(Modifier.new(&"interest_rate", Modifier.Op.ADD, -100, 1, &"降息来源"))
	nodes = _check(sim)
	_expect(float(_find(_find(nodes, "growth_now")["children"], "low")["value"]) < 0, "Deflation contributes its own growth drag")


func _test_later_stages() -> void:
	var sim := _prepare()
	sim.state.turn = 8
	sim.state.turn_in_year = 8
	sim.state.budget = 11
	sim._appoint_cabinet(&"example_cabinet")
	sim._appoint_cabinet(&"arcadia_cab_fed")
	sim._appoint_cabinet(&"arcadia_cab_labor")
	sim._appoint_cabinet(&"arcadia_cab_treasury")
	var nodes := _check(sim)
	_expect(float(_find(nodes, "retention")["value"]) == -6 and float(_find(nodes, "annual_income")["value"]) == 38, "Annual rounding and the treasury minister's eight extra budget are explicit")
	_expect(float(_find(_find(nodes, "budget")["children"], "later")["value"]) == 1, "Irene's budget trigger is separate from annual income")
	_expect(float(_find(_find(nodes, "confidence")["children"], "later")["value"]) == 1, "Vera's confidence is separate from the economic equation")
	_expect(_find(_find(nodes, "confidence")["children"], "cabinet_example_cabinet_0").is_empty(), "Budget-only cabinet is not attributed to confidence")
	sim = _prepare()
	sim._appoint_cabinet(&"cabinet_rowan")
	sim.state.hand.append(&"arcadia_relief_dole")
	sim.apply_command(Command.play_card(&"arcadia_relief_dole"))
	nodes = _check(sim)
	_expect(float(_find(_find(nodes, "confidence")["children"], "later")["value"]) == 7, "Last-card automatic play is included only in later settlement")
	sim = _prepare()
	sim.state.turn = 40
	sim.state.flags.recovery_route = &"employment"
	sim._check_end_conditions()
	sim.state.turn = 56
	sim.state.turn_in_year = 8
	sim.state.year = 7
	nodes = _check(sim)
	_expect(_find(nodes, "growth_next").is_empty() and float(_find(nodes, "political_capital")["value"]) == 0, "A final settlement does not invent next-turn resets")


func _test_supply_settlement() -> void:
	var sim := _prepare()
	for id in ["construction_repayment", "completion_supply"]:
		sim.resolver.resolve(Effect.from_dict({"kind": "apply_modifier", "params": {"scope": "special", "target": id, "duration": -1}}), sim.state, sim.rng)
	sim.state.turn = 8
	sim.state.turn_in_year = 8
	sim.state.hand.append(&"starter_infrastructure")
	sim.apply_command(Command.play_card(&"starter_infrastructure"))
	sim.state.modifiers.back().remaining_turns = 1
	sim.state.indicators.inflation = 8.0
	sim.state.budget = 0
	var nodes := _check(sim)
	var budget: Array = _find(nodes, "budget").children
	_expect(_find(budget, "construction_repayment").get("value") == 2, "Completion proceeds precede annual retention")
	_expect(_find(budget, "retention").get("value") == -1 and _find(budget, "later").is_empty(), "Only one of the two repaid budget carries over")
	_expect(is_equal_approx(_find(nodes, "completion_supply").get("value", 0.0), -0.25), "Cooling is attributed to the completed project")
	sim._appoint_cabinet(&"cabinet_pier")
	nodes = _check(sim)
	budget = _find(nodes, "budget").children
	_expect(_find(budget, "cabinet_pier").get("value") == 1 and _find(budget, "retention").get("value") == -2, "The cabinet's contribution is also subject to retention")
	sim = _prepare()
	sim.resolver.resolve(Effect.from_dict({"kind": "apply_modifier", "params": {"scope": "special", "target": "fiscal_reserve", "duration": -1}}), sim.state, sim.rng)
	sim.state.played_cards_this_turn.assign([&"starter_training", &"combo_fiscal_manifest", &"starter_training", &"policy_procedural_motion"])
	sim.state.indicators.inflation = 8.0
	sim.state.budget = 6
	nodes = _check(sim)
	_expect(is_equal_approx(_find(nodes, "fiscal_reserve").get("value", 0.0), -0.4), "The reserve names its cooling contribution")
	sim.state.budget = 5
	_expect(_find(_check(sim), "fiscal_reserve").is_empty(), "No reserve credit below the budget threshold")


func _settle(ui: GameUI) -> void:
	while ui._pile_motion_active or ui._settlement_active or ui._flight_active:
		await process_frame
	for frame in 5:
		await process_frame


func _edge_exists(graph: Dictionary, from: String, to: String) -> bool:
	for edge: Dictionary in graph["edges"]:
		if edge["from"] == from and edge["to"] == to:
			return true
	return false


func _check_layout(graph: Dictionary) -> void:
	var ids := {}
	var rects: Array[Rect2] = []
	for node: Dictionary in graph["nodes"]:
		ids[node["id"]] = true
		_expect(Rect2(Vector2.ZERO, graph["size"]).encloses(node["rect"]), "Nodes fit the diagram's logical canvas")
		for rect in rects:
			_expect(not rect.intersects(node["rect"]), "Diagram nodes must not overlap")
		rects.append(node["rect"])
	for edge: Dictionary in graph["edges"]:
		_expect(ids.has(edge["from"]) and ids.has(edge["to"]), "All diagram connections have endpoints")
		var source := _find_graph_node(graph, edge["from"])
		var destination := _find_graph_node(graph, edge["to"])
		var points := DependencyCanvas.connection_points(edge, source["rect"], destination["rect"])
		for node: Dictionary in graph["nodes"]:
			if node["id"] in [edge["from"], edge["to"]]:
				continue
			var rect: Rect2 = node["rect"]
			for index in range(1, points.size()):
				_expect(not _segment_hits_rect(points[index - 1], points[index], rect), "Connections avoid unrelated nodes: %s → %s / %s" % [edge["from"], edge["to"], node["id"]])
			if edge.has("label_rect"):
				_expect(not edge["label_rect"].intersects(rect), "Connection labels do not overlap nodes")


func _segment_hits_rect(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for index in 4:
		if Geometry2D.segment_intersects_segment(a, b, corners[index], corners[(index + 1) % 4]) != null:
			return true
	return rect.has_point(a) or rect.has_point(b)


func _test_views() -> void:
	var sim := _prepare()
	var next := sim.forecast_next_turn()
	var overview := EconomyDependencyGraph.build(sim, next)
	_expect(overview["nodes"].size() <= 9, "Default overview has only the growth backbone and four results")
	_expect(_find_graph_node(overview, "growth_next").is_empty() and _find_graph_node(overview, "drag").is_empty(), "Feedback and zero price drag are hidden by default")
	_check_layout(overview)
	var contribution_sum := 0.0
	var labels: Array[Rect2] = []
	for edge: Dictionary in overview["edges"]:
		_expect(edge.has("label") and edge.has("effect") and edge.has("via"), "Overview connections carry actual contributions and explicit routes")
		if edge["to"] == "growth":
			contribution_sum += float(edge["effect"])
		for rect in labels:
			_expect(not rect.intersects(edge["label_rect"]), "Contribution labels are separated into non-overlapping lanes")
		labels.append(edge["label_rect"])
	_expect(is_equal_approx(contribution_sum, float(sim.economy.derived[&"growth"].call(sim.state, sim.economy))), "Input connection contributions sum to the authoritative growth rate")
	_expect(DependencyCanvas.effect_color(1) != DependencyCanvas.effect_color(-1), "Increasing and decreasing values have distinguishable link colors")
	for focus in ["growth", "gdp", "inflation", "unemployment", "confidence"]:
		for all_terms in [true, false]:
			var graph := EconomyDependencyGraph.build(sim, next, focus, all_terms)
			_check_layout(graph)
			_expect(_find_graph_node(graph, "potential").is_empty() and _find_graph_node(graph, "next_gdp").is_empty(), "Local view removes unrelated overview nodes rather than dimming them")
			var total := _find_graph_node(graph, "total")
			var branch := _find(EconomyCalculation.branches(sim, next), "growth_now" if focus == "growth" else focus)
			var expected := TextFormatter.fmt(branch["value"]) + "%" if focus == "growth" else TextFormatter.signed(branch["value"])
			_expect(total["value"] == expected, "Local contribution sum matches authoritative calculation")
			var sum := 0.0
			for node: Dictionary in graph["nodes"]:
				sum += float(node.get("contribution", 0.0))
			_expect(is_equal_approx(sum, float(branch["value"])), "Visible contribution values sum to the exact formula total")
	var sparse := EconomyDependencyGraph.build(sim, next, "confidence")
	var full := EconomyDependencyGraph.build(sim, next, "confidence", true)
	_expect(full["nodes"].size() > sparse["nodes"].size(), "Show-all restores zero contribution formulas")
	_expect(not _find_graph_node(full, "term_low").is_empty() and _find_graph_node(sparse, "term_low").is_empty(), "Inactive low-confidence spiral is hidden until requested")
	var feedback := EconomyDependencyGraph.build(sim, next, "", false, true)
	_expect(_edge_exists(feedback, "next_confidence", "growth_next") and _edge_exists(feedback, "next_inflation", "growth_next"), "Optional feedback has explicit next-round dependencies")
	_check_layout(feedback)
	sim.state.indicators[&"inflation"] = 10
	next = sim.forecast_next_turn()
	_expect(not _find_graph_node(EconomyDependencyGraph.build(sim, next), "drag").is_empty(), "Nonzero price drag becomes visible without toggling show-all")
	_check_layout(EconomyDependencyGraph.build(sim, next, "", true, true))
	sim.state.indicators[&"confidence"] = 30
	sim.state.indicators[&"unemployment"] = 15
	sim.state.budget = -10
	sim._appoint_cabinet(&"arcadia_cab_labor")
	next = sim.forecast_next_turn()
	_check_layout(EconomyDependencyGraph.build(sim, next, "confidence", true))
	sim.state.modifiers.append(Modifier.new(&"gdp_auto", Modifier.Op.ADD, 100, -1, &"增长上限测试", Modifier.SCOPE_COEFFICIENT))
	next = sim.forecast_next_turn()
	_check_layout(EconomyDependencyGraph.build(sim, next, "", true, true))


func _find_graph_node(graph: Dictionary, id: String) -> Dictionary:
	for node: Dictionary in graph["nodes"]:
		if node["id"] == id:
			return node
	return {}


func _test_ui() -> void:
	var ui := GameUI.new()
	ui.theme = UiTheme.build()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	ui.setup(controller, &"arcadia")
	ui._dispatch(Command.choose_reward([]))
	await _settle(ui)
	var view := ui._calculation_map
	_expect(view.open_button.get_global_rect().end.x <= ui._decree_board.global_position.x, "The live graph belongs in the economy sidebar")
	_expect(not view.overlay.visible and not view.open_button.disabled, "Diagram starts as an entry, not a cramped sidebar table")
	view.open_button.pressed.emit()
	await _settle(ui)
	_expect(view.overlay.visible and view._viewport.size.x > root.size.x * 0.85 and view._viewport.size.y > root.size.y * 0.25, "Overview reserves the upper canvas for the dependency graph")
	_expect(view._overview_charts.visible and view.mini_waterfalls.size() == 4 and view._overview_charts.global_position.y >= view._viewport.get_global_rect().end.y, "Four miniature waterfalls occupy the lower half of the overview")
	var graph := view.canvas.graph
	for source in ["potential", "confidence", "interest"]:
		_expect(_edge_exists(graph, source, "growth"), "Shared growth dependencies are drawn as connected nodes: %s" % source)
	for result in ["next_gdp", "next_inflation", "next_unemployment", "next_confidence"]:
		_expect(_edge_exists(graph, "growth", result), "Growth branches to all dependent results: %s" % result)
	_check_layout(graph)
	var builds := ui._forecast_build_count
	var card: Button = view.canvas.cards["growth"]
	ui._render()
	_expect(builds == ui._forecast_build_count and card == view.canvas.cards["growth"], "Idle redraw reuses the graph")
	view.canvas.cards["interest"].pressed.emit()
	_expect(view._detail_scroll.visible and view._detail.plain_text.contains("÷"), "Clicking an input opens its formula detail, not extra permanent nodes")
	view.canvas.cards["next_confidence"].pressed.emit()
	_expect(view.waterfall.visible and not view.canvas.visible, "Clicking an indicator opens the contribution waterfall by default")
	view._graph_button.pressed.emit()
	_expect(view._focus == "confidence" and view._back_button.visible and not view.canvas.cards.has("next_gdp"), "Clicking a result replaces overview with its local dependencies")
	view.canvas.cards["term_growth"].pressed.emit()
	_expect(view._detail_scroll.visible and view._detail.plain_text.contains("增长"), "Clicking a contribution reveals its numeric substitution")
	view._show_all.button_pressed = true
	_expect(view.canvas.cards.has("term_low"), "Show-all restores zero terms inside local view")
	view._back_button.pressed.emit()
	_expect(view._focus == "" and view.canvas.cards.has("growth") and not view._detail_scroll.visible, "Return to overview removes local nodes and details")
	view._feedback.button_pressed = true
	_expect(view.canvas.cards.has("growth_next"), "Feedback is explicitly opt-in")
	view._feedback.button_pressed = false
	view._show_all.button_pressed = false
	var zoom := view._zoom
	view._set_zoom(zoom * 1.2, view._viewport.size / 2)
	_expect(view._zoom > zoom, "The large map can be zoomed for readable formulas")
	view.fit_map()
	var before := view.canvas.cards["growth"].tooltip_text as String
	view.close_map()
	var sim := controller.simulation
	sim.state.hand.append(&"starter_small_business")
	sim.state.budget = 100
	sim.state.political_capital = 20
	ui._dispatch(Command.play_card(&"starter_small_business"))
	await _settle(ui)
	_expect(view.canvas.cards["growth"].tooltip_text != before and view.canvas.cards["potential"].tooltip_text.contains("小企业扶持"), "Card play refreshes shared growth and its modifier sources")
	view.open_map()
	await _settle(ui)
	_expect(view.overlay.z_index > ui._played_table.z_index, "Game cards cannot draw over the graph modal")
	if not capture_directory.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture_directory.path_join("fincard-dependency-map.png"))
		view.canvas.cards["next_confidence"].pressed.emit()
		view._graph_button.pressed.emit()
		await _settle(ui)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture_directory.path_join("fincard-dependency-map-focused.png"))
	var original_size := root.size
	root.size = Vector2i(1280, 800)
	await _settle(ui)
	_expect(root.get_visible_rect().encloses(view._viewport.get_global_rect()), "Map viewport fits smaller windows")
	view.close_map()
	_expect(root.get_visible_rect().encloses(ui._end_turn_button.get_global_rect()), "Closing the map restores accessible turn controls")
	root.size = original_size
	sim._fire_event(&"arcadia_ev_inequality")
	ui._render()
	_expect(view.open_button.disabled and view.canvas.graph["nodes"].is_empty() and not view.overlay.visible, "Unresolved choices cannot show a stale diagram")
	ui._dispatch(Command.resolve_event(1))
	await _settle(ui)
	_expect(not view.open_button.disabled and not view.canvas.graph["nodes"].is_empty(), "Resolving the event restores the live diagram")
	view.open_map()
	view.canvas.cards["next_gdp"].pressed.emit()
	view._graph_button.pressed.emit()
	view.canvas.cards["term_growth"].pressed.emit()
	var detail_before := view._detail.plain_text
	view.close_map()
	sim.state.hand.append(&"starter_small_business")
	sim.state.political_capital = 20
	ui._dispatch(Command.play_card(&"starter_small_business"))
	await _settle(ui)
	_expect(view._focus == "gdp" and view._detail.plain_text != detail_before and not view.canvas.cards.has("next_confidence"), "Live updates preserve local navigation and refresh the selected formula detail")
	ui.free()
	await process_frame


func _run() -> void:
	controller = GameController.new()
	controller.seed_value = 7
	root.add_child(controller)
	controller.rules["random_event_chance"] = 0
	_test_arithmetic()
	_test_later_stages()
	_test_supply_settlement()
	_test_views()
	await _test_ui()
	controller.free()
	await create_timer(0.35).timeout
	print("CALCULATION GRAPH TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
