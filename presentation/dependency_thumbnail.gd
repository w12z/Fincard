class_name DependencyThumbnail
extends Button

var graph: Dictionary = {"nodes": [], "edges": []}
var node_rects: Dictionary = {}
var _changed: Dictionary = {}
var _pulse: Tween
var _strength := 0.0:
	set(value):
		_strength = value
		queue_redraw()


func _init() -> void:
	name = "DependencyThumbnail"
	custom_minimum_size = Vector2(280, 230)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "经济关系图（实时）\n点击放大：上方依赖关系，下方四个指标的贡献瀑布图。"
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var border := UiTheme.ACCENT if state in ["hover", "pressed", "focus"] else UiTheme.PANEL_BORDER
		add_theme_stylebox_override(state, UiTheme._panel_style(Color("f7faff"), border, 10, 2 if state in ["hover", "pressed", "focus"] else 1, 0))
	resized.connect(queue_redraw)


func render(data: Dictionary) -> void:
	graph = data
	disabled = graph["nodes"].is_empty()
	queue_redraw()


func highlight_changes(ids: Dictionary) -> void:
	_changed = ids.duplicate()
	if _pulse != null:
		_pulse.kill()
	_strength = 1.0 if not ids.is_empty() else 0.0
	if not ids.is_empty() and is_inside_tree():
		_pulse = create_tween()
		_pulse.tween_interval(1.6)
		_pulse.tween_property(self, "_strength", 0.0, 0.65)


func _draw() -> void:
	var font := get_theme_default_font()
	draw_string(font, Vector2(12, 24), "经济关系图", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiTheme.ACCENT_DARK)
	draw_string(font, Vector2(size.x - 42, 23), "实时", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UiTheme.MUTED)
	node_rects.clear()
	if graph["nodes"].is_empty():
		draw_string(font, Vector2(15, size.y / 2), "完成当前选择后显示", HORIZONTAL_ALIGNMENT_CENTER, size.x - 30, 13, UiTheme.MUTED)
		return
	var inputs: Array[Dictionary] = []
	var outputs: Array[Dictionary] = []
	var hub: Dictionary = {}
	for node: Dictionary in graph["nodes"]:
		if node["id"] == "growth":
			hub = node
		elif node["kind"] == "input":
			inputs.append(node)
		elif node["kind"] == "output":
			outputs.append(node)
	var node_width := (size.x - 54) / 3
	var top := 42.0
	var height := size.y - 74
	for nodes: Array in [inputs, outputs]:
		for index in nodes.size():
			var node: Dictionary = nodes[index]
			var step := height / maxf(nodes.size(), 4)
			var y := top + (height - nodes.size() * step) / 2 + index * step
			var x := 10.0 if node["kind"] == "input" else size.x - node_width - 10
			node_rects[node["id"]] = Rect2(x, y, node_width, minf(35, step - 5))
	var hub_rect := Rect2((size.x - node_width) / 2, top + height / 2 - 23, node_width, 46)
	node_rects["growth"] = hub_rect
	for edge: Dictionary in graph["edges"]:
		if not node_rects.has(edge["from"]) or not node_rects.has(edge["to"]):
			continue
		var from: Rect2 = node_rects[edge["from"]]
		var to: Rect2 = node_rects[edge["to"]]
		var a := Vector2(from.end.x, from.get_center().y)
		var b := Vector2(to.position.x, to.get_center().y)
		var curve := Curve2D.new()
		var handle := (b.x - a.x) * 0.5
		curve.add_point(a, Vector2.ZERO, Vector2(handle, 0))
		curve.add_point(b, Vector2(-handle, 0), Vector2.ZERO)
		var color := DependencyCanvas.effect_color(float(edge.get("effect", 0)))
		draw_polyline(curve.get_baked_points(), color, 1.3, true)
		draw_colored_polygon(PackedVector2Array([b, b + Vector2(-4, -3), b + Vector2(-4, 3)]), color)
	for node: Dictionary in inputs + outputs + ([hub] if not hub.is_empty() else []):
		var rect: Rect2 = node_rects[node["id"]]
		var color := UiTheme.ACCENT_DARK if node["kind"] == "input" else (Color("7850af") if node["kind"] == "hub" else Color("16836b"))
		draw_style_box(UiTheme._panel_style(Color.WHITE, color, 4, 1, 0), rect)
		var title: String = {"growth": "增长率", "next_gdp": "GDP", "next_inflation": "通胀", "next_unemployment": "失业率", "next_confidence": "信心"}.get(node["id"], node["title"])
		var value := String(node["value"]).replace("个百分点", "")
		var tight := rect.size.y < 30
		draw_string(font, rect.position + Vector2(4, 10 if tight else 12), title, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 8, 9 if tight else 10, color)
		draw_string(ImpactText.NUMBER_FONT, rect.position + Vector2(4, 21 if tight else (26 if rect.size.y < 40 else 34)), value, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 8, 10 if tight else 11, ImpactText.GOLD)
		if _changed.has(node["id"]) and _strength > 0:
			draw_style_box(UiTheme._panel_style(Color.TRANSPARENT, Color(0.06, 0.62, 0.73, _strength), 6, 2, 0), rect.grow(2))
	draw_string(font, Vector2(12, size.y - 12), "点击放大查看  ↗", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UiTheme.ACCENT_DARK)
