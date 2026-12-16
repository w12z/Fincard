extends SceneTree

var failures := 0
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


func _frames() -> void:
	for frame in 8:
		await process_frame


func _run() -> void:
	var controller := GameController.new()
	controller.seed_value = 7
	root.add_child(controller)
	controller.rules["random_event_chance"] = 0.0
	_expect(controller.events.has(&"bay_ev_partners"), "The shared port story must load")
	for card: CardDef in controller.cards.values():
		var picture := ArtAssets.card_picture(card.art_id if card.art_id != &"" else card.id)
		_expect(picture.texture != null, "Card art must resolve: %s" % card.id)
		picture.free()
	for id in controller.events:
		var art: StringName = controller.events[id].art_id
		var picture := ArtAssets.event_picture(art if art != &"" else id)
		_expect(picture != null and picture.texture != null, "Event picture loads: %s" % id)
		if picture != null:
			_expect(picture.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Illustrations do not intercept event choices")
			picture.free()
	_expect(ArtAssets.texture("res://assets/cards/reform_permanent_coordination.webp") != null, "New rare political-income reform has its own illustration")
	var ui := GameUI.new()
	ui.theme = UiTheme.build()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	for id in controller.events:
		ui.setup(controller, &"arcadia")
		ui._dispatch(Command.choose_reward([]))
		while ui._pile_motion_active:
			await process_frame
		controller.simulation._fire_event(id)
		ui._render()
		await _frames()
		var image := ui._overlay_box.get_node_or_null("EventIllustration") as TextureRect
		_expect(image != null and image.is_visible_in_tree() and image.size.y >= 150, "Each event displays its horizontal banner: %s" % id)
		if image != null:
			var source := image.texture
			if source is AtlasTexture:
				var crop := source as AtlasTexture
				source = crop.atlas
				_expect(Rect2(Vector2.ZERO, source.get_size()).encloses(crop.region), "Crop fits the illustration: %s" % id)
				_expect(crop.region.has_area(), "Banner crop is visible: %s" % id)
			_expect(source == ArtAssets.texture("res://assets/events/%s.webp" % id), "Event uses its own banner: %s" % id)
		_expect(ui._overlay_root.visible, "Illustrated event still has a visible modal")
		var buttons := 0
		for child in ui._overlay_box.get_children():
			if child is Button:
				buttons += 1
		var event: EconomyEventDef = controller.events[id]
		_expect(buttons == maxi(1, event.choices.size()), "Art does not remove or duplicate choices: %s" % id)
		if not capture_directory.is_empty() and DisplayServer.get_name() != "headless" \
			and id in [&"arcadia_ev_black_thursday", &"arcadia_ev_bank_panic", &"arcadia_ev_recovery_direction",
				&"bay_ev_partners", &"after_construction_boom_4", &"after_employment_boom_3", &"after_fiscal_reform_3"]:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(capture_directory.path_join("fincard-art-%s.png" % id))
	var audio := SfxAudio.ensure(ui)
	ui.free()
	controller.free()
	audio.free()
	await create_timer(0.15).timeout
	print("EVENT ART TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
