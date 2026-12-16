extends SceneTree
## Replay real events after a seeded year-five review. The five indices in each
## witness select options on turns 41, 44, 48, 51 and 55, in that order.
const CHAPTER_TURNS := [41, 44, 48, 51, 55]
const LOSS_ENDINGS := [
	"after_construction_boom_lost", "after_construction_reform_lost",
	"arcadia_employment_boom_silent", "arcadia_employment_reform_closed",
	"arcadia_fiscal_failed_boom", "arcadia_fiscal_failed_reform",
]
const WITNESSES := {
	"construction": {
		"boom": {
			"after_construction_boom_joint": [2, 2, 0, 2, 2],
			"after_construction_boom_towns": [1, 1, 2, 1, 1],
			"after_construction_boom_smelter": [0, 0, 0, 0, 0],
			"after_construction_boom_grid": [0, 1, 1, 0, 0],
			"arcadia_public_construction": [0, 0, 0, 0, 3],
			"after_construction_boom_lost": [1, 0, 1, 1, 1],
		},
		"reform": {
			"after_construction_reform_cooperative": [0, 2, 2, 2, 0],
			"after_construction_reform_concession": [1, 1, 1, 1, 2],
			"after_construction_reform_dock": [1, 0, 0, 0, 1],
			"after_construction_reform_lost": [0, 1, 0, 1, 0],
		},
	},
	"employment": {
		"boom": {
			"arcadia_employment_boom_clock": [0, 2, 2, 1, 0],
			"arcadia_employment_boom_college": [1, 0, 0, 2, 1],
			"arcadia_employment_boom_dividend": [1, 1, 1, 0, 2],
			"arcadia_employment_boom_overtime": [0, 0, 0, 1, 2],
			"arcadia_public_employment": [0, 2, 2, 1, 3],
			"arcadia_employment_boom_silent": [0, 1, 1, 0, 2],
		},
		"reform": {
			"arcadia_employment_reform_shares": [0, 2, 2, 0, 0],
			"arcadia_employment_reform_passport": [1, 0, 1, 1, 1],
			"arcadia_employment_reform_season": [1, 1, 0, 2, 2],
			"arcadia_employment_reform_graduation": [1, 0, 0, 1, 1],
			"arcadia_employment_reform_closed": [0, 1, 1, 2, 2],
		},
	},
	"fiscal": {
		"boom": {
			"arcadia_fiscal_joint": [2, 1, 0, 2, 1],
			"arcadia_fiscal_postal": [1, 0, 2, 0, 0],
			"arcadia_fiscal_fast": [0, 1, 1, 1, 2],
			"arcadia_fiscal_local": [1, 1, 2, 0, 2],
			"arcadia_public_fiscal": [1, 0, 2, 0, 3],
			"arcadia_fiscal_failed_boom": [1, 1, 1, 1, 2],
		},
		"reform": {
			"arcadia_fiscal_coupon": [2, 0, 0, 2, 0],
			"arcadia_fiscal_kiln": [1, 1, 1, 0, 1],
			"arcadia_fiscal_wage": [0, 1, 2, 1, 2],
			"arcadia_fiscal_failed_reform": [1, 0, 1, 0, 0],
		},
	},
}

var controller: GameController
var sim: Simulation
var failures := 0
var choices := {}
var endings := {}
var granted := {}
var claimed := {}


