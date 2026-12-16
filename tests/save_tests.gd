extends SceneTree

const Pilot := preload("res://tests/combo_pilot.gd")
var failures := 0
var slot := ""


func _initialize() -> void:
	slot = ProjectSettings.globalize_path("user://save-test-%d-%d.save" % [OS.get_process_id(), Time.get_ticks_usec()])
	call_deferred("_run")


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _controller() -> GameController:
	var controller := GameController.new()
	root.add_child(controller)
	controller.enable_autosave(slot)
	return controller


func _run() -> void:
	var c := _controller()
	c.seed_value = 1
	c.start_run(&"arcadia")
	_expect(c.has_save() and c.save_info().get("turn") == 0, "Opening fiscal meeting saved")
	var rewards := c.simulation.state.pending_rewards
	c.dispatch(Command.claim_reward(0, -1, rewards[0].token))
	c.free()
	c = _controller()
	_expect(c.resume_run(), "Restore an unfinished fiscal meeting")
	_expect(c.simulation.state.pending_rewards[0].get("removal_pending", false), "An empty-event command still persists the deletion prompt")
	c.dispatch(Command.choose_removed_card(0, c.simulation.state.pending_rewards[0].token))
	c.dispatch(Command.choose_reward([]))
	_expect(c.resume_run() and c.simulation.state.turn == 1, "Carry on from a resumed meeting")
	var prior := FileAccess.get_file_as_string(slot)
	# An unusable staging path simulates a failed write without touching the slot.
	_expect(DirAccess.make_dir_absolute(slot + ".tmp") == OK, "Create blocked staging path")
	c.dispatch(Command.end_turn())
	_expect(not c.save_error.is_empty() and FileAccess.get_file_as_string(slot) == prior, "Failed writes preserve the previous checkpoint")
	DirAccess.remove_absolute(slot + ".tmp")
	_expect(c.resume_run() and c.simulation.state.turn == 1, "Previous save is still playable")
	var original := c.simulation
	var broken := FileAccess.open(slot, FileAccess.WRITE)
	broken.store_string("bad archive")
	broken.close()
	_expect(not c.resume_run() and c.simulation == original and not c.save_error.is_empty(), "Corrupt saves leave the live game untouched")
	_expect(FileAccess.get_file_as_string(slot) == "bad archive", "Corrupt file stays intact")
	c.free()
	_campaign()
	if FileAccess.file_exists(slot):
		DirAccess.remove_absolute(slot)
	print("SAVE TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(int(failures > 0))


func _campaign() -> void:
	var live := _controller()
	live.seed_value = 1
	live.start_run(&"arcadia")
	var pilot := Pilot.new(live.simulation, "employment")
	var checked := []
	for step in 1500:
		var state := live.simulation.state
		if state.run_status != GameState.RunStatus.RUNNING:
			break
		var command: Command = pilot.next_command()
		if command == null:
			_expect(false, pilot.failure)
			break
		if (state.turn == 3 and state.pending_event == &"bay_ev_partners") or \
			(state.turn in [8, 24, 40, 41, 52] and state.turn not in checked):
			checked.append(state.turn)
			var reader := _controller()
			var loaded := reader.resume_run()
			_expect(loaded, "Replay at turn %d" % state.turn)
			if loaded:
				var saved := reader.simulation.state
				_expect(not reader.replayed_events.is_empty(), "Resumed UI receives the original event history")
				_expect(saved.turn == state.turn and saved.flags == state.flags and saved.hand == state.hand, "Choices, hand and story survive reload")
				_expect(reader.simulation.rng._state == live.simulation.rng._state, "The next random draw stays unchanged")
				_expect(saved.indicators == state.indicators and saved.budget == state.budget, "Actual economy survives reload")
				_expect(saved.cabinets.size() == state.cabinets.size() and saved.modifiers.size() == state.modifiers.size(), "Cabinet and modifiers restored")
				_expect(not saved.cabinet_stats.is_empty() and saved.cabinet_stats == state.cabinet_stats, "Cabinet contributions survive reload")
				_expect(not saved.gdp_history.is_empty() and saved.gdp_history == state.gdp_history, "GDP history survives reload")
				_expect(reader.simulation.current_goal().description == live.simulation.current_goal().description, "Continuation target survives review")
				# The next checkpoint must also incorporate commands after a resume.
				live.free()
				live = reader
				pilot = Pilot.new(live.simulation, "employment")
			else:
				reader.free()
		live.dispatch(command)
	_expect(checked.has(3) and checked.has(41) and checked.has(52), "Run reached a pending event and the late campaign")
	_expect(live.simulation.state.run_status != GameState.RunStatus.RUNNING and not live.has_save(), "Completed campaigns clear the slot")
	live.free()
