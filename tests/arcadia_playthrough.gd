extends SceneTree
## Whole campaigns, starting with only a seed and using legal commands throughout.
## Try an alternative when the preferred story choice is locked. This permits
## different ways to satisfy the same ending without assuming a perfect draw.
const Paths := preload("res://tests/continuation_paths_tests.gd")
const Pilot := preload("res://tests/combo_pilot.gd")

# A reproducible starting shuffle for each path. No indicators, decks or story
# flags are set by the test. The pilot must earn the review outcome in play.
const SEEDS := {
	"after_construction_boom_joint": 1,
	"after_construction_boom_towns": 1,
	"after_construction_boom_smelter": 1,
	"after_construction_boom_grid": 1,
	"arcadia_public_construction": 1,
	"after_construction_boom_lost": 1,
	"after_construction_reform_cooperative": 1,
	"after_construction_reform_concession": 1,
	"after_construction_reform_dock": 1,
	"after_construction_reform_lost": 11,
	"arcadia_employment_boom_clock": 1,
	"arcadia_employment_boom_college": 3,
	"arcadia_employment_boom_dividend": 6,
	"arcadia_employment_boom_overtime": 7,
	"arcadia_public_employment": 2,
	"arcadia_employment_boom_silent": 2,
	"arcadia_employment_reform_shares": 1,
	"arcadia_employment_reform_passport": 1,
	"arcadia_employment_reform_season": 1,
	"arcadia_employment_reform_graduation": 1,
	"arcadia_employment_reform_closed": 5,
	"arcadia_fiscal_joint": 10,
	"arcadia_fiscal_postal": 1,
	"arcadia_fiscal_fast": 1,
	"arcadia_fiscal_local": 1,
	"arcadia_public_fiscal": 1,
	"arcadia_fiscal_failed_boom": 1,
	"arcadia_fiscal_coupon": 3,
	"arcadia_fiscal_kiln": 3,
	"arcadia_fiscal_wage": 3,
	"arcadia_fiscal_failed_reform": 4,
}
var sim: Simulation


func _initialize() -> void:
	_run.call_deferred()


func _action(pilot: Pilot, path: Array, special: bool, lose: bool) -> Command:
	var s := sim.state
	if s.pending_event != &"":
		var pick := -1
		if s.turn in Paths.CHAPTER_TURNS:
			pick = path[Paths.CHAPTER_TURNS.find(s.turn)]
		elif s.turn in [7, 22, 35] or (special and s.turn in [46, 53]):
			pick = 0
		elif special and s.turn == 37:
			pick = 2
		if pick >= 0 and sim.event_choice_available(pick):
			return Command.resolve_event(pick)
	if sim._can_act() and s.turn >= 41:
		if lose:
			return Command.end_turn()
		if special and not s.flags.has("story_demonstrated"):
			for id in s.hand:
				if sim.card_db[id].requires_flag != &"arc_boom" or s.flags.get("demonstrated_projects", {}).has(id):
					continue
				var cost := sim.card_costs(id)
				if cost.hand_requirement_met and sim.can_spend_budget(cost.budget) and s.political_capital >= cost.political:
					return Command.play_card(id)
	return pilot.next_command()


func _play(route: String, arc: String, target: String, path: Array, seed_value: int) -> String:
	sim.rng = Rng.new(seed_value)
	sim.state.seed_value = seed_value
	sim.start_run(&"arcadia")
	var s := sim.state
	var pilot := Pilot.new(sim, route)
	for step in 1500:
		if s.run_status != GameState.RunStatus.RUNNING:
			var ending := sim.resolve_ending()
			return String(ending.id) if ending != null else "no ending"
		if s.turn > 40 and not s.flags.has("arc_" + arc):
			return "other chapter"
		# Slow the first recovery for reform runs. Resume full combos after review.
		pilot.hand_limit = 1 if arc == "reform" and s.turn > 24 and s.turn <= 40 else 12
		if target == "after_construction_reform_lost" and s.turn > 24:
			pilot.hand_limit = 0
		var command := _action(pilot, path, target.begins_with("arcadia_public_"), target in Paths.LOSS_ENDINGS)
		if command == null:
			return "blocked"
		sim.apply_command(command)
	return "stalled"


func _run() -> void:
	var controller := GameController.new()
	root.add_child(controller)
	sim = controller.simulation
	var successes := 0
	var failures := 0
	for route in Paths.WITNESSES:
		for arc in Paths.WITNESSES[route]:
			for target in Paths.WITNESSES[route][arc]:
				var seed_value: int = SEEDS[target]
				var reached := _play(route, arc, target, Paths.WITNESSES[route][arc][target], seed_value)
				if reached == target:
					successes += 1
				else:
					push_error("%s seed=%d reached %s" % [target, seed_value, reached])
					failures += 1
	controller.free()
	print("ARCADIA CAMPAIGNS %s (%d endings, %d failures)" % ["PASS" if failures == 0 else "FAIL", successes, failures])
	quit(int(failures != 0))