func _initialize() -> void:
	_run.call_deferred()


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _review(route: String, arc: String) -> void:
	sim.rng = Rng.new(42)
	sim.start_run(&"arcadia")
	sim.apply_command(Command.choose_reward([]))
	var state := sim.state
	state.turn = 40
	state.year = 5
	state.turn_in_year = 8
	state.budget = 100
	state.indicators.gdp = 320.0 if arc == "boom" else 215.0
	state.indicators.confidence = 83.0
	state.indicators.unemployment = 4.0
	state.flags.recovery_route = StringName(route)
	state.flags.story_bay_charter = true
	state.flags.press_readers = true
	# Only prior-term facts are seeded. All continuation flags come from play.
	match route:
		"construction":
			if arc == "boom":
				state.flags.story_grid_shortage = true
				state.flags.story_grid_completed = true
			else:
				state.flags.story_clean_construction = true
		"employment":
			state.flags["story_labor_pact" if arc == "boom" else "story_half_wages"] = true
		"fiscal":
			state.flags.story_local_bonds = true
			state.flags.story_postal_bonds = true
	sim.apply_command(Command.end_turn())
	_expect(state.flags.get("arc_" + arc, false) and state.flags.has("arc_boom") != state.flags.has("arc_reform"), "Review must select one continuation")
	_expect(state.pending_event == StringName("arcadia_ev_review_" + arc), "Review must announce the matching chapter")
	sim.apply_command(Command.resolve_event(-1))


func _take_scene(prefix: String, chapter: int, pick: int, reward_index: int) -> bool:
	var state := sim.state
	var id := StringName(prefix + str(chapter))
	if state.pending_event != id:
		_expect(false, "Expected %s, received %s" % [id, state.pending_event])
		return false
	var definition: EconomyEventDef = controller.events[id]
	for other: EconomyEventDef in controller.events.values():
		if String(other.id).begins_with("after_") and String(other.id).ends_with("_%d" % chapter):
			_expect(sim._event_conditions_met(other) == (other.id == id), "Conflicting continuation: %s vs %s" % [id, other.id])
	var saved := state.budget
	state.budget = 0
	var free := false
	for i in definition.choices.size():
		if sim.event_choice_available(i):
			free = true
		else:
			_expect(not sim.event_choice_lock_reason(i).is_empty(), "No reason for locked choice %s:%d" % [id, i])
	state.budget = saved
	_expect(free, "%s must be playable with an empty treasury" % id)
	if not sim.event_choice_available(pick):
		_expect(false, "Unreachable %s option %d: %s" % [id, pick, sim.event_choice_lock_reason(pick)])
		return false
	var prior := state.deck.size()
	var events := sim.apply_command(Command.resolve_event(pick))
	_expect(state.pending_event == &"", "Choice did not resolve: %s" % id)
	choices["%s:%d" % [id, pick]] = true
	var gives_card := chapter == 1 or (chapter == 3 and state.flags.has("arc_reform")) or (chapter == 4 and state.flags.has("arc_boom"))
	if gives_card:
		_expect(state.deck.size() == prior + 1 and String(state.deck.back()).begins_with(prefix), "%s must grant one matching card" % id)
		for event in events:
			if event.kind == Event.Kind.CARD_GAINED:
				granted[event.params.card_id] = true
	if chapter == 2 and state.flags.has("arc_boom"):
		_claim_options(prefix, reward_index)
	_expect(state.pending_rewards.is_empty(), "Unresolved offer after %s" % id)
	return true


func _claim_options(prefix: String, reward_index: int) -> void:
	var state := sim.state
	if state.pending_rewards.size() != 1 or state.pending_rewards[0].options.size() != 3:
		_expect(false, "%s must offer all three companion cards" % prefix)
		return
	var group: Dictionary = state.pending_rewards[0]
	var seen := {}
	for option: Reward in group.options:
		_expect(String(option.id).begins_with(prefix) and sim.reward_option_available(group, option), "Foreign or unavailable card: %s" % option.id)
		seen[option.id] = true
	_expect(seen.size() == 3, "Choose among three distinct cards: %s" % prefix)
	var selected: StringName = group.options[reward_index].id
	var before := state.hand.size()
	sim.apply_command(Command.claim_reward(0, reward_index, group.token))
	_expect(state.hand.size() == before + 1 and state.hand.back() == selected, "Selected card must enter the hand: %s" % selected)
	claimed[selected] = true


