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
	tooltip_text = "经济关系图"
	for state: String in ["normal", "hover", "pressed", "focus", "disabled"]:
		var hovered: bool = state in ["hover", "pressed", "focus"]
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.99, 0.97, 0.94, 0.68 if hovered else 0.42)
		style.border_color = UiTheme.BRASS if hovered else Color(UiTheme.PRUSSIAN.r, UiTheme.PRUSSIAN.g, UiTheme.PRUSSIAN.b, 0.48)
		style.set_border_width_all(0)
		style.border_width_left = 3 if hovered else 2
		style.corner_radius_top_left = 2
		style.corner_radius_top_right = 14
		style.corner_radius_bottom_right = 4
		style.corner_radius_bottom_left = 10
		add_theme_stylebox_override(state, style)
	resized.connect(queue_redraw)


func render(data: Dictionary) -> void:
	graph = data
	disabled = graph["nodes"].is_empty()
	queue_redraw()


func _get_tooltip(at_position: Vector2) -> String:
	for node: Dictionary in graph["nodes"]:
		var rect: Rect2 = node_rects.get(node["id"], Rect2())
		if rect.has_point(at_position):
			return "%s  %s\n%s" % [node["title"], node["value"], node["body"]]
	return tooltip_text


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
	draw_string(font, Vector2(14, 27), "增长传导", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UiTheme.INK)
	draw_string(font, Vector2(size.x - 74, 27), "明细  ↗", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiTheme.ACCENT_DARK)
	node_rects.clear()
	if graph["nodes"].is_empty():
		draw_string(font, Vector2(15, size.y / 2), "完成选择后显示", HORIZONTAL_ALIGNMENT_CENTER, size.x - 30, 13, UiTheme.MUTED)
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
	var node_width := 76.0
	var top := 44.0
	var height := size.y - 56
	for nodes: Array in [inputs, outputs]:
		for index in nodes.size():
			var node: Dictionary = nodes[index]
			var step := height / maxf(nodes.size(), 4)
			var y := top + (height - nodes.size() * step) / 2 + index * step
			var x := 12.0 if node["kind"] == "input" else size.x - node_width - 12
			node_rects[node["id"]] = Rect2(x, y, node_width, step)
	var hub_rect := Rect2(size.x / 2 - 32, top + height / 2 - 32, 64, 64)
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
		var effect := float(edge.get("effect", 0))
		var color := UiTheme.MUTED if is_zero_approx(effect) else (UiTheme.ACCENT if effect > 0 else UiTheme.BRASS)
		var active := _changed.has(edge["from"]) or _changed.has(edge["to"])
		var strength := _strength if active else 0.0
		draw_polyline(curve.get_baked_points(), Color(color, 0.55 + strength * 0.45), 1.6 + strength * 1.6, true)
		draw_colored_polygon(PackedVector2Array([b, b + Vector2(-6, -4), b + Vector2(-6, 4)]), color)
	for node: Dictionary in inputs + outputs + ([hub] if not hub.is_empty() else []):
		var rect: Rect2 = node_rects[node["id"]]
		var center := rect.get_center()
		var strength := _strength if _changed.has(node["id"]) else 0.0
		if node["kind"] == "hub":
			draw_circle(center, 32, UiTheme.ACCENT_DARK, true, -1, true)
			draw_circle(center, 28, UiTheme.BRASS.lightened(0.32), false, 1 + strength * 2, true)
			draw_string(font, center + Vector2(-17, 6), "增长", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UiTheme.BONE)
			continue
		var input: bool = node["kind"] == "input"
		var title: String = {"growth_bounds": "上下限", "next_gdp": "GDP", "next_inflation": "通胀", "next_unemployment": "失业率", "next_confidence": "信心"}.get(node["id"], node["title"])
		var pos := Vector2(rect.position.x + (0 if input else 7), center.y + 5).round()
		if strength > 0:
			draw_rect(rect.grow(-2), Color(UiTheme.BRASS, 0.18 * strength))
		draw_string(font, pos, title, HORIZONTAL_ALIGNMENT_LEFT, 74, 16, UiTheme.INK)
