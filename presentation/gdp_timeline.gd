class_name GdpTimeline
extends Control
## Each solid point is a recorded change or settlement, including multiple
## changes in one turn. The dashed tip is deliberately outside that history.

const WINDOW := 8
const LINE := Color("186d62")
const DROP := UiTheme.CRIMSON
const GHOST := Color("99611b")

var _history: Array = []
var _forecast := 0.0
var _overview := false
var _start := 0
var _hover := -1
var _bounds := Vector2.ZERO
var _old_bounds := Vector2.ZERO
var _old_forecast := 0.0
var _previous_count := 0
var _previous_start := 0
var _progress := 1.0
var _duration := 0.0
var _toggle := Button.new()


func _init() -> void:
	name = "GdpTimeline"
	clip_contents = true
	custom_minimum_size = Vector2(0, 72)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	set_process(false)
	_toggle.name = "ChangeRange"
	_toggle.flat = true
	_toggle.visible = false
	_toggle.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_toggle.add_theme_font_size_override("font_size", 14)
	_toggle.add_theme_color_override("font_color", UiTheme.ACCENT_DARK)
	for state in ["normal", "hover", "pressed", "focus"]:
		_toggle.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_child(_toggle)
	_toggle.pressed.connect(_switch_range)
	mouse_exited.connect(_clear_hover)
	resized.connect(_layout)


func _layout() -> void:
	_toggle.size = Vector2(_margin() - 10.0, 23.0)
	_toggle.position = Vector2(size.x - _margin() + 5.0, size.y - 24.0)
	_clear_hover()
	queue_redraw()


func _margin() -> float:
	return clampf(size.x * 0.125, 108.0, 148.0)


func _plot() -> Rect2:
	var inset := _margin() + 14.0
	return Rect2(inset, 9.0, maxf(1.0, size.x - 2.0 * inset), size.y - 35.0)


func update_series(history: Array, forecast: float, fast: bool) -> void:
	forecast = forecast if is_finite(forecast) and forecast > 0 else 0.0
	if _history == history and _forecast == forecast:
		return
	var extending: bool = not _history.is_empty() and history.size() >= _history.size() \
		and history[_history.size() - 1] == _history.back() and history.front() == _history.front()
	if not extending:
		_overview = false
	_previous_count = _history.size() if extending else history.size()
	_previous_start = _start
	_old_bounds = _bounds
	_old_forecast = _forecast
	_forecast = forecast
	# The simulation can append to the very same array between two renders.
	if _history != history:
		_history = history.duplicate(true)
	_refresh_window()
	_clear_hover()
	_progress = 0.0 if extending and not UiTheme.reduced_motion else 1.0
	_duration = 0.20 if fast else 0.72
	set_process(_progress < 1.0)
	queue_redraw()


func _refresh_window() -> void:
	_start = 0
	if _history.is_empty():
		_toggle.hide()
		return
	var first_turn := int(_history.back().turn) - WINDOW + 1
	_toggle.visible = int(_history.front().turn) < first_turn
	_toggle.text = "看近 %d 回合" % WINDOW if _overview else "看完整任期"
	if not _overview:
		while int(_history[_start].turn) < first_turn:
			_start += 1
	var low := float(_history.back().gdp)
	var high := low
	for i in range(_start, _history.size()):
		low = minf(low, _history[i].gdp)
		high = maxf(high, _history[i].gdp)
	if _forecast > 0.0:
		low = minf(low, _forecast)
		high = maxf(high, _forecast)
	# A tiny fluctuation must not occupy the full chart on an otherwise flat day.
	var span := maxf(high - low, maxf(2.0, high * 0.04))
	var middle := (high + low) * 0.5
	_bounds = Vector2(middle - span * 0.56, middle + span * 0.56)


func _switch_range() -> void:
	_overview = not _overview
	_refresh_window()
	_clear_hover()
	_progress = 1.0
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	_progress = 1.0 if UiTheme.reduced_motion else minf(1.0, _progress + delta / _duration)
	if _progress >= 1.0:
		set_process(false)
	queue_redraw()


func _clear_hover() -> void:
	if _hover != -1:
		_hover = -1
		queue_redraw()


func _actual_width(plot: Rect2) -> float:
	if _history.size() - _start <= 1:
		return 0.0
	return _series_width(plot, _forecast)


func _series_width(plot: Rect2, forecast: float) -> float:
	return plot.size.x - (minf(95, plot.size.x * 0.16) if forecast > 0.0 else 0.0)


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseMotion or _history.is_empty():
		return
	var plot := _plot()
	var width := _actual_width(plot)
	var x: float = event.position.x - plot.position.x
	if x < -6 or x > width + 6:
		_clear_hover()
		return
	var fraction := clampf(x / maxf(width, 1.0), 0, 1)
	var nearest := _start + roundi(fraction * (_history.size() - _start - 1))
	if nearest != _hover:
		_hover = nearest
		queue_redraw()