func _replay(route: String, arc: String, expected: String, path: Array, reward_index: int) -> void:
	_review(route, arc)
	var state := sim.state
	var chapter := 0
	for step in 80:
		if state.run_status != GameState.RunStatus.RUNNING or state.turn >= 56:
			break
		if not state.pending_rewards.is_empty():
			sim.apply_command(Command.choose_reward([]))
		elif state.pending_event != &"":
			if state.turn in [46, 49, 53]:
				sim.apply_command(Command.resolve_event(0))
				if state.turn == 49 and arc == "boom":
					_claim_options("after_%s_boom_" % route, reward_index)
				continue
			if chapter >= CHAPTER_TURNS.size() or state.turn != CHAPTER_TURNS[chapter]:
				_expect(false, "Unexpected event %s on turn %d" % [state.pending_event, state.turn])
				return
			if not _take_scene("after_%s_%s_" % [route, arc], chapter + 1, path[chapter], reward_index):
				return
			chapter += 1
		elif expected.begins_with("arcadia_public_") and state.turn in [42, 44] and state.cards_played_this_turn == 0:
			var projects: Dictionary = state.flags.get("demonstrated_projects", {})
			for id in state.hand:
				if sim.card_db[id].requires_flag == &"arc_boom" and not projects.has(id):
					sim.apply_command(Command.play_card(id))
					break
			if state.cards_played_this_turn == 0:
				_expect(false, "Could not play a distinct project for %s on turn %d" % [expected, state.turn])
				return
		else:
			sim.apply_command(Command.end_turn())
	if state.turn != 56 or chapter != 5 or state.run_status != GameState.RunStatus.RUNNING:
		_expect(false, "Path to %s stalled on turn %d after %d chapters" % [expected, state.turn, chapter])
		return
	# Isolate ending selection from the deck strategy. Keep all story choices.
	var lose := expected in LOSS_ENDINGS
	state.indicators.gdp = 105.0 if lose else 650.0
	state.indicators.confidence = 90.0
	state.indicators.inflation = 10.0 if expected.ends_with("_overtime") else 3.0
	state.indicators.unemployment = 3.0
	sim.apply_command(Command.end_turn())
	_expect(state.run_status == (GameState.RunStatus.LOST if lose else GameState.RunStatus.WON), "Unexpected outcome: %s" % expected)
	var ending := sim.resolve_ending()
	_expect(ending != null and ending.id == StringName(expected), "Expected %s, got %s" % [expected, ending.id if ending != null else "none"])
	if ending != null:
		endings[ending.id] = true


func _run() -> void:
	controller = GameController.new()
	controller.seed_value = 42
	root.add_child(controller)
	controller.rules.random_event_chance = 0.0
	sim = controller.simulation
	for route in WITNESSES:
		for arc in WITNESSES[route]:
			var index := 0
			for id in WITNESSES[route][arc]:
				_replay(route, arc, id, WITNESSES[route][arc][id], index % 3)
				index += 1
	for event: EconomyEventDef in controller.events.values():
		if String(event.id).begins_with("after_"):
			for i in event.choices.size():
				_expect(choices.has("%s:%d" % [event.id, i]), "Uncovered choice %s:%d" % [event.id, i])
	for ending: EndingDef in controller.scenarios[&"arcadia"].endings:
		if &"arc_boom" in ending.requires_flags or &"arc_reform" in ending.requires_flags:
			_expect(endings.has(ending.id), "Uncovered ending: %s" % ending.id)
	_expect(endings.size() == 31 and granted.size() == 18 and claimed.size() == 9, "Unexpected continuation coverage")
	print("CONTINUATION PATHS %s (%d failures) choices=%d endings=%d grants=%d picks=%d" % ["PASS" if failures == 0 else "FAIL", failures, choices.size(), endings.size(), granted.size(), claimed.size()])
	controller.free()
	quit(int(failures != 0))
