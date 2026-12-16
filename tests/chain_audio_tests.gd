extends SceneTree
## Use real resolved card plays and flight callbacks. Optional --record=path.wav
## records this test's Godot mix only, without changing any player preferences.

const RECIPES := [
	[&"combo_construction_launch", &"chain_launch", [&"starter_infrastructure", &"starter_infrastructure", &"starter_infrastructure", &"starter_infrastructure"]],
	[&"combo_employment_payday", &"chain_payday", [&"starter_training", &"starter_training", &"starter_training"]],
	[&"combo_fiscal_clearing", &"chain_clearing", [&"starter_training", &"policy_procedural_motion", &"starter_training", &"policy_procedural_motion"]],
]

var failures := 0
var played: Array[StringName] = []
var recording := ""
var ui: GameUI
var audio: SfxAudio


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--record="):
			recording = arg.trim_prefix("--record=")
	call_deferred("_run")


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _prepare(recipe: Array, speed: int) -> void:
	var c := ui.controller
	ui.setup(c, &"arcadia")
	ui._set_pace(speed)
	var sim := c.simulation
	sim.apply_command(Command.choose_reward([]))
	var state := sim.state
	state.budget = 40
	state.political_capital = 12
	state.hand.assign(recipe[2])
	state.hand.append(recipe[0])
	for id in recipe[2]:
		sim.apply_command(Command.play_card(id))
	ui._render()
	for frame in 6:
		await process_frame
	played.clear()


func _run() -> void:
	var c := GameController.new()
	c.seed_value = 1
	root.add_child(c)
	c.rules["random_event_chance"] = 0.0
	ui = GameUI.new()
	ui.theme = UiTheme.build()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(ui)
	ui.controller = c
	audio = SfxAudio.ensure(ui)
	await process_frame
	audio.set_muted(false, false)
	audio.set_volume(0.8, false)
	audio.sound_played.connect(func(id: StringName): played.append(id))
	var paths := {}
	for path in SfxAudio.SOUNDS.values():
		_expect(not paths.has(path), "Each sound has its own recording")
		paths[path] = true
	var recorder := AudioEffectRecord.new()
	if recording != "":
		AudioServer.add_bus_effect(0, recorder)
		recorder.set_recording_active(true)
		await create_timer(0.12).timeout
	for recipe in RECIPES:
		await _prepare(recipe, 0)
		ui._hand_box.get_child(0).pressed.emit()
		_expect(played == [&"card_play"], "Only paper moves before landing")
		await create_timer(2.22).timeout
		print(recipe[0], " ", played)
		_expect(played.count(&"card_land") == 1, "Exactly one physical landing")
		_expect(played.count(&"chain_tick") == recipe[2].size(), "Each contributing card has a note")
		_expect(played.count(&"chain_lift") == 1 and played.count(recipe[1]) == 1, "One lift and one full combo accent")
		_expect(played.find(&"chain_tick") < played.find(recipe[1]) and played.find(recipe[1]) < played.find(&"payout"), "Impact precedes the GDP receipt")
		_expect(played.count(&"payout") == 1 and not played.has(&"effect_arrive"), "No generic chime on top of a linked payout")
	if recording != "":
		recorder.set_recording_active(false)
		var wav := recorder.get_recording()
		_expect(wav != null and wav.save_to_wav(recording) == OK, "Save preview")
		AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	await _prepare([&"combo_construction_launch", &"", [&"starter_infrastructure"]], 0)
	ui._hand_box.get_child(0).pressed.emit()
	await create_timer(1.8).timeout
	_expect(played.has(&"chain_hit") and not played.has(&"chain_launch"), "Partial payout must not sound like a capped chain")
	await _prepare(RECIPES[0], 3)
	ui._hand_box.get_child(0).pressed.emit()
	_expect(played.count(&"chain_launch") == 1 and not ui._flight_active, "Fast mode pays immediately")
	await create_timer(1.65).timeout
	_expect(played.count(&"chain_launch") == 1 and not played.has(&"chain_tick") and not played.has(&"payout"), "No second audible chain from delayed effects")
	await _prepare(RECIPES[2], 0)
	audio.set_muted(true, false)
	ui._hand_box.get_child(0).pressed.emit()
	await create_timer(2.0).timeout
	_expect(played.is_empty(), "Mute covers every stage of a multi-source chain")
	ui.free()
	c.free()
	audio.free()
	await create_timer(0.18).timeout
	print("CHAIN AUDIO TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
