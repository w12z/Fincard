class_name ContributionWaterfall
extends Control

var data: Dictionary = {}
var _rects: Array[Rect2] = []
var extent := Vector2(1400, 700)
var compact := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	resized.connect(queue_redraw)


func render(value: Dictionary) -> void:
	data = value
	_rects.clear()
	if not data.is_empty():
		extent = Vector2(1400, maxf(660, 260 + data["rows"].size() * 62))
	if not compact:
		size = extent
	queue_redraw()


func _value_range() -> Vector2:
	var low := float(data["current"])
	var high := low
	for row: Dictionary in data["rows"]:
		low = minf(low, minf(row["from"], row["to"]))
		high = maxf(high, maxf(row["from"], row["to"]))
	var padding := maxf((high - low) * 0.12, 0.1)
	return Vector2(low - padding, high + padding)


func _draw() -> void:
	if data.is_empty():
		return
	if compact:
		_draw_compact()
		return
	var font := ThemeDB.fallback_font
	var numbers := ImpactText.NUMBER_FONT
	var suffix := String(data["level_suffix"])
	draw_string(font, Vector2(35, 40), String(data["title"]) + " · 变动拆解", HORIZONTAL_ALIGNMENT_LEFT, -1, 25, UiTheme.ACCENT_DARK)
	draw_string(numbers, Vector2(35, 82), "%s%s → %s%s" % [TextFormatter.fmt(data["current"]), suffix, TextFormatter.fmt(data["future"]), suffix], HORIZONTAL_ALIGNMENT_LEFT, -1, 27, ImpactText.GOLD)
	draw_string(font, Vector2(550, 78), "净变化 %s %s" % [TextFormatter.signed(data["delta"]), data["unit"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, data["color"])
	draw_string(font, Vector2(35, 118), "绿色有利 · 红色不利 · 悬停查看公式与来源", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UiTheme.MUTED)
	var bounds := _value_range()
	var low := bounds.x
	var high := bounds.y
	var left := 285.0
	var width := 760.0
	var top := 176.0
	var bottom: float = top + (data["rows"].size() - 1) * 62 + 22
	for tick in 5:
		var x := left + width * tick / 4
		draw_line(Vector2(x, top - 18), Vector2(x, bottom), Color("dce5ef"), 1, true)
		draw_string(numbers, Vector2(x - 26, top - 27), TextFormatter.fmt(lerpf(low, high, tick / 4.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UiTheme.MUTED)
	_rects.clear()
	for index in data["rows"].size():
		var row: Dictionary = data["rows"][index]
		var y: float = top + index * 62
		var a := left + (float(row["from"]) - low) / (high - low) * width
		var b := left + (float(row["to"]) - low) / (high - low) * width
		draw_string(font, Vector2(35, y + 7), row["title"], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, UiTheme.TEXT)
		if row["kind"] == "delta":
			if is_zero_approx(row["value"]):
				draw_circle(Vector2(b, y), 4, UiTheme.MUTED)
			else:
				var bar := Rect2(minf(a, b), y - 14, maxf(3, absf(b - a)), 28)
				draw_style_box(UiTheme.panel_style(row["color"], row["color"], 5, 0, 0), bar)
			draw_string(numbers, Vector2(1090, y + 7), "%s %s" % [TextFormatter.signed(row["value"]), data["unit"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, row["color"])
		else:
			draw_line(Vector2(left, y), Vector2(b, y), row["color"], 3, true)
			draw_circle(Vector2(b, y), 7, row["color"])
			draw_string(numbers, Vector2(1090, y + 7), TextFormatter.fmt(row["value"]) + suffix, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, ImpactText.GOLD)
		if index < data["rows"].size() - 1:
			draw_dashed_line(Vector2(b, y + 17), Vector2(b, y + 47), Color("a8b7c9"), 1, 4, true)
		_rects.append(Rect2(25, y - 25, 1330, 50))
	draw_string(font, Vector2(35, extent.y - 65), "条形越长，影响越大（按当前区间缩放）。", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UiTheme.MUTED)
	draw_string(font, Vector2(35, extent.y - 35), "各项按当前值同步结算；内阁、到期与自动出牌合并计入「其他结算影响」。", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UiTheme.MUTED)


func _draw_compact() -> void:
	var font := ThemeDB.fallback_font
	var numbers := ImpactText.NUMBER_FONT
	var suffix := String(data["level_suffix"])
	draw_style_box(UiTheme.panel_style(Color.WHITE, Color("c7d7e9"), 10, 1, 10), Rect2(Vector2.ZERO, size))
	draw_string(font, Vector2(12, 26), String(data["title"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UiTheme.ACCENT_DARK)
	draw_string(numbers, Vector2(12, 52), "%s%s → %s%s" % [TextFormatter.fmt(data["current"]), suffix, TextFormatter.fmt(data["future"]), suffix], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ImpactText.GOLD)
	draw_string(font, Vector2(12, 74), "%s %s" % [TextFormatter.signed(data["delta"]), data["unit"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, data["color"])
	var bounds := _value_range()
	var low := bounds.x
	var high := bounds.y
	var left := minf(125, size.x * 0.30)
	var right := size.x - 75
	var width := maxf(20, right - left)
	var top := 100.0
	var step := minf(34, maxf(12, (size.y - top - 30) / maxf(1, data["rows"].size() - 1)))
	var font_size := 12 if step >= 22 else 10
	for tick in 3:
		var x := left + width * tick / 2
		draw_line(Vector2(x, top - 10), Vector2(x, size.y - 25), Color("e3eaf3"), 1, true)
	_rects.clear()
	for index in data["rows"].size():
		var row: Dictionary = data["rows"][index]
		var y: float = top + index * step
		var a := left + (float(row["from"]) - low) / (high - low) * width
		var b := left + (float(row["to"]) - low) / (high - low) * width
		draw_string(font, Vector2(10, y + 4), row["title"], HORIZONTAL_ALIGNMENT_LEFT, left - 18, font_size, UiTheme.TEXT)
		if row["kind"] == "delta":
			if is_zero_approx(row["value"]):
				draw_circle(Vector2(b, y), 2, UiTheme.MUTED)
			else:
				draw_rect(Rect2(minf(a, b), y - 5, maxf(2, absf(b - a)), 10), row["color"])
		else:
			draw_line(Vector2(left, y), Vector2(b, y), row["color"], 2, true)
			draw_circle(Vector2(b, y), 3, row["color"])
		var value := TextFormatter.signed(row["value"]) if row["kind"] == "delta" else TextFormatter.fmt(row["value"])
		draw_string(numbers, Vector2(right + 7, y + 4), value, HORIZONTAL_ALIGNMENT_LEFT, 65, font_size, row["color"])
		if index < data["rows"].size() - 1:
			draw_dashed_line(Vector2(b, y + 6), Vector2(b, y + step - 6), Color("a8b7c9"), 1, 3, true)
		_rects.append(Rect2(5, y - step / 2, size.x - 10, step))
	draw_string(font, Vector2(12, size.y - 8), "点击放大查看", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UiTheme.MUTED)


func _get_tooltip(at_position: Vector2) -> String:
	for index in _rects.size():
		if _rects[index].has_point(at_position):
			var row: Dictionary = data["rows"][index]
			return "%s\n%s → %s\n%s" % [row["title"], TextFormatter.fmt(row["from"]), TextFormatter.fmt(row["to"]), row["detail"]]
	return ""
