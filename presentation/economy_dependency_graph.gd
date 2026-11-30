class_name EconomyDependencyGraph
extends RefCounted

const SIZE := Vector2(1600, 850)
const INDICATORS := ["gdp", "inflation", "unemployment", "confidence"]


static func build(sim: Simulation, next: GameState, focus: String = "", show_all: bool = false, feedback: bool = false) -> Dictionary:
	var graph := {"nodes": [], "edges": [], "size": Vector2(1600, 540), "focus": focus, "title": "经济主干总览", "compact": true, "headings": []}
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
		var value := TextFormatter.fmt(term["value"]) + "%"
		var description := "全部生效修正合计"
		if entry[1] == "confidence":
			value = TextFormatter.fmt(sim.economy.value(sim.state, &"confidence"))
			description = "信心 ÷ 100 后计入增长"
		elif entry[1] == "interest":
			value = TextFormatter.fmt(sim.economy.value(sim.state, &"interest_rate")) + "%"
			description = "利率 ÷ 10 后扣除"
		elif entry[1] == "drag":
			value = TextFormatter.fmt(-float(term["value"])) + "个百分点"
			description = "偏离温和物价区间的增长损失"
		elif entry[1] == "growth_bounds":
			description = "增长上下限造成的调整"
		var node := _node(entry[1], entry[2], value, description, Rect2(), "input", _details(term))
		node["effect"] = float(term["value"])
		inputs.append(node)
	var height := maxf(510, 90 + inputs.size() * 100)
	graph["size"] = Vector2(1600, height)
	var center := height / 2 + 20
	graph["headings"] = [
		{"position": Vector2(35, 35), "text": "01  增长因素"},
		{"position": Vector2(615, 35), "text": "02  本轮计算"},
		{"position": Vector2(1230, 35), "text": "03  完整预测"},
	]
	graph["note"] = "连线数值 = 增长贡献；蓝色增加、橙色减少（不代表好坏）。其他直接影响见下方瀑布图。"
	for index in inputs.size():
		var y := center - (inputs.size() - 1) * 50 + index * 100
		inputs[index]["rect"] = Rect2(35, y - 43, 285, 86)
		graph["nodes"].append(inputs[index])
		_edge(graph, inputs[index]["id"], "growth")
		var edge: Dictionary = graph["edges"].back()
		edge["effect"] = inputs[index]["effect"]
		edge["label"] = ("推动 " if float(edge["effect"]) > 0 else ("拖累 " if float(edge["effect"]) < 0 else "无影响 ")) + TextFormatter.signed(edge["effect"]) + "个百分点"
		edge["label_rect"] = Rect2(345, y - 17, 220, 34)
		edge["via"] = PackedVector2Array([Vector2(580, y), Vector2(580, center)])
		edge["colored_section"] = "source"
	var hub := _node("growth", "实际增长率", TextFormatter.fmt(growth["value"]) + "%", "左侧贡献相加", Rect2(615, center - 53, 315, 106), "hub", _details(growth))
	hub["action"] = "growth"
	graph["nodes"].append(hub)
	for index in INDICATORS.size():
		var id: String = INDICATORS[index]
		var branch := _branch(branches, id)
		var y := center - 150 + index * 100
		var node := _output(sim, branch, "next_" + id, Rect2(1230, y - 43, 335, 86))
		node["current"] = float(branch["current"])
		node["action"] = id
		graph["nodes"].append(node)
		_edge(graph, "growth", node["id"])
		var equation := _branch(branch["children"], "equation")
		var contribution := _branch(equation["children"], "growth")
		var edge: Dictionary = graph["edges"].back()
		edge["effect"] = float(contribution["value"])
		edge["label"] = TextFormatter.signed(contribution["value"]) + " " + _unit(id)
		edge["label_rect"] = Rect2(1000, y - 17, 205, 34)
		edge["via"] = PackedVector2Array([Vector2(970, center), Vector2(970, y)])
		edge["colored_section"] = "destination"
		edge["detail"] = contribution["tooltip"]
	if feedback and next.turn > sim.state.turn:
		graph["size"] = Vector2(1600, height + 145)
		var following := _branch(branches, "growth_next")
		var node := _node("growth_next", "下一轮增长率", TextFormatter.fmt(following["value"]) + "%", "下一轮重新计算，不回填本轮", Rect2(615, height + 15, 475, 96), "hub", _details(following))
		graph["nodes"].append(node)
		for id in ["next_confidence", "next_inflation"]:
			_edge(graph, id, "growth_next", "right", "right")
			var edge: Dictionary = graph["edges"].back()
			edge["feedback"] = true
			var row_y := center + (150 if id == "next_confidence" else -50)
			edge["via"] = PackedVector2Array([Vector2(1585, row_y), Vector2(1585, height + 63)])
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
	graph["headings"] = [
		{"position": Vector2(70, 38), "text": "01  各项贡献"},
		{"position": Vector2(700, 38), "text": "02  相加合计"},
		{"position": Vector2(1200, 38), "text": "03  最终预测"},
	]
	graph["note"] = "蓝色增加数值、橙色减少数值；公式使用当期数据。边界与后续触发独立列出，不重复计算。"
	for index in visible_terms.size():
		var term := visible_terms[index]
		var key := "term_" + String(term["key"])
		var top := (height - (visible_terms.size() - 1) * 138 - 124) / 2
		var stage := "经济公式"
		if term["key"] == "bounds":
			stage = "数值边界"
		elif term["key"] == "later":
			stage = "内阁／到期／自动出牌"
		var node := _node(key, term["title"], TextFormatter.signed(term["value"]), stage + " · " + ("个百分点" if growth else _unit(branch["key"])), Rect2(70, top + index * 138, 400, 124), "input", _details(term))
		node["contribution"] = float(term["value"])
		node["effect"] = float(term["value"])
		graph["nodes"].append(node)
		_edge(graph, key, "total")
		var edge: Dictionary = graph["edges"].back()
		edge["effect"] = float(term["value"])
		edge["via"] = PackedVector2Array([Vector2(620, node["rect"].get_center().y), Vector2(620, center_y + 74)])
		edge["colored_section"] = "source"
	if growth:
		graph["nodes"].append(_node("total", "实际增长率", TextFormatter.fmt(branch["value"]) + "%", "各项贡献合计", Rect2(700, center_y, 350, 148), "hub", _details(branch)))
	else:
		var total := _node("total", "本轮净变化", TextFormatter.signed(branch["value"]), "包含经济公式、边界及后续触发", Rect2(700, center_y, 350, 148), "hub", _details(branch))
		total["value_color"] = EconomyForecast.change_color(sim, branch["indicator"], branch["current"], branch["future"])
		graph["nodes"].append(total)
		graph["nodes"].append(_output(sim, branch, "result", Rect2(1200, center_y, 330, 148)))
		_edge(graph, "total", "result")
		graph["edges"].back()["effect"] = float(branch["value"])
	return graph


static func _output(sim: Simulation, branch: Dictionary, key: String, rect: Rect2) -> Dictionary:
	var suffix := "%" if branch["key"] in ["inflation", "unemployment"] else ""
	var node := _node(key, "预测" + String(branch["title"]), TextFormatter.fmt(branch["future"]) + suffix, "净变化 " + TextFormatter.signed(branch["value"]) + " " + _unit(branch["key"]), rect, "output", _details(branch))
	node["body_color"] = EconomyForecast.change_color(sim, branch["indicator"], branch["current"], branch["future"])
	return node


static func _unit(id: String) -> String:
	return {"gdp": "GDP", "inflation": "个百分点", "unemployment": "个百分点", "confidence": "信心点"}.get(id, "个百分点")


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
