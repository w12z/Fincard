extends SceneTree
## godot --headless --path . --script tests/combo_playtest.gd -- --seeds=20 --route=all
## A greedy multi-play baseline. No deck lookahead, rerolls, or changes to game rules.
## Chain length includes automatic plays. Final indicators include losses.
## Use --hand-limit=1 to compare the same policy with only one manual play per turn.

const Pilot := preload("res://tests/combo_pilot.gd")
const ROUTES := ["example_country", "construction", "employment", "fiscal"]
const STATS := [&"gdp", &"unemployment", &"confidence", &"inflation"]

var sim: Simulation
var state: GameState
var route: String
var failure := ""
var hand_limit := 12


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var samples := 20
	var selected := "all"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seeds="):
			samples = int(arg.trim_prefix("--seeds="))
		elif arg.begins_with("--route="):
			selected = arg.trim_prefix("--route=")
		elif arg.begins_with("--hand-limit="):
			hand_limit = int(arg.trim_prefix("--hand-limit="))
	if samples < 1 or hand_limit < 1 or (selected != "all" and selected not in ROUTES):
		push_error("Use --seeds=N --hand-limit=N (positive) --route=all|example_country|construction|employment|fiscal")
		quit(2)
		return
	var controller := GameController.new()
	root.add_child(controller)
	sim = controller.simulation
	state = sim.state
	for name in ROUTES:
		if selected == "all" or selected == name:
			route = name
			_sample(samples)
			if failure != "":
				push_error("%s seed=%d turn=%d: %s" % [route, state.seed_value, state.turn, failure])
				break
	controller.free()
	quit(0 if failure.is_empty() else 1)


func _sample(samples: int) -> void:
	var pilot := Pilot.new(sim, route, hand_limit)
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
	for seed_value in range(1, samples + 1):
		sim.rng = Rng.new(seed_value)
		state.seed_value = seed_value
		sim.start_run(&"example_country" if route == "example_country" else &"arcadia")
		var steps := 0
		var burst_turn := -1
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
	var summary := "COMBO %s wins=%d/%d hand_limit=%d" % [route, wins, samples, hand_limit]
	if route != "example_country":
		summary += " reached=%d/%d" % [reached, samples]
		if reached > 0:
			summary += " route_turn=%.1f" % (float(route_turns) / reached)
	summary += " end_turn=%.1f plays/turn=%.2f combo_plays/run=%.2f max_chain=%d turns_5plus=%d/%d peak_growth=%.2f" % [
		float(turns) / samples, float(plays) / turns, float(combo_plays) / samples, peak, bursts, turns, peak_growth]
	for key in STATS:
		summary += " %s=%.2f" % [key, totals[key] / samples]
	print(summary, " endings=", endings)
