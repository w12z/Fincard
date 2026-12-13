class_name EconomyEventDef
extends RefCounted

var id: StringName
var title: String
var description: String
var effects: Array[Effect] = []
var choices: Array[EventChoice] = []
var min_turn: int = 1
var max_turn: int = 0
var cooldown: int = 6
var act: String = ""
var art_id: StringName = &""
var requires_route: StringName = &""
var requires_flags: Array[StringName] = []
var forbids_flags: Array[StringName] = []
var set_flags: Array[StringName] = []
var followup_events: Array[Dictionary] = []
var story_log: String = ""


func has_choices() -> bool:
	return not choices.is_empty()


static func from_dict(data: Dictionary) -> EconomyEventDef:
	var event := EconomyEventDef.new()
	event.id = StringName(data.get("id", ""))
	event.title = data.get("title", "")
	event.description = data.get("description", "")
	event.min_turn = int(data.get("min_turn", 1))
	event.max_turn = int(data.get("max_turn", 0))
	event.cooldown = int(data.get("cooldown", 6))
	event.act = data.get("act", "")
	event.art_id = StringName(data.get("art_id", ""))
	event.requires_route = StringName(data.get("requires_route", ""))
	event.requires_flags = EndingDef.to_string_names(data.get("requires_flags", []))
	event.forbids_flags = EndingDef.to_string_names(data.get("forbids_flags", []))
	event.set_flags = EndingDef.to_string_names(data.get("set_flags", []))
	for raw_followup in data.get("followup_events", []):
		if raw_followup is Dictionary:
			event.followup_events.append(raw_followup.duplicate(true))
	event.story_log = data.get("story_log", "")
	for raw in data.get("effects", []):
		event.effects.append(Effect.from_dict(raw))
	for raw in data.get("choices", []):
		event.choices.append(EventChoice.from_dict(raw))
	return event
