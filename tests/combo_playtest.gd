extends SceneTree
## godot --headless --path . --script tests/combo_playtest.gd -- --seeds=20 --route=all
## A greedy multi-play baseline. No deck lookahead, rerolls, or changes to game rules.
## Chain length includes automatic plays. Final indicators include losses.
## Use --hand-limit=1 to compare the same policy with only one manual play per turn.
## --route=arcadia runs all three routes. --policy=legacy restores the old greedy pilot.
## --diagnostics=/path/to/results.csv writes one row per run, including early losses.

const Pilot := preload("res://tests/combo_pilot.gd")
const ROUTES := ["example_country", "construction", "employment", "fiscal"]
const STATS := [&"gdp", &"unemployment", &"confidence", &"inflation"]

var sim: Simulation
var state: GameState
var route: String
var failure := ""
var hand_limit := 12
var policy := "adaptive"
var diagnostics: FileAccess


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var samples := 20
	var selected := "all"
	var path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seeds="):
			samples = int(arg.trim_prefix("--seeds="))
		elif arg.begins_with("--route="):
			selected = arg.trim_prefix("--route=")
		elif arg.begins_with("--hand-limit="):
			hand_limit = int(arg.trim_prefix("--hand-limit="))
		elif arg.begins_with("--policy="):
			policy = arg.trim_prefix("--policy=")
		elif arg.begins_with("--diagnostics="):
			path = arg.trim_prefix("--diagnostics=")
	if samples < 1 or hand_limit < 1 or policy not in ["legacy", "adaptive"] or (selected not in ["all", "arcadia"] and selected not in ROUTES):
		push_error("Use --seeds=N --hand-limit=N (positive) --route=all|arcadia|example_country|construction|employment|fiscal --policy=adaptive|legacy")
		quit(2)
		return
	if not path.is_empty():
		if path.get_extension().to_lower() == "csv":
			diagnostics = FileAccess.open(path, FileAccess.WRITE)
		if diagnostics == null:
			push_error("Cannot write diagnostics. Provide a writable CSV file: %s" % path)
			quit(2)
			return
		diagnostics.store_csv_line(["policy","route","seed","turn","won","selected_route","chapter","ending","loss_reason","failed_indicators",
			"review_gdp","gdp_target","unemployment_max","confidence_min","inflation_max","gdp","unemployment","confidence","inflation","project_full_turns","project_sample_turns"])
	var controller := GameController.new()
	root.add_child(controller)
	sim = controller.simulation
	state = sim.state
	for name in ROUTES:
		if selected == "all" or selected == name or (selected == "arcadia" and name != "example_country"):
			route = name
			_sample(samples)
			if failure != "":
				push_error("%s seed=%d turn=%d: %s" % [route, state.seed_value, state.turn, failure])
				break
	controller.free()
	if diagnostics != null:
		diagnostics.close()
	quit(0 if failure.is_empty() else 1)


func _sample(samples: int) -> void:
	var pilot := Pilot.new(sim, route, hand_limit, policy == "adaptive")
	var wins := 0
	var reached := 0
	var route_turns := 0
	var turns := 0
	var plays := 0
	var combo_plays := 0
	var peak := 0
	var peak_growth := 0.0
	var bursts := 0
	var totals := {}
	var endings := {}
	var losses := {}
	for seed_value in range(1, samples + 1):
		sim.rng = Rng.new(seed_value)
		state.seed_value = seed_value
		sim.start_run(&"example_country" if route == "example_country" else &"arcadia")
		var steps := 0
		var burst_turn := -1
		var sampled_turn := -1
		var project_full := 0
		var project_samples := 0
		while state.run_status == GameState.RunStatus.RUNNING:
			steps += 1
			if steps > 1500:
				failure = "stalled run"
				return
			var command := pilot.next_command()
			if command == null:
				failure = pilot.failure
				return
			var was_uncommitted := not state.flags.has("recovery_route")
			var turn := state.turn
			if diagnostics != null and turn >= 25 and turn != sampled_turn and sim._can_act():
				sampled_turn = turn
				project_samples += 1
				project_full += int(sim.resolver._scale_count(state, "active_growth_mods") >= 4)
			var events := sim.apply_command(command)
			if was_uncommitted and state.flags.has("recovery_route"):
				if state.flags.recovery_route != route:
					failure = "unexpected route %s" % state.flags.recovery_route
					return
				reached += 1
				route_turns += turn
			if command.kind in [Command.Kind.PLAY_CARD, Command.Kind.RESOLVE_EVENT, Command.Kind.USE_AID] and events.is_empty():
				failure = "rejected command %s" % command.params
				return
			for event in events:
				if event.kind == Event.Kind.CARD_PLAYED:
					plays += 1
					combo_plays += int(String(event.params.card_id).begins_with("combo_"))
					var order := int(event.params.play_order)
					peak = maxi(peak, order)
					if order >= 5 and burst_turn != int(event.params.turn):
						bursts += 1
						burst_turn = int(event.params.turn)
			peak_growth = maxf(peak_growth, sim.economy.value(state, &"growth"))
			if state.budget < sim.budget_floor():
				failure = "budget below floor"
				return
			for value in state.indicators.values():
				if not is_finite(float(value)):
					failure = "non-finite indicator"
					return
		wins += int(state.run_status == GameState.RunStatus.WON)
		turns += state.turn
		for key in STATS:
			totals[key] = float(totals.get(key, 0)) + sim.economy.value(state, key)
		var ending := sim.resolve_ending()
		var id := ending.id if ending != null else &"none"
		endings[id] = int(endings.get(id, 0)) + 1
		var goal := sim.current_goal()
		var reason := str(state.flags.get("loss_reason", ""))
		var failed := PackedStringArray()
		if state.run_status == GameState.RunStatus.LOST:
			var crisis := reason == "loss_condition"
			for condition in (goal.loss_conditions if crisis else goal.conditions):
				if condition.evaluate(state, sim.economy) == crisis:
					failed.append(condition.indicator)
			var key := reason + "/" + "+".join(failed)
			losses[key] = int(losses.get(key, 0)) + 1
		if diagnostics != null:
			var targets := {}
			for condition in goal.conditions:
				targets[condition.indicator] = str(condition.value)
			var chapter := "boom" if state.flags.has("arc_boom") else ("reform" if state.flags.has("arc_reform") else "")
			var row := PackedStringArray([policy, route, str(seed_value), str(state.turn), str(state.run_status == GameState.RunStatus.WON),
				str(state.flags.get("recovery_route", "")), chapter, id, reason, "+".join(failed), str(state.flags.get("review_gdp", ""))])
			for stat in STATS:
				row.append(targets.get(stat, ""))
			for stat in STATS:
				row.append(str(sim.economy.value(state, stat)))
			row.append(str(project_full))
			row.append(str(project_samples))
			diagnostics.store_csv_line(row)
	var summary := "COMBO %s wins=%d/%d hand_limit=%d" % [route, wins, samples, hand_limit]
	if route != "example_country":
		summary += " reached=%d/%d" % [reached, samples]
		if reached > 0:
			summary += " route_turn=%.1f" % (float(route_turns) / reached)
	summary += " end_turn=%.1f plays/turn=%.2f combo_plays/run=%.2f max_chain=%d turns_5plus=%d/%d peak_growth=%.2f" % [
		float(turns) / samples, float(plays) / turns, float(combo_plays) / samples, peak, bursts, turns, peak_growth]
	for key in STATS:
		summary += " %s=%.2f" % [key, totals[key] / samples]
	print(summary, " policy=", policy, " endings=", endings, " losses=", losses)
