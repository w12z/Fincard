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


func _all_text(node: Node) -> String:
	var text := ""
	if node is RichTextLabel:
		text += node.get_parsed_text() + "\n"
	elif node is Label or node is BaseButton:
		text += node.text + "\n"
	for child in node.get_children():
		text += _all_text(child)
	return text


func _stories(node: Node) -> Array[NarrativeText]:
	var found: Array[NarrativeText] = []
	if node is NarrativeText:
		found.append(node)
	for child in node.get_children():
		found.append_array(_stories(child))
	return found


func _font_has_char(font: Font, code: int) -> bool:
	if font == null:
		return false
	if font is FontFile:
		return font.has_char(code)
	if font is FontVariation:
		if _font_has_char(font.base_font, code):
			return true
		for fallback in font.fallbacks:
			if _font_has_char(fallback, code):
				return true
	return font.has_char(code)


func _test_font_and_license() -> void:
	_expect(NarrativeText.FONT is FontFile and NarrativeText.FONT.resource_path.begins_with("res://assets/fonts/"), "Story font is a bundled local resource")
	for lic in ["ZhuqueFangsong-OFL.txt", "SourceHanSerif-OFL.txt", "SourceHanSans-OFL.txt", "Cinzel-OFL.txt", "RobotoMono-OFL.txt", "HuiwenMincho-LICENSE.txt"]:
		_expect(FileAccess.file_exists("res://assets/fonts/" + lic), "Font license file retained: " + lic)
	var license_text := FileAccess.get_file_as_string("res://assets/fonts/ZhuqueFangsong-OFL.txt")
	_expect(license_text.contains("SIL OPEN FONT LICENSE"), "Story font license is retained")
	for ui_font in [UiTheme.ledger_font(), UiTheme.ui_medium_font(), UiTheme.display_font(), UiTheme.card_title_font(), UiTheme.brand_font()]:
		_expect(ui_font is FontVariation and ui_font.base_font is FontFile and ui_font.base_font.resource_path.begins_with("res://assets/fonts/"), "UI font tier uses bundled resource")
	var ledger := UiTheme.ledger_font() as FontVariation
	_expect(not (ledger.base_font is SystemFont), "Ledger UI font never uses SystemFont")
	for fb in ledger.fallbacks:
		_expect(not (fb is SystemFont), "Ledger UI font fallbacks never use SystemFont")
	var texts: Array[String] = []
	for scenario: ScenarioDef in controller.scenarios.values():
		texts.append(scenario.description)
		for ending: EndingDef in scenario.endings:
			texts.append(ending.title + ending.subtitle + ending.epilogue)
	for event: EconomyEventDef in controller.events.values():
		texts.append(event.title + event.act + event.description + event.story_log)
		for choice: EventChoice in event.choices:
			texts.append(choice.label + choice.description + choice.story_log)
	for card: CardDef in controller.cards.values():
		texts.append(card.description)
	for aid: AidDef in controller.aids.values():
		texts.append(aid.description)
	for status: StatusDef in controller.statuses.values():
		texts.append(status.flavor_text)
	_expect(controller.interludes.size() >= 8, "Expected interlude cutscenes loaded")
	for interlude: InterludeDef in controller.interludes.values():
		texts.append(interlude.chapter_tag + interlude.title + interlude.subtitle)
		for line: Dictionary in interlude.lines:
			texts.append(str(line.get("speaker", "")) + str(line.get("role", "")) + str(line.get("text", "")))
	# These strings are authored prose. Generated mechanics, lock reasons, goals
	# and hand-written face rules are intentionally outside this corpus.
	var jargon := RegEx.create_from_string(r"手牌|牌库|抽牌|弃牌|打出卡牌|本回合|下回合|第\s*\d+\s*回合|限时增长|增长加成|政治行动点|政治点|腾飞牌|危机线|目标达成|目标未达|[+-]\s*\d|GDP")
	var opening: ScenarioDef = controller.scenarios[&"arcadia"]
	for phrase in ["危机", "挽救", "股灾", "复苏", "救市", "萧条", "评审"]:
		_expect(phrase not in opening.display_name + opening.description, "Opening anticipates the crash: " + phrase)
	var seen := {}
	for text in texts:
		_expect(jargon.search(text) == null, "Rule language found in narrative: " + text)
		for index in text.length():
			var code := text.unicode_at(index)
			if code < 32 or seen.has(code):
				continue
			seen[code] = true
			_expect(NarrativeText.FONT.has_char(code), "Bundled font covers story character: %s" % text[index])
	var title_texts: Array[String] = []
	for scenario: ScenarioDef in controller.scenarios.values():
		title_texts.append(scenario.display_name)
	for event: EconomyEventDef in controller.events.values():
		title_texts.append(event.title)
	for card: CardDef in controller.cards.values():
		title_texts.append(card.display_name)
	for cabinet: CabinetDef in controller.cabinets.values():
		title_texts.append(cabinet.display_name)
	for interlude: InterludeDef in controller.interludes.values():
		title_texts.append(interlude.title)
	for text in title_texts:
		for index in text.length():
			var code := text.unicode_at(index)
			if code < 32:
				continue
			_expect(_font_has_char(UiTheme.display_font(), code), "Display font chain covers heading char: %s" % text[index])
			_expect(_font_has_char(UiTheme.card_title_font(), code), "Card title font chain covers char: %s" % text[index])
	var plain := NarrativeText.create("报务员抄下日期，12 月 16 日。")
	_expect(plain.text == "报务员抄下日期，12 月 16 日。" and not plain.text.contains("[color"), "Numbers inside prose remain ordinary narrative text")
	_expect(plain.get_theme_font("font") == NarrativeText.FONT, "Narrative uses the distinct font")
	plain.free()
	var normal := Label.new()
	normal.theme = UiTheme.build()
	_expect(normal.get_theme_font("font") != NarrativeText.FONT and ImpactText.NUMBER_FONT != NarrativeText.FONT, "Default interface and emphasized numeric fonts are unchanged")
	normal.free()


