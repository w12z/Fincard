class_name GameState
extends RefCounted

enum RunStatus { RUNNING, WON, LOST }

var indicators: Dictionary = {}
var modifiers: Array[Modifier] = []
var deck: Array[StringName] = []
var hand: Array[StringName] = []
var discard: Array[StringName] = []
# Played copies stay visible in the discard pile, but cannot fuel their own draw loop.
var played_discard_counts: Dictionary = {}
var cabinets: Array[CabinetDef] = []
var cabinet_stats: Dictionary = {}
var aids: Array[Dictionary] = []
var budget: int = 0
var political_capital: int = 0
var turn: int = 0
var turn_in_year: int = 0
var year: int = 0
var run_status: int = RunStatus.RUNNING
var seed_value: int = 0
var scenario_id: StringName = &""
var base_annual_income: int = 0
var base_budget_retention: float = 0.5
var pending_event: StringName = &""
var pending_event_choices: Array[Dictionary] = []
var pending_rewards: Array[Dictionary] = []
var flags: Dictionary = {}
var cards_played_this_turn: int = 0
var played_cards_this_turn: Array[StringName] = []
var investments_played_this_turn: int = 0
var gdp_history: Array[Dictionary] = []


func snapshot() -> GameState:
	var copy := GameState.new()
	# Script properties contain only game state, not RefCounted's engine properties.
	for property in get_script().get_script_property_list():
		var value = get(property["name"])
		if property["name"] == &"gdp_history":
			# Points are immutable. A forecast needs its own list, not copies of all old points.
			value = value.duplicate()
		elif value is Array or value is Dictionary:
			value = value.duplicate(true)
		copy.set(property["name"], value)
	copy.modifiers.clear()
	for modifier in modifiers:
		copy.modifiers.append(modifier.snapshot())
	return copy


func draw_card(rng: Rng) -> bool:
	if deck.is_empty():
		reshuffle(rng)
	if deck.is_empty():
		return false
	hand.append(deck.pop_back())
	return true


func reshuffle(rng: Rng) -> void:
	if discard.is_empty():
		return
	var reserved := played_discard_counts.duplicate()
	var held: Array[StringName] = []
	for id in discard:
		if int(reserved.get(id, 0)) > 0:
			held.append(id)
			reserved[id] -= 1
		else:
			deck.append(id)
	discard = held
	rng.shuffle(deck)


func owns_or_enacted(id: StringName) -> bool:
	return bool(flags.get("enacted:" + String(id), false)) or deck.has(id) or hand.has(id) or discard.has(id)


func record_gdp(events: Array[Event], cards: Dictionary) -> void:
	var latest := float(indicators.get(&"gdp", 0))
	var value := latest if gdp_history.is_empty() else float(gdp_history.back().gdp)
	var source := "经济变化"
	var point_turn := turn
	var settlement := false
	for event in events:
		match event.kind:
			Event.Kind.RUN_STARTED:
				gdp_history.clear()
				_append_point(0, latest, "就职")
				return
			Event.Kind.TURN_ENDED:
				point_turn = event.params.turn
				settlement = true
			Event.Kind.TURN_STARTED:
				if settlement:
					_append_point(point_turn, value, "回合结算")
					settlement = false
				point_turn = event.params.turn
				source = "回合开始"
			Event.Kind.CARD_PLAYED:
				source = cards[event.params.card_id].display_name
				if event.params.get("automatic", false):
					source += " · 自动"
			Event.Kind.EVENT_RESOLVED:
				source = "事件抉择"
			Event.Kind.INDICATOR_CHANGED:
				if event.params.get("indicator") == &"gdp":
					value = float(event.params.current)
					# A normal tick precedes TURN_ENDED. Record it once with its
					# end-of-turn bonuses, separately from the next turn's plays.
					if not settlement and source != "经济变化":
						_append_point(point_turn, value, source)
	_append_point(point_turn, latest, "回合结算" if settlement else source)


func _append_point(point_turn: int, value: float, source: String) -> void:
	if value <= 0:
		return
	if source != "回合结算" and not gdp_history.is_empty() and is_equal_approx(value, gdp_history.back().gdp):
		return
	gdp_history.append({"turn": point_turn, "gdp": value, "source": source})
