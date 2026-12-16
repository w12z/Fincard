extends RefCounted
## Build navigation from scenario schedules, queued events and story flags.
## A dependency is not a promise that the target wins the ending priority test.
const Chapters := {"arc_boom": "腾飞", "arc_reform": "改革"}
const Special := {
	"story_demonstrated": "已试行两种不同的腾飞牌",
	"arc_boom": "通过复苏评审且未经托管",
	"arc_reform": "评审未通过或曾由议会托管",
}
var rows := {}
var inputs := {}
var outputs := {}
var docs
var routes := {}


func _init(source) -> void:
	docs = source
	for key: String in docs.records:
		if key.begins_with("scenarios/"):
			_scenario(key)
	for key: String in docs.records:
		if not key.begins_with("events/") and not key.begins_with("endings/"):
			continue
		var d: Dictionary = docs.records[key]
		_link(key, d, -1)
		var choices: Array = d.get("choices", [])
		for i in choices.size():
			_link(key, choices[i], i)


static func chapter(d: Dictionary) -> String:
	for flag in Chapters:
		if flag in d.get("requires_flags", []):
			return flag
	return ""


func _link(key: String, d: Dictionary, i: int) -> void:
	for flag in d.get("set_flags", []):
		if not inputs.has(flag):
			inputs[flag] = []
		inputs[flag].append({"key": key, "choice": i})
	for kind in ["requires_flags", "forbids_flags"]:
		for flag in d.get(kind, []):
			if not outputs.has(flag):
				outputs[flag] = []
			outputs[flag].append({"key": key, "choice": i, "excluded": kind == "forbids_flags"})


func _scenario(key: String) -> void:
	var scenario: Dictionary = docs.records[key]
	routes.merge(scenario.get("recovery_routes", {}))
	var list: Array = []
	rows[scenario.id] = list
	var queue: Array = scenario.scheduled_events.duplicate(true)
	var seen := {}
	while not queue.is_empty():
		var entry: Dictionary = queue.pop_front()
		var event := "events/" + str(entry.event)
		if seen.has(event) or not docs.records.has(event):
			continue
		seen[event] = true
		var d: Dictionary = docs.records[event]
		var route: String = entry.get("route", d.get("requires_route", ""))
		var phase := "末" if entry.get("phase", "") == "turn_end" else ""
		var turn := int(entry.turn)
		var label := "%02d%s" % [turn, phase]
		if entry.has("origin"):
			label += " · 回访"
		list.append({"key": event, "route": route, "chapter": chapter(d), "turn": turn,
			"label": label, "kind": "event", "origin": entry.get("origin", "")})
		for part in [d] + d.get("choices", []):
			for future in part.get("followup_events", []):
				queue.append({"event": future.event, "origin": event,
					"turn": turn + maxi(1, int(future.get("delay", 1)))})
	list.sort_custom(func(a, b): return a.turn < b.turn)
	for event in scenario.get("event_pool", []):
		list.append({"key": "events/" + event, "route": "", "chapter": "", "turn": 0, "label": "随机", "kind": "random"})
	var endings: Array = scenario.get("endings", []).duplicate()
	endings.sort_custom(func(a, b): return a.get("priority", 0) > b.get("priority", 0))
	for end in endings:
		var arc := chapter(end)
		var label := "胜" if end.outcome == "won" else "负"
		var kind := "ending"
		if arc == "" and scenario.goal.has("review"):
			kind = "review" if label == "胜" else "early"
			label = "评审" if kind == "review" else "危机"
		list.append({"key": "endings/%s/%s" % [scenario.id, end.id], "route": end.get("requires_route", ""),
			"chapter": arc, "turn": 0, "label": label, "kind": kind})


func compatible(source: String, target: String) -> bool:
	var left: Dictionary = docs.records[source]
	var right: Dictionary = docs.records[target]
	var a: String = left.get("requires_route", "")
	var b: String = right.get("requires_route", "")
	if a != "" and b != "" and a != b:
		return false
	return chapter(left) == "" or chapter(right) == "" or chapter(left) == chapter(right)


func group(row: Dictionary) -> String:
	match row.kind:
		"review": return "评审标题"
		"early": return "前期危机与兜底结局"
		"random": return "随机事件"
	if row.route != "":
		return routes.get(row.route, row.route)
	if row.kind == "ending":
		return "结局"
	if row.chapter != "" or row.turn >= 40:
		return "评审与续篇共用事件"
	return "主线与回访"


func info(scenario: String, key: String) -> Dictionary:
	for row in rows[scenario]:
		if row.key == key:
			return row
	return {}


func path_rows(scenario: String, route: String, arc: String) -> Array:
	var result := []
	for row in rows[scenario]:
		if row.kind not in ["event", "ending"]:
			continue
		if row.route != "" and row.route != route:
			continue
		if row.chapter != "" and row.chapter != arc:
			continue
		result.append(row)
	return result
