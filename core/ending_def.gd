class_name EndingDef
extends RefCounted

var id: StringName
var outcome: StringName = &"won"
var title: String = ""
var subtitle: String = ""
var epilogue: String = ""
var requires_route: StringName = &""
var requires_flags: Array[StringName] = []
var forbids_flags: Array[StringName] = []
var requires_loss_reason: StringName = &""
var conditions: Array[Condition] = []
var priority: int = 0


func matches(state: GameState, economy: EconomyModel, won: bool) -> bool:
	var expected_outcome := &"won" if won else &"lost"
	if outcome != expected_outcome:
		return false
	if requires_route != &"" and StringName(state.flags.get("recovery_route", "")) != requires_route:
		return false
	if requires_loss_reason != &"" and StringName(state.flags.get("loss_reason", "")) != requires_loss_reason:
		return false
	for flag in requires_flags:
		if not bool(state.flags.get(String(flag), false)):
			return false
	for flag in forbids_flags:
		if bool(state.flags.get(String(flag), false)):
			return false
	for condition in conditions:
		if not condition.evaluate(state, economy):
			return false
	return true


static func to_string_names(raw: Variant) -> Array[StringName]:
	var result: Array[StringName] = []
	if raw is Array:
		for item in raw:
			result.append(StringName(item))
	return result


static func from_dict(data: Dictionary) -> EndingDef:
	var ending := EndingDef.new()
	ending.id = StringName(data.get("id", ""))
	ending.outcome = StringName(data.get("outcome", "won"))
	ending.title = data.get("title", "")
	ending.subtitle = data.get("subtitle", "")
	ending.epilogue = data.get("epilogue", "")
	ending.requires_route = StringName(data.get("requires_route", ""))
	ending.requires_flags = to_string_names(data.get("requires_flags", []))
	ending.forbids_flags = to_string_names(data.get("forbids_flags", []))
	ending.requires_loss_reason = StringName(data.get("requires_loss_reason", ""))
	ending.priority = int(data.get("priority", 0))
	for raw in data.get("conditions", []):
		if raw is Dictionary:
			ending.conditions.append(Condition.from_dict(raw))
	return ending
