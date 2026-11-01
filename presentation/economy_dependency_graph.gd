class_name EconomyDependencyGraph
extends RefCounted

const SIZE := Vector2(1600, 850)
const INDICATORS := ["gdp", "inflation", "unemployment", "confidence"]


static func build(sim: Simulation, next: GameState, focus: String = "", show_all: bool = false, feedback: bool = false) -> Dictionary:
	var graph := {"nodes": [], "edges": [], "size": Vector2(1600, 580), "focus": focus, "title": "经济主干总览", "compact": true}
	if next == null:
		return graph
	var branches := EconomyCalculation.branches(sim, next)
	if focus == "growth":
		return _local(graph, sim, _branch(branches, "growth_now"), show_all, true)
	if focus in INDICATORS:
		return _local(graph, sim, _branch(branches, focus), show_all, false)
	graph["focus"] = ""
	var growth := _branch(branches, "growth_now")
	var contributions: Array = growth["children"]
	var inputs: Array[Dictionary] = []
	for entry in [["gdp_auto", "potential", "潜在增长"], ["confidence", "confidence", "信心"], ["interest", "interest", "利率"], ["prices", "drag", "物价拖累"], ["bounds", "growth_bounds", "增长率边界"]]:
		var term := _branch(contributions, entry[0])
		if term.is_empty() or (not show_all and is_zero_approx(float(term["value"]))):
			continue
		var value := TextFormatter.signed(term["value"])
		if entry[1] == "confidence":
			value = TextFormatter.fmt(sim.economy.value(sim.state, &"confidence"))
		elif entry[1] == "interest":
			value = TextFormatter.fmt(sim.economy.value(sim.state, &"interest_rate")) + "%"
		var node := _node(entry[1], entry[2], value, "点击查看计算与来源", Rect2(), "input", _details(term))
		inputs.append(node)
	for index in inputs.size():
		inputs[index]["rect"] = Rect2(70, 50 + (5 - inputs.size()) * 50 + index * 106, 310, 104)
		graph["nodes"].append(inputs[index])
		_edge(graph, inputs[index]["id"], "growth")
	var hub := _node("growth", "实际增长率", TextFormatter.fmt(growth["value"]) + "%", "点击查看增长公式", Rect2(620, 245, 330, 104), "hub", _details(growth))
	hub["action"] = "growth"
	graph["nodes"].append(hub)
	for index in INDICATORS.size():
		var id: String = INDICATORS[index]
		var branch := _branch(branches, id)
		var node := _output(sim, branch, "next_" + id, Rect2(1200, 65 + index * 120, 330, 104))
		node["action"] = id
		graph["nodes"].append(node)
		_edge(graph, "growth", node["id"])
	if feedback and next.turn > sim.state.turn:
		graph["size"] = Vector2(1600, 760)
		var following := _branch(branches, "growth_next")
		var node := _node("growth_next", "下一轮增长率", TextFormatter.fmt(following["value"]) + "%", "更新后的信心、物价与修正参与下一轮", Rect2(620, 625, 520, 104), "hub", _details(following))
		graph["nodes"].append(node)
		_edge(graph, "next_confidence", "growth_next", "bottom", "right")
		_edge(graph, "next_inflation", "growth_next", "left", "top")
	return graph


static func _local(graph: Dictionary, sim: Simulation, branch: Dictionary, show_all: bool, growth: bool) -> Dictionary:
	graph["compact"] = false
	graph["title"] = ("实际增长率" if growth else branch["title"]) + " · 局部依赖"
	var terms: Array[Dictionary] = []
	if growth:
		terms.assign(branch["children"])
	else:
		var equation := _branch(branch["children"], "equation")
		terms.assign(equation["children"])
		for child: Dictionary in branch["children"]:
			if child["key"] != "equation":
				terms.append(child)
	var visible_terms: Array[Dictionary] = []
	for term in terms:
		if show_all or not is_zero_approx(float(term["value"])):
			visible_terms.append(term)
	if visible_terms.is_empty():
		visible_terms.append({"key": "zero", "title": "本轮无变化", "value": 0.0, "tooltip": "所有贡献均为0。", "children": []})
	var height := maxf(850, visible_terms.size() * 138 + 180)
	graph["size"] = Vector2(1600, height)
	var center_y := height / 2 - 74
	for index in visible_terms.size():
		var term := visible_terms[index]
		var key := "term_" + String(term["key"])
		var top := (height - (visible_terms.size() - 1) * 138 - 124) / 2
		var node := _node(key, term["title"], TextFormatter.signed(term["value"]), "点击查看代入值与来源", Rect2(70, top + index * 138, 400, 124), "input", _details(term))
		node["contribution"] = float(term["value"])
		graph["nodes"].append(node)
		_edge(graph, key, "total")
	if growth:
		graph["nodes"].append(_node("total", "实际增长率", TextFormatter.fmt(branch["value"]) + "%", "各项贡献合计", Rect2(700, center_y, 350, 148), "hub", _details(branch)))
	else:
		var total := _node("total", "本轮净变化", TextFormatter.signed(branch["value"]), "包含经济公式、边界及后续触发", Rect2(700, center_y, 350, 148), "hub", _details(branch))
		total["value_color"] = EconomyForecast.change_color(sim, branch["indicator"], branch["current"], branch["future"])
		graph["nodes"].append(total)
		graph["nodes"].append(_output(sim, branch, "result", Rect2(1200, center_y, 330, 148)))
		_edge(graph, "total", "result")
	return graph


static func _output(sim: Simulation, branch: Dictionary, key: String, rect: Rect2) -> Dictionary:
	var node := _node(key, "预测" + String(branch["title"]), TextFormatter.fmt(branch["future"]), "本轮 " + TextFormatter.signed(branch["value"]), rect, "output", _details(branch))
	node["body_color"] = EconomyForecast.change_color(sim, branch["indicator"], branch["current"], branch["future"])
	return node


static func _row_y(index: int, count: int, span: float) -> float:
	return 60 + (span - count * 132) / 2 + index * 165


static func _details(branch: Dictionary, depth: int = 0) -> String:
	var rows := PackedStringArray()
	if depth == 0:
		rows.append(String(branch.get("tooltip", "")))
	for child: Dictionary in branch.get("children", []):
		var text := String(child["title"])
		if not child.has("text"):
			text += "  " + TextFormatter.signed(child["value"])
		rows.append("  ".repeat(depth) + text)
		if not String(child.get("tooltip", "")).is_empty():
			rows.append("  ".repeat(depth + 1) + String(child["tooltip"]))
		if depth < 3:
			var nested := _details(child, depth + 1)
			if nested != "":
				rows.append(nested)
	return "\n".join(rows).strip_edges()


static func _branch(nodes: Array, key: String) -> Dictionary:
	for node: Dictionary in nodes:
		if node["key"] == key:
			return node
	return {}


static func _node(id: String, title: String, value: String, body: String, rect: Rect2, kind: String, details: String) -> Dictionary:
	return {"id": id, "title": title, "value": value, "body": body, "rect": rect, "kind": kind, "tooltip": details, "action": ""}


static func _edge(graph: Dictionary, from: String, to: String, from_port: String = "right", to_port: String = "left") -> void:
	graph["edges"].append({"from": from, "to": to, "from_port": from_port, "to_port": to_port})
