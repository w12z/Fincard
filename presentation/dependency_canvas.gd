class_name DependencyCanvas
extends Control

signal node_activated(id: String)

var graph := {"nodes": [], "edges": []}
var cards: Dictionary = {}
var selected := ""
var _highlight: Dictionary = {}
var _highlight_tween: Tween
var hovered := ""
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
			margin.add_theme_constant_override("margin_" + edge, 7 if compact else 14)
		button.add_child(margin)
		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 1 if compact else 6)
		margin.add_child(content)
		var title := Label.new()
		title.text = node["title"]
		title.add_theme_font_size_override("font_size", 17 if compact else 19)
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
		body.add_theme_font_size_override("font_size", 12 if compact else 16)
		body.add_theme_color_override("font_color", node.get("body_color", UiTheme.MUTED))
		content.add_child(body)
		_ignore_mouse(margin)
		button.tooltip_text = node["title"] + "\n" + node["value"] + "\n" + node["body"] + "\n" + node["tooltip"]
		button.pressed.connect(func() -> void:
			selected = node["id"]
			node_activated.emit(selected)
		)
		button.mouse_entered.connect(_hover_node.bind(String(node["id"])))
		button.mouse_exited.connect(_hover_node.bind(""))
		add_child(button)
		cards[node["id"]] = button
	if not cards.has(selected):
		selected = ""
	hovered = ""
	queue_redraw()


func _hover_node(id: String) -> void:
	hovered = id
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
	for heading: Dictionary in graph.get("headings", []):
		draw_string(font, heading["position"], heading["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, UiTheme.MUTED)
	if graph.has("note"):
		draw_string(font, Vector2(35, size.y - 12), graph["note"], HORIZONTAL_ALIGNMENT_LEFT, size.x - 70, 15, UiTheme.MUTED)
	for edge: Dictionary in graph["edges"]:
		if not cards.has(edge["from"]) or not cards.has(edge["to"]):
			continue
		var changed := _highlight.has(edge["from"]) and _highlight.has(edge["to"])
		var relevant: bool = hovered == "" or edge["from"] == hovered or edge["to"] == hovered
		var effect := float(edge.get("effect", 0))
		var color := effect_color(effect).lerp(Color("0f9fba"), highlight_strength if changed else 0.0)
		if not relevant:
			color.a = 0.25
		var points := connection_points(edge, cards[edge["from"]].get_rect(), cards[edge["to"]].get_rect())
		var width := (3.5 if hovered != "" and relevant else 2.5) + (2 * highlight_strength if changed else 0.0)
		var arrow_color := color
		if edge.get("feedback", false):
			for index in range(1, points.size()):
				draw_dashed_line(points[index - 1], points[index], color, 2, 7, true)
		else:
			# The shared sum/distribution rail is neutral: a later orange input
			# must not repaint the shared blue paths as though all were negative.
			var rail := Color("a4b3c8")
			rail.a = 1.0 if relevant else 0.25
			if changed:
				rail = rail.lerp(Color("0f9fba"), highlight_strength)
			draw_polyline(points, rail if edge.has("colored_section") else color, width, true)
			if edge.has("colored_section"):
				if edge["colored_section"] == "source":
					draw_line(points[0], edge["via"][0], color, width, true)
					arrow_color = rail
				else:
					draw_line(edge["via"][edge["via"].size() - 1], points[points.size() - 1], color, width, true)
		var b := points[points.size() - 1]
		var direction := (b - points[maxi(0, points.size() - 2)]).normalized()
		draw_colored_polygon(PackedVector2Array([b, b - direction.rotated(0.45) * 13, b - direction.rotated(-0.45) * 13]), arrow_color)
	# Labels are drawn after all connections so shared rails never obscure text.
	for edge: Dictionary in graph["edges"]:
		if not edge.has("label_rect"):
			continue
		var rect: Rect2 = edge["label_rect"]
		var color := effect_color(float(edge.get("effect", 0)))
		if hovered != "" and edge["from"] != hovered and edge["to"] != hovered:
			color.a = 0.35
		var bg := Color("f4f7fc")
		draw_style_box(UiTheme._panel_style(bg, Color.TRANSPARENT, 4, 0, 0), rect)
		draw_string(font, rect.position + Vector2(8, 23), edge["label"], HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 16, 17, color)
	if highlight_strength > 0:
		for id in _highlight:
			if cards.has(id):
				var color := Color("0f9fba")
				color.a = highlight_strength
				var style := UiTheme._panel_style(Color.TRANSPARENT, color, 15, 4, 0)
				draw_style_box(style, cards[id].get_rect().grow(5))
	if cards.has(hovered):
		draw_style_box(UiTheme._panel_style(Color.TRANSPARENT, UiTheme.ACCENT, 15, 2, 0), cards[hovered].get_rect().grow(4))


static func effect_color(value: float) -> Color:
	return Color("2d70af") if value > 0 else (Color("b97524") if value < 0 else Color("8a9bae"))


static func connection_points(edge: Dictionary, from: Rect2, to: Rect2) -> PackedVector2Array:
	var a := _port(from, edge["from_port"])
	var b := _port(to, edge["to_port"])
	if not edge.has("via"):
		var curve := Curve2D.new()
		var length := maxf(70, absf(b.x - a.x) * 0.45)
		curve.add_point(a, Vector2.ZERO, _direction(edge["from_port"]) * length)
		curve.add_point(b, _direction(edge["to_port"]) * length, Vector2.ZERO)
		return curve.get_baked_points()
	var raw := PackedVector2Array([a])
	for point: Vector2 in edge["via"]:
		if not raw[raw.size() - 1].is_equal_approx(point):
			raw.append(point)
	if not raw[raw.size() - 1].is_equal_approx(b):
		raw.append(b)
	var rounded := PackedVector2Array([a])
	for index in range(1, raw.size() - 1):
		var corner := raw[index]
		var radius := minf(12, minf(corner.distance_to(raw[index - 1]), corner.distance_to(raw[index + 1])) / 2)
		var before := corner.move_toward(raw[index - 1], radius)
		var after := corner.move_toward(raw[index + 1], radius)
		rounded.append(before)
		for step in range(1, 7):
			var t := step / 6.0
			rounded.append(before.lerp(corner, t).lerp(corner.lerp(after, t), t))
	rounded.append(b)
	return rounded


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
