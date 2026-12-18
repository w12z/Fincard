extends SceneTree

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _run() -> void:
	var controller := GameController.new()
	root.add_child(controller)
	var board := CardTable.new()
	board.theme = UiTheme.build()
	board.position = Vector2(20, 28)
	board.size = Vector2(1250, 196)
	root.add_child(board)
	var cards: Array[StringName] = [&"investment_fiscal_overdrive", &"policy_combo_momentum",
		&"route_construction_key_projects", &"after_employment_boom_workshop", &"starter_infrastructure"]
	board.render(cards, controller.cards, controller.labels, [1])
	for i in cards.size():
		var button := CardButton.new()
		button.theme = board.theme
		button.position = Vector2(20 + 151 * i, 254)
		button.custom_minimum_size = Vector2(CardFace.HAND_MIN_WIDTH, 300)
		button.size = button.custom_minimum_size
		var definition: CardDef = controller.cards[cards[i]]
		root.add_child(button)
		CardFace.style(button, definition.rarity, true)
		var face := CardFace.fill(button, definition, controller.labels, str(definition.cost), str(definition.political_cost), {"hand":true})
		button.enable_lift(face)
	for i in 12:
		await process_frame
	for card: CardButton in board._cards:
		var body := card.find_child("Effects", true, false) as ImpactText
		var more := card.find_child("RuleOverflow", true, false) as Label
		_expect(is_equal_approx(card.scale.x, 1.0), "Decrees keep the native font scale")
		_expect(board.get_global_rect().encloses(card.get_global_rect()), "Board encloses the full decree")
		_expect((body.get_content_height() > body.size.y) == more.visible, "No silent crop on %s" % card.preview_card.id)
		if more.visible:
			_expect(body.visible_characters > 0 and body.visible_characters < body.plain_text.length(), "Long rules leave space for the disclosure")
			_expect(body.get_global_rect().grow(1).encloses(more.get_global_rect()), "Disclosure fits")
		_expect(card.tooltip_text.contains(TextFormatter.effects_text(controller.labels, card.preview_card.effects, card.preview_card.card_type)), "Full rule remains available")
	for card in root.get_children():
		if card is CardButton:
			var body := card.find_child("Effects", true, false) as ImpactText
			_expect(card.find_child("CardName", true, false).size.y > 18, "Narrow proposals retain a visible title")
			_expect(card.size.x <= CardFace.HAND_MIN_WIDTH and card.get_global_rect().grow(1).encloses(body.get_global_rect()), "Narrow proposal contains wrapped text")
	var origin := EffectFeedback.capture(board._cards.back())
	_expect(not origin.tokens.is_empty(), "Printed growth still supplies a flight source")
	var flight := EffectFeedback.new()
	root.add_child(flight)
	if not origin.tokens.is_empty():
		var token: Dictionary = origin.tokens[0]
		var cue := {"key": "coefficient:gdp_auto", "text": token.text, "color": UiTheme.ACCENT}
		flight.fly(cue, origin, board._cards.front())
		var number := flight.get_child(0) as Label
		_expect(number.global_position.y + number.get_combined_minimum_size().y < token.position.y, "Flying value clears the printed number before fading in")
	flight.free()
	if DisplayServer.get_name() != "headless":
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--capture="):
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(arg.trim_prefix("--capture="))
	for child in root.get_children():
		if child is CardButton:
			child.free()
	board.free()
	controller.free()
	print("DECREE LAYOUT %s (%d failures)" % ["PASS" if not failures else "FAIL", failures])
	quit(int(failures != 0))