func _draw() -> void:
	if _history.is_empty() or size.x < 260 or size.y < 40:
		return
	var plot := _plot()
	var last := _history.size() - 1
	var current := float(_history[last].gdp)
	var change := current - float(_history[maxi(0, last - 1)].gdp)
	var progress := 1.0 - pow(1.0 - minf(1.0, _progress * 1.55), 3.0)
	var bounds := _old_bounds.lerp(_bounds, progress)
	draw_rect(Rect2(Vector2.ZERO, size), UiTheme.PARCHMENT)
	draw_line(Vector2.ZERO, Vector2(size.x, 0), UiTheme.PANEL_BORDER)
	for x in [_margin(), size.x - _margin()]:
		draw_line(Vector2(x, 8), Vector2(x, size.y - 8), UiTheme.PANEL_BORDER)
	for fraction in [0.0, 0.5, 1.0]:
		var y := plot.position.y + plot.size.y * float(fraction)
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color(UiTheme.INK, 0.09))

	var reveal := lerpf(maxi(_start, _previous_count - 1), last, progress)
	var begin := lerpf(_previous_start, _start, progress)
	var width := lerpf(_series_width(plot, _old_forecast), _series_width(plot, _forecast), progress)
	var step := width / maxf(1.0, reveal - begin)
	var point := Vector2.ZERO
	var pen := LINE
	for i in range(_start, last + 1):
		var value := float(_history[i].gdp)
		var x := step * (i - begin)
		var next := Vector2(plot.position.x + x, _y(value, plot, bounds))
		if i > _start:
			var previous := point
			next = previous.lerp(next, clampf(reveal - i + 1, 0, 1))
			pen = DROP if value < float(_history[i - 1].gdp) else LINE
			if next.x - previous.x > 0.01:
				var quad := PackedVector2Array([previous, next, Vector2(next.x, plot.end.y), Vector2(previous.x, plot.end.y)])
				draw_polygon(quad, PackedColorArray([Color(pen, 0.20), Color(pen, 0.20), Color(pen, 0.016), Color(pen, 0.016)]))
				if i >= _previous_count and _progress < 1.0:
					draw_line(previous, next, Color(pen, 0.17 * sin(_progress * PI)), 8.0, true)
				draw_line(previous, next, pen, 2.4, true)
		point = next
		if i == _hover:
			draw_line(Vector2(point.x, plot.position.y), Vector2(point.x, plot.end.y), Color(UiTheme.INK, 0.5), 1, true)
			draw_circle(point, 4.0, UiTheme.INK, true, -1, true)
		elif step > 24.0:
			draw_circle(point, 2.5, pen, true, -1, true)
		if i >= reveal:
			break

	var pulse := sin(_progress * PI)
	if _forecast > 0.0:
		var prediction := lerpf(_old_forecast if _old_forecast > 0 else current, _forecast, progress)
		var tip := Vector2(plot.end.x, _y(prediction, plot, bounds))
		var tint := DROP if _forecast < current else GHOST
		draw_dashed_line(point, tip, tint, 1.9, 5, true, true)
		draw_circle(tip, 4, UiTheme.BONE, true, -1, true)
		draw_circle(tip, 4, tint, false, 2, true)
		if _previous_count == _history.size():
			draw_circle(tip, 5 + pulse * 6, Color(tint, pulse * 0.23), true, -1, true)
	if _previous_count < _history.size():
		draw_circle(point, 6 + pulse * 9, Color(pen, pulse * 0.19), true, -1, true)
	draw_circle(point, 5.5, UiTheme.BONE, true, -1, true)
	draw_circle(point, 4.0, pen, true, -1, true)
	_draw_readout(current, change, plot)


func _y(value: float, plot: Rect2, bounds: Vector2) -> float:
	return plot.end.y - plot.size.y * clampf(inverse_lerp(bounds.x, bounds.y, value), 0.02, 0.98)


func _number(value: float) -> String:
	return TextFormatter.fmt_1d(value) if value >= 1000 else TextFormatter.fmt(snappedf(value, 0.01))


func _draw_readout(current: float, change: float, plot: Rect2) -> void:
	var font := UiTheme.ledger_font()
	var margin := _margin()
	var right := size.x - margin
	var small := size.y < 82
	var baseline := size.y * 0.5 + 7
	var bottom := size.y - 7
	draw_string(font, Vector2(0, 18), "GDP", HORIZONTAL_ALIGNMENT_CENTER, margin, 15, UiTheme.MUTED)
	draw_string(font, Vector2(0, baseline), _number(current), HORIZONTAL_ALIGNMENT_CENTER, margin, 20 if small else 22, UiTheme.INK)
	var delta_text := TextFormatter.signed(snappedf(change, 0.01)) if _history.size() > 1 else "期初"
	draw_string(font, Vector2(0, bottom), delta_text, HORIZONTAL_ALIGNMENT_CENTER, margin, 15, DROP if change < 0 else LINE)
	draw_string(font, Vector2(right, 18), "结算预测", HORIZONTAL_ALIGNMENT_CENTER, margin, 14, UiTheme.MUTED)
	var forecast_text := _number(_forecast) if _forecast > 0 else "—"
	draw_string(font, Vector2(right, baseline), forecast_text, HORIZONTAL_ALIGNMENT_CENTER, margin, 19, DROP if _forecast > 0 and _forecast < current else GHOST)
	var index := _hover if _hover >= 0 else _history.size() - 1
	var item: Dictionary = _history[index]
	var source := str(item.get("source", ""))
	var prefix := "第 %d 回合" % item.turn if int(item.turn) > 0 else "就职时"
	var detail := "%s   %s" % [prefix, source] if int(item.turn) > 0 else "就职时"
	if _hover >= 0:
		detail += "   GDP %s" % TextFormatter.fmt(item.gdp)
		if index > 0:
			detail += "  (%s)" % TextFormatter.signed(float(item.gdp) - float(_history[index - 1].gdp))
	elif _start < index:
		prefix = "第 %d 回合" % _history[_start].turn if int(_history[_start].turn) > 0 else "就职时"
		draw_string(font, Vector2(plot.position.x, bottom), prefix, HORIZONTAL_ALIGNMENT_LEFT, plot.size.x * 0.25, 14, UiTheme.MUTED)
	var width := plot.size.x if _hover >= 0 else plot.size.x * 0.75
	draw_string(font, Vector2(plot.end.x - width, bottom), detail, HORIZONTAL_ALIGNMENT_RIGHT, width, 14, UiTheme.MUTED)
