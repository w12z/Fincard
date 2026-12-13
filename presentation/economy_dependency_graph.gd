class_name EconomyDependencyGraph
extends RefCounted

const SIZE := Vector2(1600, 850)


static func build(sim: Simulation, next: GameState, focus: String = "", show_all: bool = false, feedback: bool = false) -> Dictionary:
	var graph := {"nodes": [], "edges": [], "size": Vector2(1600, 540), "focus": focus, "title": "经济关系总览", "compact": true, "headings": []}
	if next == null:
		return graph
	var branches := EconomyCalculation.branches(sim, next)
	if focus == "growth":
		return _local(graph, sim, _branch(branches, "growth_now"), show_all, true)
	if focus in EconomyCalculation.INDICATOR_IDS:
		return _local(graph, sim, _branch(branches, focus), show_all, false)
	graph["focus"] = ""
	var growth := _branch(branches, "growth_now")
	var contributions: Array = growth["children"]
	var inputs: Array[Dictionary] = []
	for entry in [["gdp_auto", "potential", "潜在增长"], ["confidence", "confidence", "信心"], ["interest", "interest", "利率"], ["prices", "drag", "物价拖累"], ["bounds", "growth_bounds", "增长率上下限"]]:
		var term := _branch(contributions, entry[0])
		if term.is_empty() or (not show_all and is_zero_approx(float(term["value"]))):
			continue
		var value := TextFormatter.fmt(term["value"]) + "%"
		var short_value := ""
		var description := "当前加成合计"
		if entry[1] == "confidence":
			value = TextFormatter.fmt(sim.economy.value(sim.state, &"confidence"))
			description = "信心 ÷ 100 后计入增长"
		elif entry[1] == "interest":
			value = TextFormatter.fmt(sim.economy.value(sim.state, &"interest_rate")) + "%"
			description = "利率 ÷ 10 后扣除"
		elif entry[1] == "drag":
			value = TextFormatter.fmt(-float(term["value"])) + "个百分点"
			short_value = TextFormatter.fmt(-float(term["value"])) + "%"
			description = "偏离温和物价区间的增长损失"
		elif entry[1] == "growth_bounds":
			description = "触及增长上下限"
		var node := _node(entry[1], entry[2], value, description, Rect2(), "input", details(term))
		if short_value != "":
			node["short_value"] = short_value
		node["effect"] = float(term["value"])
		inputs.append(node)
	var height := maxf(510, 90 + inputs.size() * 100)
	graph["size"] = Vector2(1600, height)
	var center := height / 2 + 20
	graph["headings"] = [
		{"position": Vector2(35, 35), "text": "01  增长因素"},
		{"position": Vector2(615, 35), "text": "02  本回合计算"},
		{"position": Vector2(1230, 35), "text": "03  预计结果"},
	]
	graph["note"] = "连线表示增长带动：蓝色上升，橙色下降；其他影响见下方拆解图。"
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
	var hub := _node("growth", "实际增长率", TextFormatter.fmt(growth["value"]) + "%", "左侧各项相加", Rect2(615, center - 53, 315, 106), "hub", details(growth))
	hub["action"] = "growth"
	graph["nodes"].append(hub)
	for index in EconomyCalculation.INDICATOR_IDS.size():
		var id: String = EconomyCalculation.INDICATOR_IDS[index]
		var branch := _branch(branches, id)
		var y := center - 150 + index * 100
		var node := _output(sim, branch, "next_" + id, Rect2(1230, y - 43, 335, 86))
		node["action"] = id
		graph["nodes"].append(node)
		_edge(graph, "growth", node["id"])
		var equation := _branch(branch["children"], "equation")
		var contribution := _branch(equation["children"], "growth")
		var edge: Dictionary = graph["edges"].back()
		edge["effect"] = float(contribution["value"])
		edge["label"] = TextFormatter.signed(contribution["value"]) + " " + EconomyCalculation.unit(id)
		edge["label_rect"] = Rect2(1000, y - 17, 205, 34)
		edge["via"] = PackedVector2Array([Vector2(970, center), Vector2(970, y)])
		edge["colored_section"] = "destination"
	if feedback and next.turn > sim.state.turn:
		graph["size"] = Vector2(1600, height + 145)
		var following := _branch(branches, "growth_next")
		var node := _node("growth_next", "下回合增长率", TextFormatter.fmt(following["value"]) + "%", "将在下回合重新结算", Rect2(615, height + 15, 475, 96), "hub", details(following))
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
	graph["title"] = ("实际增长率" if growth else branch["title"]) + " · 影响明细"
	var terms: Array[Dictionary] = []
	if growth:
		terms.assign(branch["children"])
	else:
		terms = EconomyCalculation.flatten_terms(branch)
	var visible_terms: Array[Dictionary] = []
	for term in terms:
		if show_all or not is_zero_approx(float(term["value"])):
			visible_terms.append(term)
	if visible_terms.is_empty():
		visible_terms.append({"key": "zero", "title": "本回合无变化", "value": 0.0, "tooltip": "本回合无变动。", "children": []})
	var height := maxf(850, visible_terms.size() * 138 + 180)
	graph["size"] = Vector2(1600, height)
	var center_y := height / 2 - 74
	graph["headings"] = [
		{"position": Vector2(70, 38), "text": "01  各项影响"},
		{"position": Vector2(700, 38), "text": "02  相加合计"},
		{"position": Vector2(1200, 38), "text": "03  预计结果"},
	]
	graph["note"] = "蓝色上升、橙色下降，按当前值同步计算。"
	for index in visible_terms.size():
		var term := visible_terms[index]
		var key := "term_" + String(term["key"])
		var top := (height - (visible_terms.size() - 1) * 138 - 124) / 2
		var stage := "经济公式"
		if term["key"] == "bounds":
			stage = "上下限修正"
		elif term["key"] == "later":
			stage = "内阁与附加效果"
		var node := _node(key, term["title"], TextFormatter.signed(term["value"]), stage + " · " + ("个百分点" if growth else EconomyCalculation.unit(branch["key"])), Rect2(70, top + index * 138, 400, 124), "input", details(term))
		node["contribution"] = float(term["value"])
		node["effect"] = float(term["value"])
		graph["nodes"].append(node)
		_edge(graph, key, "total")
		var edge: Dictionary = graph["edges"].back()
		edge["effect"] = float(term["value"])
		edge["via"] = PackedVector2Array([Vector2(620, node["rect"].get_center().y), Vector2(620, center_y + 74)])
		edge["colored_section"] = "source"
	if growth:
		graph["nodes"].append(_node("total", "实际增长率", TextFormatter.fmt(branch["value"]) + "%", "各项贡献合计", Rect2(700, center_y, 350, 148), "hub", details(branch)))
	else:
		var total := _node("total", "本回合净变化", TextFormatter.signed(branch["value"]), "已含全部结算与触发", Rect2(700, center_y, 350, 148), "hub", details(branch))
		total["value_color"] = EconomyForecast.change_color(sim, branch["indicator"], branch["current"], branch["future"])
		graph["nodes"].append(total)
		graph["nodes"].append(_output(sim, branch, "result", Rect2(1200, center_y, 330, 148)))
		_edge(graph, "total", "result")
		graph["edges"].back()["effect"] = float(branch["value"])
	return graph


