extends SceneTree
## Exercise actual viewport key handling, including the rich log and modal guards.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _key(code: Key, repeat: bool = false) -> void:
	var key := InputEventKey.new()
	key.pressed = true
	key.echo = repeat
	key.keycode = code
	root.push_input(key, true)


func _run() -> void:
	var controller := GameController.new()
	root.add_child(controller)
	controller.rules.random_event_chance = 0
	var ui := GameUI.new()
	root.add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.theme = UiTheme.build()
	ui.setup(controller, &"arcadia")
	ui._set_pace(4)
	var state := controller.simulation.state
	_key(KEY_E)
	_expect(state.turn == 0, "No end-turn shortcut during the meeting")
	ui._dispatch(Command.choose_reward([]))
	state.budget = 60
	state.hand.assign([&"starter_small_business", &"starter_infrastructure", &"starter_small_business"])
	ui._render()
	for frame in 6:
		await process_frame
	_key(KEY_L)
	_expect(ui._sidebar.visible, "L opens log")
	_key(KEY_1, true)
	_expect(state.hand.size() == 3, "Ignore OS key repeat")
	_key(KEY_1)
	_expect(state.hand.size() == 2 and not ui._flight_active, "1 plays first card without motion")
	ui._turn_filter.button_pressed = true
	_expect(ui._log.get_parsed_text().contains("小企业扶持"), "Current turn includes manual play")
	_key(KEY_E)
	_expect(state.turn == 2 and not ui._settlement_active, "E advances once")
	var log_text := ui._log.get_parsed_text()
	_expect("第 2 回合" in log_text and "政治点 +" in log_text and "小企业扶持" not in log_text, "New turn includes the political reset, excludes old plays")
	ui._turn_filter.button_pressed = false
	_expect("小企业扶持" in ui._log.get_parsed_text(), "Removing filter restores history")
	state.hand.assign([&"starter_small_business", &"starter_infrastructure", &"starter_small_business"])
	state.flags.pending_review = true
	ui._render()
	var choices := ui._overlay_box.find_child("HandChoices", true, false)
	_expect(choices != null and choices.get_child_count() == 3, "One proposal per physical hand card")
	_key(KEY_E)
	_expect(state.turn == 2 and state.flags.has("pending_review"), "Modal guards prevent end-turn")
	_key(KEY_2)
	_expect(not state.flags.has("pending_review") and state.hand.size() == 4 and state.hand[0] == state.hand[1], "Review uses physical index even with duplicates")
	ui._dispatch(Command.end_turn())
	var pending := state.pending_event
	_key(KEY_1)
	_expect(pending != &"" and pending == state.pending_event, "Game shortcuts cannot accidentally resolve a story event")
	var audio := SfxAudio.ensure(ui)
	ui.free()
	controller.free()
	audio.free()
	await create_timer(0.15).timeout
	UiTheme.reduced_motion = false
	await process_frame
	print("DESK INPUT TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(int(failures > 0))
