extends SceneTree

var controller: GameController
var failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _prepare(scenario: StringName = &"arcadia") -> Simulation:
	var sim := controller.simulation
	sim.rng = Rng.new(7)
	sim.start_run(scenario)
	sim.apply_command(Command.choose_reward([]))
	sim.state.budget = 100
	sim.state.political_capital = 100
	return sim


func _play(sim: Simulation, id: StringName) -> void:
	sim.state.hand.append(id)
	_expect(not sim.apply_command(Command.play_card(id)).is_empty(), "Card must be playable: %s" % id)


func _test_new_synergy_cards() -> void:
	# 1. policy_stimulus_multiplier: scales with policies played this turn
	var sim := _prepare()
	var base_auto := sim.economy.coefficient(sim.state, &"gdp_auto")
	_play(sim, &"policy_process_review")
	_play(sim, &"policy_procedural_motion")
	_play(sim, &"policy_stimulus_multiplier")
	# 3 policies played including itself => 0.2 + 3 * 0.3 = 1.1
	_expect(is_equal_approx(sim.economy.coefficient(sim.state, &"gdp_auto"), base_auto + 1.1), "Policy stimulus multiplier scales with policies played this turn")

	# 2. Only ongoing projects are eligible for renewal.
	sim = _prepare()
	_play(sim, &"starter_small_business")
	_play(sim, &"starter_infrastructure")
	var hand_before := sim.state.hand.size()
	sim.state.deck.append(&"starter_training")
	_play(sim, &"investment_project_extension")
	var found_extended := false
	for modifier in sim.state.modifiers:
		if modifier.source == &"小企业扶持":
			_expect(modifier.remaining_turns == 3, "Unrelated temporary growth cannot be renewed")
		if modifier.source == &"基础设施投资":
			found_extended = true
			_expect(modifier.remaining_turns == 5, "Project extension adds 1 turn to ongoing growth projects")
	_expect(found_extended and sim.state.hand.size() == hand_before + 1, "Project extension draws 1 card (+1 over hand before _play)")

	# 3. investment_industrial_cluster: scales with existing projects only
	sim = _prepare()
	base_auto = sim.economy.coefficient(sim.state, &"gdp_auto")
	var base_u: float = sim.state.indicators[&"unemployment"]
	_play(sim, &"starter_infrastructure")
	_play(sim, &"starter_small_business")
	_play(sim, &"investment_industrial_cluster")
	# 1 project + 1 unrelated investment => 0.6 + 0.4 + (0.3 + 0.3)
	_expect(is_equal_approx(sim.economy.coefficient(sim.state, &"gdp_auto"), base_auto + 1.6), "Industrial cluster scales with active growth projects")
	_expect(is_equal_approx(sim.state.indicators[&"unemployment"], base_u - 1.0), "Industrial cluster lowers unemployment by 1")

	# 4. policy_confidence_dividend: scales with floor(confidence / 20)
	sim = _prepare()
	sim.state.indicators[&"confidence"] = 85.0
	base_auto = sim.economy.coefficient(sim.state, &"gdp_auto")
	base_u = sim.state.indicators[&"unemployment"]
	_play(sim, &"policy_confidence_dividend")
	# confidence tier = 4 => +0.8 growth, -1.6 unemployment
	_expect(is_equal_approx(sim.economy.coefficient(sim.state, &"gdp_auto"), base_auto + 0.8), "Confidence dividend scales growth by confidence tier")
	_expect(is_equal_approx(sim.state.indicators[&"unemployment"], base_u - 1.6), "Confidence dividend scales unemployment reduction by confidence tier")

	# 5. Only prior reforms count, not enacted one-time policies.
	sim = _prepare()
	_play(sim, &"starter_efficiency")
	_play(sim, &"policy_emergency_relief")
	_play(sim, &"arcadia_recover_fdic")
	base_auto = sim.economy.coefficient(sim.state, &"gdp_auto")
	var base_conf: float = sim.state.indicators[&"confidence"]
	_play(sim, &"reform_institutional_dividend")
	# 2 enacted prior reforms => +0.1 + 2 * 0.1 = +0.3
	_expect(is_equal_approx(sim.economy.coefficient(sim.state, &"gdp_auto"), base_auto + 0.3), "Institutional dividend scales with enacted reforms")
	_expect(is_equal_approx(sim.state.indicators[&"confidence"], base_conf + 6.0), "Institutional dividend raises confidence by 6")

	# 6. policy_countercyclical_surge: unemployment >= 12 vs < 12
	sim = _prepare()
	sim.state.indicators[&"unemployment"] = 14.0
	sim.state.budget = 10
	sim.state.indicators[&"confidence"] = 40.0
	sim.state.deck.append(&"starter_training")
	_play(sim, &"policy_countercyclical_surge")
	_expect(sim.state.budget == 13 and is_equal_approx(sim.state.indicators[&"confidence"], 48.0), "Countercyclical surge grants +4 budget and +8 confidence during high unemployment")

	# 7. investment_fiscal_overdrive: spend_budget_scale up to 10 budget
	sim = _prepare()
	sim.state.budget = 9
	base_auto = sim.economy.coefficient(sim.state, &"gdp_auto")
	base_conf = sim.state.indicators[&"confidence"]
	_play(sim, &"investment_fiscal_overdrive")
	# budget 9 => 4 units (8 spent), 1 remaining => +1.2 growth, +6.0 confidence
	_expect(sim.state.budget == 1, "Fiscal overdrive spends budget in steps of 2 up to max 10")
	_expect(is_equal_approx(sim.economy.coefficient(sim.state, &"gdp_auto"), base_auto + 1.2), "Fiscal overdrive grants scaled growth per unit spent")
	_expect(is_equal_approx(sim.state.indicators[&"confidence"], base_conf + 6.0), "Fiscal overdrive grants scaled confidence per unit spent")

	# 8. policy_combo_momentum: first play gives confidence only, later plays also refund a point
	sim = _prepare()
	sim.state.deck.assign([&"starter_training", &"starter_infrastructure"])
	sim.state.political_capital = 5
	sim.state.indicators[&"confidence"] = 50.0
	_play(sim, &"policy_combo_momentum")
	_expect(is_equal_approx(sim.state.indicators[&"confidence"], 51.0) and sim.state.political_capital == 5, "First-card combo momentum gives +1 confidence without combo bonus")
	sim.state.hand.clear()
	_play(sim, &"policy_combo_momentum")
	_expect(is_equal_approx(sim.state.indicators[&"confidence"], 53.0) and sim.state.political_capital == 6 and sim.state.hand.is_empty(), "Momentum refunds one political point without replacing itself")