func _test_mixed_previews() -> void:
	var card: CardDef = controller.cards[&"starter_infrastructure"]
	var effects := TextFormatter.effects_text(controller.labels, card.effects)
	for details in [card.display_name + "\n" + effects + "\n★费用减免", "1. " + card.display_name + "\n" + effects]:
		var panel := CardPreview.build(details, "4", "2", card, controller.labels)
		var stories := _stories(panel)
		_expect(stories.size() == 1 and stories[0].text == card.description, "Hand and played-card previews isolate exact authored prose")
		var text := _all_text(panel)
		_expect(text.count(card.description) == 1 and text.contains("潜在增长率 +0.6 个百分点"), "Preview preserves both story and effects without duplication")
		var rule := panel.find_child("Description", true, false) as ImpactText
		_expect(rule != null and not rule.plain_text.contains(card.description) and rule.get_theme_font("bold_font") == ImpactText.NUMBER_FONT, "Effect rules retain numeric emphasis independently of prose")
		panel.free()
	var generic := CardPreview.build("只有功能性说明：预算+3", "0", "0")
	_expect(_stories(generic).is_empty() and generic.find_child("Description", true, false) is ImpactText, "Effect-only and unknown-card tooltips are not styled as story")
	generic.free()
	controller.start_run(&"arcadia")
	var sim := controller.simulation
	sim.apply_command(Command.choose_reward([]))
	for id in [&"stock_market_frenzy", &"market_worry", &"confidence_crash"]:
		if StatusRules.find_modifier(sim.state, id) == null:
			sim.resolver.resolve(Effect.from_dict({"kind": "apply_modifier", "params": {"scope": "special", "target": id, "duration": -1}}), sim.state, sim.rng)
	for entry in ModifierDisplay.entries(sim, controller.labels):
		if not entry.has("flavor_text") or entry["flavor_text"] == "":
			continue
		_expect(entry.flavor_text not in entry.tooltip, "Status rule text never contains its narrative")
		var badge := ModifierDisplay.Badge.new()
		badge.flavor_text = entry["flavor_text"]
		var tooltip := badge._make_custom_tooltip(entry["tooltip"] + "\n本回合更新") as Control
		var stories := _stories(tooltip)
		_expect(stories.size() == 1 and stories[0].text == entry["flavor_text"], "Status story gets a separate narrative block")
		_expect(_all_text(tooltip).contains("本回合更新") and tooltip.find_child("Description", true, false) is ImpactText, "Counters, dynamic crash strength and recency remain in ordinary rules text")
		tooltip.free()
		badge.free()


func _settle(ui: GameUI = null) -> void:
	if ui != null:
		while ui._pile_motion_active or ui._settlement_active or ui._flight_active:
			await process_frame
	for frame in 6:
		await process_frame


func _capture(name: String) -> void:
	if not capture_directory.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture_directory.path_join(name))


