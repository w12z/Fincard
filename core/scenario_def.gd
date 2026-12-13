class_name ScenarioDef
extends RefCounted

var id: StringName
var display_name: String
var description: String
var starting_deck: Array[StringName] = []
var indicators: Dictionary = {}
var event_pool: Array[StringName] = []
var innate_modifiers: Array[Effect] = []
var goal: GoalDef
var annual_income: int = 32
var groups: Dictionary = {}
var scheduled_events: Dictionary = {}
var scheduled_event_phases: Dictionary = {}
var scheduled_event_entries: Array[Dictionary] = []
var recovery_routes: Dictionary = {}
var economy_overrides: Dictionary = {}
var bounds_overrides: Dictionary = {}
var endings: Array[EndingDef] = []


static func from_dict(data: Dictionary) -> ScenarioDef:
	var scenario := ScenarioDef.new()
	scenario.id = StringName(data.get("id", ""))
	scenario.display_name = data.get("display_name", "")
	scenario.description = data.get("description", "")
	scenario.recovery_routes = data.get("recovery_routes", {}).duplicate(true)
	for card_id in data.get("starting_deck", []):
		scenario.starting_deck.append(StringName(card_id))
	var raw_indicators = data.get("indicators", {})
	if raw_indicators is Dictionary:
		for key in raw_indicators:
			scenario.indicators[StringName(key)] = float(raw_indicators[key])
	for event_id in data.get("event_pool", []):
		scenario.event_pool.append(StringName(event_id))
	for raw in data.get("innate_modifiers", []):
		scenario.innate_modifiers.append(Effect.from_dict(raw))
	var goal_data = data.get("goal")
	if goal_data is Dictionary:
		scenario.goal = GoalDef.from_dict(goal_data)
	scenario.annual_income = int(data.get("annual_income", 32))
	var raw_groups = data.get("groups", {})
	if raw_groups is Array:
		var flat: Array[StringName] = []
		for group_id in raw_groups:
			flat.append(StringName(group_id))
		scenario.groups["*"] = flat
	elif raw_groups is Dictionary:
		for key in raw_groups:
			var list: Array[StringName] = []
			var raw_list = raw_groups[key]
			if raw_list is Array:
				for group_id in raw_list:
					list.append(StringName(group_id))
			scenario.groups[String(key)] = list
	var raw_scheduled = data.get("scheduled_events", [])
	if raw_scheduled is Array:
		for entry in raw_scheduled:
			if entry is Dictionary and entry.has("event"):
				var turn := int(entry.get("turn", 0))
				var phase := StringName(entry.get("phase", "turn_start"))
				var event_id := StringName(entry.get("event", ""))
				var route := StringName(entry.get("route", ""))
				scenario.scheduled_event_entries.append({"turn": turn, "phase": phase, "event": event_id, "route": route})
				if route == &"":
					scenario.scheduled_events[turn] = event_id
					scenario.scheduled_event_phases[turn] = phase
	var raw_overrides = data.get("economy_overrides", {})
	if raw_overrides is Dictionary:
		for key in raw_overrides:
			scenario.economy_overrides[StringName(key)] = float(raw_overrides[key])
	var raw_bounds = data.get("bounds", {})
	if raw_bounds is Dictionary:
		for key in raw_bounds:
			var raw_pair = raw_bounds[key]
			if raw_pair is Array and raw_pair.size() == 2:
				scenario.bounds_overrides[StringName(key)] = [float(raw_pair[0]), float(raw_pair[1])]
			elif raw_pair == null:
				scenario.bounds_overrides[StringName(key)] = null
	var raw_endings = data.get("endings", [])
	if raw_endings is Array:
		for raw_ending in raw_endings:
			if raw_ending is Dictionary:
				scenario.endings.append(EndingDef.from_dict(raw_ending))
		scenario.endings.sort_custom(func(a: EndingDef, b: EndingDef) -> bool: return a.priority > b.priority)
	return scenario