static func _output(sim: Simulation, branch: Dictionary, key: String, rect: Rect2) -> Dictionary:
	var suffix := EconomyCalculation.suffix(String(branch["key"]))
	var node := _node(key, "预测" + String(branch["title"]), TextFormatter.fmt(branch["future"]) + suffix, "净变化 " + TextFormatter.signed(branch["value"]) + " " + EconomyCalculation.unit(branch["key"]), rect, "output", details(branch))
	node["body_color"] = EconomyForecast.change_color(sim, branch["indicator"], branch["current"], branch["future"])
	node["delta_value"] = float(branch["value"])
	node["future_value"] = float(branch["future"])
	return node


static func details(branch: Dictionary, depth: int = 0) -> String:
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
			var nested := details(child, depth + 1)
			if nested != "":
				rows.append(nested)
	return "\n".join(rows).strip_edges()


static func _branch(nodes: Array, key: String) -> Dictionary:
	for node: Dictionary in nodes:
		if node["key"] == key:
			return node
	return {}


static func _node(id: String, title: String, value: String, body: String, rect: Rect2, kind: String, detail_text: String) -> Dictionary:
	return {"id": id, "title": title, "value": value, "body": body, "rect": rect, "kind": kind, "tooltip": detail_text, "action": ""}


static func _edge(graph: Dictionary, from: String, to: String, from_port: String = "right", to_port: String = "left") -> void:
	graph["edges"].append({"from": from, "to": to, "from_port": from_port, "to_port": to_port})
