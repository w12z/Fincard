class_name EventChoice
extends RefCounted

var label: String
var description: String
var lock_reason: String = ""
var effects: Array[Effect] = []
var card_reward: Dictionary = {}
var recovery_route: StringName = &""
var requires_flags: Array[StringName] = []
var forbids_flags: Array[StringName] = []
var requires_cabinets: Array[StringName] = []
var set_flags: Array[StringName] = []
var followup_events: Array[Dictionary] = []
var story_log: String = ""


func _init(p_label: String = "", p_description: String = "", p_effects: Array[Effect] = []) -> void:
	label = p_label
	description = p_description
	effects = p_effects


static func from_dict(data: Dictionary) -> EventChoice:
	var effects: Array[Effect] = []
	for raw in data.get("effects", []):
		effects.append(Effect.from_dict(raw))
	var choice := EventChoice.new(data.get("label", ""), data.get("description", ""), effects)
	choice.card_reward = data.get("card_reward", {}).duplicate(true)
	choice.lock_reason = data.get("lock_reason", "")
	choice.recovery_route = StringName(data.get("recovery_route", ""))
	choice.requires_flags = EndingDef.to_string_names(data.get("requires_flags", []))
	choice.forbids_flags = EndingDef.to_string_names(data.get("forbids_flags", []))
	choice.requires_cabinets = EndingDef.to_string_names(data.get("requires_cabinets", []))
	choice.set_flags = EndingDef.to_string_names(data.get("set_flags", []))
	for raw_followup in data.get("followup_events", []):
		if raw_followup is Dictionary:
			choice.followup_events.append(raw_followup.duplicate(true))
	choice.story_log = data.get("story_log", "")
	return choice
