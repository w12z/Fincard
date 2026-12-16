extends SceneTree

var failures := 0
var slot := ""


func _initialize() -> void:
	slot = ProjectSettings.globalize_path("user://menu-test-%d-%d.save" % [OS.get_process_id(), Time.get_ticks_usec()])
	root.gui_embed_subwindows = true
	call_deferred("_run")


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _settle() -> void:
	for frame in 5:
		await process_frame


func _run() -> void:
	change_scene_to_file("res://presentation/main.tscn")
	await scene_changed
	var main = current_scene
	_expect(main.controller._archive != null, "Launching the real scene enables autosave")
	# Redirect to a unique slot before the first write. Do not touch a player's game.
	main.controller.enable_autosave(slot)
	main.controller.seed_value = 7
	main._on_start_requested(&"arcadia")
	await _settle()
	main._screen._dispatch(Command.choose_reward([]))
	await _settle()
	var hand: Array = main.controller.simulation.state.hand.duplicate()
	main._screen.exit_requested.emit()
	await _settle()
	var menu: ScenarioMenu = main._screen
	_expect(menu._resume_button != null, "Resume appears after returning to the menu")
	if menu._resume_button != null:
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--capture=") and DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(arg.trim_prefix("--capture=").path_join("resume.png"))
		menu.size = Vector2(900, 700)
		await _settle()
		for country in menu._country_buttons.values():
			_expect(not menu._resume_button.get_rect().intersects(country.get_rect()), "Resume and country buttons do not overlap")
		menu._resume_button.pressed.emit()
		await _settle()
		_expect(main._screen is GameUI and main.controller.simulation.state.turn == 1, "Resume skips the opening draft")
		_expect(main.controller.simulation.state.hand == hand, "Resume preserves the hand")
		_expect(not main._screen._log_lines.is_empty(), "Rebuild the in-game log")
		main._screen.exit_requested.emit()
		await _settle()
	main._screen.country_selected.emit(&"example_country")
	await _settle()
	main._screen._confirm_button.pressed.emit()
	await _settle()
	var confirm := main._screen.get_node_or_null("ReplaceSave") as ConfirmationDialog
	_expect(confirm != null and confirm.visible, "Starting a different country requires an explicit replacement")
	if confirm != null:
		confirm.get_cancel_button().pressed.emit()
		await _settle()
		_expect(main.controller.save_info().get("scenario") == &"arcadia", "Cancel leaves the old slot intact")
		main._screen._confirm_button.pressed.emit()
		await _settle()
		main._screen.get_node("ReplaceSave").get_ok_button().pressed.emit()
		await _settle()
		_expect(main.controller.save_info().get("scenario") == &"example_country", "Confirm replaces the slot")
	if FileAccess.file_exists(slot):
		DirAccess.remove_absolute(slot)
	var audio := SfxAudio.ensure(main)
	main.free()
	audio.free()
	await create_timer(0.16).timeout
	print("SAVE UI TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(int(failures > 0))
