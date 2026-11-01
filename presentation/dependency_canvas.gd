class_name DependencyCanvas
extends Control

signal node_activated(id: String)

var graph := {"nodes": [], "edges": []}
var cards: Dictionary = {}
var selected := ""
var _highlight: Dictionary = {}
var _highlight_tween: Tween
var highlight_strength := 0.0:
	set(value):
		highlight_strength = value
		queue_redraw()


func _init() -> void:
	size = EconomyDependencyGraph.SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func render(data: Dictionary) -> void:
	graph = data
	size = graph.get("size", EconomyDependencyGraph.SIZE)
	for child in get_children():
		remove_child(child)
		child.queue_free()
	cards.clear()
	for node: Dictionary in graph["nodes"]:
		var compact := bool(graph.get("compact", false))
		var button := Button.new()
		button.name = node["id"]
		button.position = node["rect"].position
		button.size = node["rect"].size
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		# Node clicks must not bubble into the blank-canvas pan gesture.
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		var color := _color(node["kind"])
		for state in ["normal", "hover", "pressed", "focus"]:
			button.add_theme_stylebox_override(state, UiTheme._panel_style(Color.WHITE.lerp(color, 0.07 if state == "normal" else 0.16), color, 12, 3 if node["kind"] == "hub" else 2, 12))
		var margin := MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for edge in ["left", "right", "top", "bottom"]:
			margin.add_theme_constant_override("margin_" + edge, 9 if compact else 14)
		button.add_child(margin)
		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 3 if compact else 6)
		margin.add_child(content)
		var title := Label.new()
		title.text = node["title"]
		title.add_theme_font_size_override("font_size", 18 if compact else 19)
		title.add_theme_color_override("font_color", color)
		content.add_child(title)
		var value := Label.new()
		value.text = node["value"]
		value.add_theme_font_override("font", ImpactText.NUMBER_FONT)
		value.add_theme_font_size_override("font_size", 22 if compact else (23 if node["kind"] == "output" else 26))
		value.add_theme_color_override("font_color", node.get("value_color", ImpactText.GOLD))
		content.add_child(value)
		var body := Label.new()
		body.text = node["body"]
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_theme_font_size_override("font_size", 14 if compact else 16)
		body.add_theme_color_override("font_color", node.get("body_color", UiTheme.MUTED))
		content.add_child(body)
		_ignore_mouse(margin)
		button.tooltip_text = node["title"] + "\n" + node["value"] + "\n" + node["body"] + "\n" + node["tooltip"]
		button.pressed.connect(func() -> void:
			selected = node["id"]
			node_activated.emit(selected)
		)
		add_child(button)
		cards[node["id"]] = button
	if not cards.has(selected):
		selected = ""
	queue_redraw()


func highlight_changes(ids: Dictionary) -> void:
	_highlight = ids.duplicate()
	if _highlight_tween != null:
		_highlight_tween.kill()
	highlight_strength = 1.0 if not ids.is_empty() else 0.0
	if not ids.is_empty() and is_inside_tree():
		_highlight_tween = create_tween()
		_highlight_tween.tween_interval(1.6)
		_highlight_tween.tween_property(self, "highlight_strength", 0.0, 0.65)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(70, 35), "贡献来源" if graph.get("focus", "") != "" else "影响增长的因素", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UiTheme.MUTED)
	draw_string(font, Vector2(1200, 35), "预测结果", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UiTheme.MUTED)
	for edge: Dictionary in graph["edges"]:
		if not cards.has(edge["from"]) or not cards.has(edge["to"]):
			continue
		var changed := _highlight.has(edge["from"]) and _highlight.has(edge["to"])
		var color := Color("9076ba").lerp(Color("0f9fba"), highlight_strength if changed else 0.0)
		var a := _port(cards[edge["from"]].get_rect(), edge["from_port"])
		var b := _port(cards[edge["to"]].get_rect(), edge["to_port"])
		var curve := Curve2D.new()
		var length := maxf(70, absf(b.x - a.x) * 0.45)
		curve.add_point(a, Vector2.ZERO, _direction(edge["from_port"]) * length)
		curve.add_point(b, _direction(edge["to_port"]) * length, Vector2.ZERO)
		var points := curve.get_baked_points()
		if edge.has("via"):
			points = PackedVector2Array([a])
			points.append_array(edge["via"])
			points.append(b)
		draw_polyline(points, color, 2.5 + (2 * highlight_strength if changed else 0.0), true)
		var direction := (b - points[maxi(0, points.size() - 2)]).normalized()
		draw_colored_polygon(PackedVector2Array([b, b - direction.rotated(0.45) * 13, b - direction.rotated(-0.45) * 13]), color)
	if highlight_strength > 0:
		for id in _highlight:
			if cards.has(id):
				var color := Color("0f9fba")
				color.a = highlight_strength
				var style := UiTheme._panel_style(Color.TRANSPARENT, color, 15, 4, 0)
				draw_style_box(style, cards[id].get_rect().grow(5))


static func _port(rect: Rect2, side: String) -> Vector2:
	match side:
		"right": return Vector2(rect.end.x, rect.get_center().y)
		"left": return Vector2(rect.position.x, rect.get_center().y)
		"top": return Vector2(rect.get_center().x, rect.position.y)
	return Vector2(rect.get_center().x, rect.end.y)


static func _direction(side: String) -> Vector2:
	return {"right": Vector2.RIGHT, "left": Vector2.LEFT, "top": Vector2.UP, "bottom": Vector2.DOWN}.get(side, Vector2.DOWN)


static func _color(kind: String) -> Color:
	return {"input": Color("356aaf"), "hub": Color("7850af"), "output": Color("16836b")}.get(kind, UiTheme.TEXT)


static func _ignore_mouse(control: Control) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in control.get_children():
		if child is Control:
			_ignore_mouse(child)
