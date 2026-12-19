class_name InterludeDef
extends RefCounted

var id: StringName
var scenario: StringName = &""
var trigger: StringName = &""
var event_id: StringName = &""
var requires_route: StringName = &""
var requires_flags: Array[StringName] = []
var chapter_tag: String = ""
var title: String = ""
var subtitle: String = ""
var lines: Array[Dictionary] = []


static func from_dict(data: Dictionary) -> InterludeDef:
	var item := InterludeDef.new()
	item.id = StringName(data.get("id", ""))
	item.scenario = StringName(data.get("scenario", ""))
	item.trigger = StringName(data.get("trigger", ""))
	item.event_id = StringName(data.get("event_id", ""))
	item.requires_route = StringName(data.get("requires_route", ""))
	item.requires_flags = EndingDef.to_string_names(data.get("requires_flags", []))
	item.chapter_tag = str(data.get("chapter_tag", ""))
	item.title = str(data.get("title", ""))
	item.subtitle = str(data.get("subtitle", ""))
	for raw_line in data.get("lines", []):
		if raw_line is Dictionary:
			item.lines.append(raw_line.duplicate(true))
	return item


func matches(state: GameState, p_trigger: StringName, p_event_id: StringName = &"") -> bool:
	if state == null or lines.is_empty():
		return false
	if trigger != p_trigger:
		return false
	if scenario != &"" and state.scenario_id != scenario:
		return false
	if p_trigger == &"before_event" and event_id != p_event_id:
		return false
	if requires_route != &"" and StringName(state.flags.get("recovery_route", "")) != requires_route:
		return false
	for flag in requires_flags:
		if not state.flags.has(flag) and not state.flags.has(String(flag)):
			return false
	return true