func _test_screens() -> void:
	var profile := CountryProfile.new()
	profile.theme = UiTheme.build()
	profile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(profile)
	profile.setup(controller, &"arcadia")
	await _settle()
	var stories := _stories(profile)
	_expect(stories.size() == 1 and stories[0].text == controller.scenarios[&"arcadia"].description, "Country background uses narrative font without changing its text")
	_expect(profile._confirm_button.get_theme_font("font") != NarrativeText.FONT, "Country confirmation remains a functional UI button")
	await _capture("fincard-narrative-country.png")
	profile.free()
	var ui := GameUI.new()
	ui.theme = UiTheme.build()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	ui.setup(controller, &"arcadia")
	ui._dispatch(Command.choose_reward([]))
	await _settle(ui)
	var sim := controller.simulation
	for id in [&"bay_ev_partners", &"arcadia_ev_black_thursday", &"arcadia_ev_recovery_direction", &"arcadia_ev_bank_panic"]:
		sim.state.pending_event = &""
		for entry in controller.scenarios[&"arcadia"].scheduled_event_entries:
			if entry.event == id:
				sim.state.turn = entry.turn
				sim.state.year = ceili(float(entry.turn) / 8)
				sim.state.turn_in_year = (int(entry.turn) - 1) % 8 + 1
		sim._fire_event(id)
		ui._overlay_signature = GameUI.UNSET_SIGNATURE
		ui._render()
		await _settle(ui)
		stories = _stories(ui._overlay_box)
		var definition: EconomyEventDef = controller.events[id]
		_expect(stories.size() == 1 and stories[0].text == definition.description, "Every event body has its authored prose in the story font")
		var title := ui._overlay_box.get_child(0) as Label
		_expect(title.get_theme_font("font") == UiTheme.display_font(), "Event title uses the display serif typography")
		for button in ui._overlay_box.find_children("*", "Button", true, false):
			_expect(button.get_theme_font("font") != NarrativeText.FONT, "Event choices retain the UI font")
		_expect(ui._forecast.get_theme_font("normal_font") != NarrativeText.FONT, "Forecast and formulas never inherit the story font")
		_expect(root.get_visible_rect().encloses(ui._overlay_panel.get_global_rect()), "Long story event still fits the default viewport")
		if id in [&"bay_ev_partners", &"arcadia_ev_recovery_direction"]:
			var buttons := ui._overlay_box.find_children("*", "Button", true, false)
			_expect(buttons.size() == 3, "Three actions for the player")
			for i in buttons.size():
				var action := buttons[i].find_child("ChoiceAction", true, false) as Label
				var effects := buttons[i].find_child("ChoiceEffects", true, false) as ImpactText
				_expect(action != null and action.text.begins_with(definition.choices[i].label) and "手牌" not in action.text and "获得卡牌" not in action.text, "Action contains only narrative")
				_expect(effects != null and "获得卡牌" in effects.plain_text and ("手牌" if id == &"bay_ev_partners" else "路线") in effects.plain_text, "Reward and route shown separately")
			await _capture(String(id) + ".png")
		if id == &"arcadia_ev_black_thursday":
			await _capture("fincard-narrative-black-thursday.png")
	var original_size := root.size
	root.size = Vector2i(1280, 800)
	await _settle(ui)
	_expect(root.get_visible_rect().encloses(ui._overlay_root.get_child(0).get_global_rect()), "Story overlay remains inside a smaller viewport")
	var opening_interlude: InterludeDef = controller.interludes.get(&"arcadia_interlude_01_inauguration")
	_expect(opening_interlude != null and opening_interlude.lines.size() >= 5, "Opening interlude script exists")
	if opening_interlude != null:
		ui.open_interlude(opening_interlude, true, true)
		await process_frame
		_expect(ui._interlude_overlay.visible and ui._interlude_active, "Interlude overlay opens full screen")
		ui._interlude_overlay.jump_to_line(opening_interlude.lines.size() - 2, true)
		await process_frame
		_expect(ui._interlude_overlay._tone_badge.visible, "Micro cutaway line shows micro badge")
		ui._interlude_overlay.skip()
		await process_frame
		_expect(not ui._interlude_overlay.visible and not ui._interlude_active, "Skipping interlude closes overlay cleanly")
	root.size = original_size
	ui.free()
	await process_frame


func _run() -> void:
	controller = GameController.new()
	controller.seed_value = 7
	root.add_child(controller)
	controller.rules["random_event_chance"] = 0
	_test_font_and_license()
	_test_mixed_previews()
	await _test_screens()
	controller.free()
	await create_timer(0.35).timeout
	print("NARRATIVE FONT TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