func _test_conditional_benefits() -> void:
	var sim := _prepare()
	_play(sim, &"route_fiscal_financing_law")
	sim.apply_command(Command.end_turn())
	_play(sim, &"policy_combo_momentum")
	_expect(sim.card_costs(&"policy_procedural_motion")["budget"] == 0, "A first-play momentum without a grant preserves the discount")
	_play(sim, &"policy_combo_momentum")
	_expect(sim.card_costs(&"policy_procedural_motion")["budget"] == 2, "A free policy that actually grants political points uses the discount")

	sim = _prepare()
	_play(sim, &"route_construction_extension_law")
	sim.apply_command(Command.end_turn())
	sim.state.political_capital = 10
	_play(sim, &"starter_small_business")
	sim.state.budget = 1
	_play(sim, &"investment_fiscal_overdrive")
	sim.state.budget = 14
	_play(sim, &"investment_fiscal_overdrive")
	_play(sim, &"starter_infrastructure")
	var durations := {}
	for modifier in sim.state.modifiers:
		if modifier.target == &"gdp_auto":
			durations[modifier.source] = modifier.remaining_turns
	_expect(durations.get(&"小企业扶持") == 3, "Non-project investments cannot consume the first-project renewal")
	_expect(durations.get(&"国家总动员拨款") == 4 and durations.get(&"基础设施投资") == 4, "Only the first investment that starts a project gets extended")


func _test_rebalances() -> void:
	var sim := _prepare()
	var base_auto := sim.economy.coefficient(sim.state, &"gdp_auto")
	_play(sim, &"policy_process_review")
	_play(sim, &"policy_procedural_motion")
	_play(sim, &"route_fiscal_public_private_investment")
	# Two consecutive policies followed by one investment give one switch: 0.55 + 0.55
	_expect(is_equal_approx(sim.economy.coefficient(sim.state, &"gdp_auto"), base_auto + 1.1), "Rebalanced public-private investment scales with adjacent switches")

	sim = _prepare()
	_play(sim, &"route_employment_consumption_law")
	sim.state.indicators[&"confidence"] = 52.0
	sim.apply_command(Command.end_turn())
	_expect(sim.economy.coefficient(sim.state, &"gdp_auto") > base_auto + 0.35, "Rebalanced consumption revival activates at confidence 50+")

	sim = _prepare()
	sim.state.political_capital = 3
	_play(sim, &"reform_agenda_reserve")

	sim = _prepare()
	var base_income := sim.annual_income()
	sim._appoint_cabinet(&"arcadia_cab_treasury")
	_expect(sim.annual_income() == base_income + 8, "Rebalanced treasury cabinet grants +8 annual income")

	for id in [
		&"policy_stimulus_multiplier", &"investment_project_extension", &"investment_industrial_cluster",
		&"policy_confidence_dividend", &"reform_institutional_dividend", &"policy_countercyclical_surge",
		&"investment_fiscal_overdrive", &"policy_combo_momentum",
	]:
		var card: CardDef = controller.cards[id]
		var text := TextFormatter.effects_text(controller.labels, card.effects)
		_expect(not text.is_empty() and not "未知效果" in text and not "月" in text, "Clean formatter output for %s: %s" % [id, text])


func _run() -> void:
	controller = GameController.new()
	controller.seed_value = 7
	root.add_child(controller)
	controller.rules["random_event_chance"] = 0
	_test_new_synergy_cards()
	_test_conditional_benefits()
	_test_rebalances()
	controller.free()
	await process_frame
	print("SYNERGY CARDS TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
