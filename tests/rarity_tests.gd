extends SceneTree

var failures := 0
var controller: GameController


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _prepare() -> Simulation:
	var sim := controller.simulation
	sim.rng = Rng.new(7)
	sim.start_run(&"example_country")
	sim.apply_command(Command.choose_reward([]))
	return sim


func _run() -> void:
	controller = GameController.new()
	controller.seed_value = 7
	root.add_child(controller)
	controller.rules["random_event_chance"] = 0
	_test_distribution()
	_test_route_weights()
	_test_cabinet_rarities()
	_test_rewards()
	_test_modifiers()
	_test_special_grants()
	_test_annual_review()
	await _test_ui()
	controller.free()
	print("RARITY TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)


func _test_distribution() -> void:
	var sim := _prepare()
	var candidates: Array[StringName] = []
	# An intentionally uneven population must not skew rarity probabilities.
	for i in 12:
		var card := CardDef.from_dict({"id": "test_common_%d" % i})
		sim.card_db[card.id] = card
		candidates.append(card.id)
	candidates.append(&"reform_research_network")
	candidates.append(&"reform_emergency_authority")
	candidates.append(&"special_national_strategy")
	var counts := {&"common": 0, &"rare": 0, &"legendary": 0, &"special": 0}
	for i in 26000:
		var id := sim._pick_reward_card(candidates)
		counts[sim.card_db[id].rarity] += 1
	_expect(absf(counts[&"common"] / 26000.0 - 5.0 / 8) < 0.015, "Common tier should follow 5/8, independent of its card count")
	_expect(absf(counts[&"rare"] / 26000.0 - 2.0 / 8) < 0.015, "Rare tier should follow 2/8")
	_expect(absf(counts[&"legendary"] / 26000.0 - 1.0 / 8) < 0.008, "Legendary tier should follow 1/8")
	_expect(counts[&"special"] == 0, "Special tier must never enter weighted rolls")
	for i in 12:
		sim.card_db.erase(StringName("test_common_%d" % i))
	_expect(sim._pick_reward_card([&"special_national_strategy"]) == &"", "Special-only pool produces no annual card")
	_expect(sim._pick_reward_card([&"reform_emergency_authority"]) == &"reform_emergency_authority", "Unavailable tiers are excluded instead of yielding empty slots")
	var candidates_copy := candidates.duplicate()
	var first := Rng.new(123)
	var second := Rng.new(123)
	sim.rng = first
	var roll1 := sim._pick_reward_card([&"example_card", &"reform_research_network", &"reform_emergency_authority"])
	sim.rng = second
	var roll2 := sim._pick_reward_card([&"example_card", &"reform_research_network", &"reform_emergency_authority"])
	_expect(roll1 == roll2 and candidates == candidates_copy, "Reward rolls are seeded and do not mutate candidate pools")


func _test_route_weights() -> void:
	var sim := _prepare()
	var options: Array[StringName] = [&"combo_construction_yard", &"combo_employment_canteen", &"combo_fiscal_manifest"]
	sim.state.flags.story_partner_employment = true
	_expect(sim._combo_weight(options[1]) == 1, "An early partner cannot bias opening offers")
	sim.state.flags.recovery_route = &"construction"
	var counts := [0, 0, 0]
	for i in 6000:
		var id := sim._pick_reward_card(options)
		counts[options.find(id)] += 1
	for i in 3:
		_expect(absi(counts[i] - 1000 * (3 - i)) < 160, "Same-tier route, partner and other odds should be 3:2:1")
	sim.state.flags.recovery_route = &"employment"
	_expect(sim._combo_weight(options[1]) == 3, "Partner and route do not stack")
	var groups: Array[Dictionary] = []
	sim._add_reward_group(groups, Reward.Type.CARD, options, 3)
	var seen := {}
	for option in groups[0].options:
		seen[option.id] = true
	_expect(seen.size() == 3, "Weighted choices never duplicate cards in an offer")


func _test_cabinet_rarities() -> void:
	var sim := _prepare()
	var candidates: Array[StringName] = []
	for rarity in CardDef.RARITIES:
		for i in (12 if rarity == &"common" else 1):
			var id := StringName("test_cab_%s_%d" % [rarity, i])
			sim.cabinet_db[id] = CabinetDef.from_dict({"id": id, "rarity": String(rarity)})
			candidates.append(id)
	var counts := {&"common": 0, &"rare": 0, &"legendary": 0, &"special": 0}
	for i in 26000:
		counts[sim.cabinet_db[sim._pick_rarity_reward(candidates, sim.cabinet_db)].rarity] += 1
	_expect(absf(counts[&"common"] / 26000.0 - 5.0 / 8) < 0.015 and absf(counts[&"rare"] / 26000.0 - 2.0 / 8) < 0.015 and absf(counts[&"legendary"] / 26000.0 - 1.0 / 8) < 0.008, "Cabinet tier odds are 5:2:1 regardless of population")
	_expect(counts[&"special"] == 0, "Special cabinets never enter annual weighted rolls")
	sim.state.modifiers.append(Modifier.new(&"common", Modifier.Op.OVERRIDE, 0, -1, &"", &"reward"))
	sim.state.modifiers.append(Modifier.new(&"rare", Modifier.Op.OVERRIDE, 0, -1, &"", &"reward"))
	for i in 20:
		_expect(sim.cabinet_db[sim._pick_rarity_reward(candidates, sim.cabinet_db)].rarity == &"legendary", "Shared reward modifiers immediately affect cabinet rolls")
	sim.state.modifiers.append(Modifier.new(&"legendary", Modifier.Op.OVERRIDE, 0, -1, &"", &"reward"))
	_expect(sim._pick_rarity_reward(candidates, sim.cabinet_db) == &"", "All-zero cabinet weights safely return no candidate")
	for id in candidates:
		sim.cabinet_db.erase(id)
	for scenario in [&"example_country", &"arcadia"]:
		sim.start_run(scenario)
		for i in 100:
			for group in sim._build_year_end_rewards():
				if group["type"] != Reward.Type.CABINET:
					continue
				_expect(group["options"].size() == 2, "Both countries now have enough candidates to offer two cabinets")
				var seen := {}
				for reward: Reward in group["options"]:
					_expect(not seen.has(reward.id) and sim._reward_available(Reward.Type.CABINET, reward.id), "Cabinet candidates are unique, available and country-appropriate")
					seen[reward.id] = true
	sim._appoint_cabinet(&"arcadia_cab_treasury")
	_expect(not sim._reward_available(Reward.Type.CABINET, &"arcadia_cab_treasury"), "Appointed cabinets do not reappear")
	var special := CabinetDef.from_dict({"id": "test_special_cab", "rarity": "special"})
	sim.cabinet_db[special.id] = special
	_expect(not sim._reward_available(Reward.Type.CABINET, special.id), "Special cabinets cannot bypass annual rarity restrictions")
	sim._appoint_cabinet(special.id)
	_expect(sim.state.cabinets.has(special), "Special cabinets remain available through explicit appointments")
	sim.state.cabinets.erase(special)
	sim.cabinet_db.erase(special.id)


func _test_rewards() -> void:
	for scenario in [&"example_country", &"arcadia"]:
		var sim := controller.simulation
		sim.start_run(scenario)
		for i in 100:
			var offered_laws := {}
			for group in sim._build_year_end_rewards():
				var offered := {}
				for reward: Reward in group["options"]:
					if reward.type != Reward.Type.CARD:
						continue
					var card: CardDef = sim.card_db[reward.id]
					_expect(card.rarity != &"special" and sim._member_allowed("cards", card.id), "Annual cards obey rarity and country restrictions")
					_expect(not offered.has(card.id), "A reward group cannot duplicate cards")
					offered[card.id] = true
					if card.once_per_run:
						_expect(not offered_laws.has(card.id), "A law cannot appear in both annual groups")
						offered_laws[card.id] = true
		_expect(not sim._reward_available(Reward.Type.CARD, &"special_national_strategy"), "Special cards are not valid annual rewards")
		_expect(sim._grant_reward(Reward.new(Reward.Type.CARD, &"special_national_strategy", "")).is_empty(), "Annual grant cannot bypass special-card restriction")
	var sim := _prepare()
	sim.state.modifiers.append(Modifier.new(&"rare", Modifier.Op.OVERRIDE, 0, -1, &"", &"reward"))
	sim.state.modifiers.append(Modifier.new(&"legendary", Modifier.Op.OVERRIDE, 0, -1, &"", &"reward"))
	for i in 30:
		_expect(sim.card_db[sim._pick_reward_card([&"example_card", &"reform_research_network", &"reform_executive_mandate"])].rarity == &"common", "Zero-weight tiers are never selected")
	sim.state.modifiers.append(Modifier.new(&"common", Modifier.Op.OVERRIDE, 0, -1, &"", &"reward"))
	_expect(sim._pick_reward_card([&"example_card"]) == &"", "All-zero weights safely produce no card")
	var groups: Array[Dictionary] = []
	sim._add_reward_group(groups, Reward.Type.CARD, [&"example_card", &"reform_executive_mandate"], 3)
	_expect(groups.is_empty(), "All-zero weights omit empty card reward groups")
	sim.state.modifiers.clear()
	sim._add_reward_group(groups, Reward.Type.CARD, [&"special_national_strategy"], 3)
	_expect(groups.is_empty(), "Special-only annual pools omit card groups")


func _test_modifiers() -> void:
	var sim := _prepare()
	_expect(sim.rarity_weight(&"common") == 5 and sim.rarity_weight(&"rare") == 2 and sim.rarity_weight(&"legendary") == 1, "Initial weights are exactly 5:2:1")
	sim._appoint_cabinet(&"arcadia_cab_braintrust")
	_expect(sim.rarity_weight(&"rare") == 5 and sim.rarity_weight(&"legendary") == 1, "Celine adds three rare weight without changing other weights")
	sim.state.hand.assign([&"reform_research_network"])
	sim.state.political_capital = 100
	sim.apply_command(Command.play_card(&"reform_research_network"))
	_expect(sim.rarity_weight(&"rare") == 10 and sim.rarity_weight(&"legendary") == 2, "Reform stacks with cabinet weights")
	var found := false
	for entry in ModifierDisplay.entries(sim, controller.labels):
		if entry["key"] == "reward:rare":
			found = entry["counter"] == "+8"
	_expect(found, "Reward modifiers merge in the unified modifier bar")
	for i in 8:
		sim._advance_modifiers()
	_expect(sim.rarity_weight(&"rare") == 10, "Permanent weight boosts survive per-turn expiry")
	sim = _prepare()
	_expect(sim.rarity_weight(&"rare") == 2 and sim.rarity_weight(&"legendary") == 1, "Restart clears reward weight bonuses")


func _test_special_grants() -> void:
	var sim := _prepare()
	sim._appoint_cabinet(&"arcadia_cab_braintrust")
	_expect(not sim.state.deck.has(&"special_national_strategy"), "One legendary cabinet does not grant the blueprint")
	sim._appoint_cabinet(&"arcadia_cab_labor")
	_expect(sim.state.deck.count(&"special_national_strategy") == 1, "Two distinct legendary cabinets grant the blueprint")
	sim._appoint_cabinet(&"arcadia_cab_labor")
	_expect(sim.state.deck.count(&"special_national_strategy") == 1, "A repeated appointment cannot duplicate the blueprint")
	var effect := Effect.from_dict({"kind": "gain_card", "params": {"card": "special_national_strategy"}})
	_expect(sim.resolver.resolve(effect, sim.state, sim.rng).is_empty(), "Unique special cards cannot be duplicated")
	sim.state.deck.erase(&"special_national_strategy")
	var event := EconomyEventDef.from_dict({"id": "test_special_grant", "choices": [{"label": "领取", "effects": [{"kind": "gain_card", "params": {"card": "special_national_strategy"}}]}]})
	sim.event_db[event.id] = event
	sim._fire_event(event.id)
	sim.apply_command(Command.resolve_event(0))
	_expect(sim.state.deck.has(&"special_national_strategy"), "Event effects can grant special cards outside annual pools")
	sim.event_db.erase(event.id)
	sim.state.deck.erase(&"special_national_strategy")
	# Combo/conditional effects use the same grant path, without a second lottery.
	var branch := Effect.from_dict({"kind": "branch", "params": {"condition": {"indicator": "gdp", "comparator": "ge", "value": 100}, "then": [{"kind": "gain_card", "params": {"card": "special_national_strategy"}}]}})
	sim.resolver.resolve(branch, sim.state, sim.rng)
	_expect(sim.state.deck.count(&"special_national_strategy") == 1, "Conditional/combo effects use the same explicit grant mechanism")
	sim.state.hand.assign([&"special_national_strategy"])
	sim.state.deck.erase(&"special_national_strategy")
	sim.state.political_capital = 100
	sim.apply_command(Command.play_card(&"special_national_strategy"))
	_expect(sim.resolver.resolve(effect, sim.state, sim.rng).is_empty(), "Enacted special laws cannot be granted again")


func _check_card_colors(control: Control, card: CardDef) -> void:
	for label in control.find_children("*", "Label", true, false):
		var expected := UiTheme.TEXT
		if label.name == "CardName":
			expected = UiTheme.card_type_color(card.card_type)
		elif label.name == "Amount":
			expected = ImpactText.GOLD
		elif label.name == "RuleOverflow":
			expected = UiTheme.BRASS_INK
		_expect(label.name != "Rarity", "Card faces must not contain a text rarity label")
		_expect(label.get_theme_color("font_color") == expected, "Only card names use type colors and costs use gold; other card text stays black: %s" % label.text)


func _test_annual_review() -> void:
	var sim := controller.simulation
	var ui := FiscalMeeting.new()
	var history := sim.start_run(&"arcadia")
	var opening := float(sim.state.indicators.gdp)
	history.append_array(sim.apply_command(Command.choose_reward([])))
	var guard := 0
	while sim.state.turn <= 8 and not (sim.state.turn == 8 and not sim.state.pending_rewards.is_empty() and not sim.state.pending_rewards[0].get("turn_reward", false)):
		guard += 1
		if guard > 50:
			break
		var cmd := Command.end_turn()
		if sim.state.pending_event != &"":
			cmd = Command.resolve_event(0 if sim.event_db[sim.state.pending_event].has_choices() else -1)
		elif not sim.state.pending_rewards.is_empty():
			cmd = Command.choose_reward([0])
		history.append_array(sim.apply_command(cmd))
	_expect(guard <= 50 and sim.state.turn == 8, "First fiscal review reached")
	ui.observe(history, sim)
	var review := ui._review(sim)
	var chart := review.find_child("AnnualGDP", true, false) as FiscalMeeting.AnnualGDP
	_expect(chart != null and chart.points.size() == 9 and chart.points[0] == opening and chart.points[-1] == sim.state.indicators.gdp, "Annual chart includes the real opening value and every turn, including the closing value")
	var close := float(sim.state.indicators.confidence)
	ui.observe([Event.new(Event.Kind.INDICATOR_CHANGED, {"indicator": &"confidence", "current": close + 5})], sim)
	_expect(ui._closing_values.get(&"confidence") == close and ui._current_values.confidence == close + 5, "Appointments cannot rewrite the closing report")
	review.free()
	ui.free()


func _test_ui() -> void:
	var ui := GameUI.new()
	ui.theme = UiTheme.build()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	ui.setup(controller, &"example_country")
	var strip: Control = ui._meeting_page.content.get_child(0)
	var text := strip.tooltip_text
	_expect(strip.mouse_filter != Control.MOUSE_FILTER_IGNORE and "普通 5" in text and "稀有 2" in text and "传奇 1" in text, "Annual rarity strip exposes all three weights on hover")
	var segments := strip.get_child(1).get_children()
	_expect(segments.size() == 3, "The opening meeting displays all three rarity tiers")
	for i in mini(3, segments.size()):
		_expect(segments[i].size_flags_stretch_ratio == [5, 2, 1][i] and segments[i].color == UiTheme.rarity_color(CardDef.REWARD_RARITIES[i]), "Rarity strip widths and colors match the roll weights")
		_expect(segments[i].get_child(0).text == str([5, 2, 1][i]), "Weights remain readable without hovering")
	var grid: GridContainer = ui._meeting_page.content.get_node("Agenda")
	_expect(grid.columns == 2 and grid.get_child_count() == controller.simulation.state.pending_rewards.size(), "Two-column agenda reflects all remaining offers")
	for i in grid.get_child_count():
		var thumbnails := grid.get_child(i).find_children("*", "TextureRect", true, false)
		_expect(thumbnails.size() == controller.simulation.state.pending_rewards[i].options.size(), "Each candidate has one preview image")
		for image in thumbnails:
			_expect(image.texture != null and image.mouse_filter == Control.MOUSE_FILTER_IGNORE, "A thumbnail is loaded and cannot intercept reward selection")
	ui._reward_group_index = 0
	ui._overlay_signature = GameUI.UNSET_SIGNATURE
	ui._render_overlay()
	for choice in ui._meeting_page.content.get_child(1).get_children():
		if choice is CardButton:
			_check_card_colors(choice, choice.preview_card)
			_expect(choice._styles["normal"].border_color == UiTheme.rarity_color(choice.preview_card.rarity), "Reward cards use rarity-colored edges")
	ui._dispatch(Command.choose_reward([]))
	while ui._pile_motion_active:
		await process_frame
	controller.simulation.state.hand.assign([&"special_national_strategy", &"reform_emergency_authority", &"reform_research_network", &"example_card"])
	ui._render()
	for i in 4:
		var badge: Button = ui._hand_box.get_child(i)
		var card: CardDef = controller.cards[controller.simulation.state.hand[i]]
		_expect(badge._styles["normal"].border_color == UiTheme.rarity_color(card.rarity), "Hand border displays the card rarity")
		_expect(badge.find_child("Illustration", true, false) != null, "Hand cards have an illustration area")
		_check_card_colors(badge, card)
		var preview: Control = badge._make_custom_tooltip(badge.tooltip_text)
		_check_card_colors(preview, card)
		_expect(preview.get_theme_stylebox("panel").border_color == UiTheme.rarity_color(card.rarity), "Hover previews use the same rarity border")
		preview.free()
	ui._played_table.render(controller.simulation.state.hand, controller.cards, controller.labels)
	for button in ui._played_table._cards:
		_check_card_colors(button, controller.cards[button.get_meta("card_id")])
	var expected_colors := [Color("737373"), Color("2563b8"), Color("b58112"), Color("d9363e")]
	for i in CardDef.RARITIES.size():
		_expect(UiTheme.rarity_color(CardDef.RARITIES[i]) == expected_colors[i], "Rarity palette must be gray, blue, gold and red")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture=") and DisplayServer.get_name() != "headless":
			for frame in 6:
				await process_frame
			await RenderingServer.frame_post_draw
			_expect(root.get_texture().get_image().save_png(arg.trim_prefix("--capture=").path_join("fincard-rarity-colors.png")) == OK, "Rarity color screenshot saves")
	ui.free()
	await process_frame
