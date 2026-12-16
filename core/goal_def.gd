class_name GoalDef
extends RefCounted

var description: String
var deadline_years: int
var after_turn: int
var conditions: Array[Condition] = []
var loss_conditions: Array[Condition] = []
var review: Dictionary = {}


func continuation(branch: String, gdp: float) -> GoalDef:
	# Each run freezes its own target. Never mutate the shared scenario or a forecast.
	var config: Dictionary = review[branch]
	var goal := GoalDef.from_dict(config)
	goal.deadline_years = deadline_years
	goal.after_turn = after_turn
	goal.loss_conditions.assign(loss_conditions)
	if config.has("gdp_multiplier"):
		var target := ceilf(gdp * float(config.gdp_multiplier))
		goal.conditions.push_front(Condition.new(&"gdp", Condition.Comparator.GE, target))
	return goal


func is_achieved(state: GameState, economy: EconomyModel) -> bool:
	if conditions.is_empty():
		return false
	for condition in conditions:
		if not condition.evaluate(state, economy):
			return false
	return true


func is_failed(state: GameState, economy: EconomyModel) -> bool:
	for condition in loss_conditions:
		if condition.evaluate(state, economy):
			return true
	return false


static func from_dict(data: Dictionary) -> GoalDef:
	var goal := GoalDef.new()
	goal.description = data.get("description", "")
	goal.deadline_years = int(data.get("deadline_years", 0))
	goal.after_turn = int(data.get("after_turn", 0))
	goal.review = data.get("review", {}).duplicate(true)
	for raw in data.get("conditions", []):
		goal.conditions.append(Condition.from_dict(raw))
	for raw in data.get("loss_conditions", []):
		goal.loss_conditions.append(Condition.from_dict(raw))
	return goal
