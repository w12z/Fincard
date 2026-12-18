extends Control
## Distance-to-target strip: fill = current value, band = next-turn forecast,
## zones = where the goal is met (green) and where the run is lost (red).
var ratio := 0.0
var ghost := -1.0
var ghost_color := Color("94a3b8")
var zones: Array = []
var fill := Color("2f6fed")
var _shown := 0.0:
	set(value):
		_shown = value
		queue_redraw()
var _glow := 0.0:
	set(value):
		_glow = value
		queue_redraw()
var _tween: Tween
var _key := ""

func _init() -> void:
	custom_minimum_size = Vector2(0, 11)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _pill(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(size.y * 0.5))
	return box

func set_state(p_ratio: float, p_ghost: float, p_ghost_color: Color, p_zones: Array, p_fill: Color, celebrate: bool = false) -> void:
	var key := "%s|%s|%s|%s|%s" % [p_ratio, p_ghost, p_ghost_color.to_html(false), p_fill.to_html(false), var_to_str(p_zones)]
	if key == _key and not celebrate:
		return
	_key = key
	ratio = p_ratio
	ghost = p_ghost
	ghost_color = p_ghost_color
	zones = p_zones
	fill = p_fill
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if UiTheme.reduced_motion:
		_shown = p_ratio
		_glow = 0.0
		return
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "_shown", p_ratio, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_glow = 1.0 if celebrate else 0.0
	if celebrate:
		_tween.tween_property(self, "_glow", 0.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	queue_redraw()

func _draw() -> void:
	if _glow > 0.0:
		var glow := fill
		glow.a = 0.35 * _glow
		draw_style_box(_pill(glow), Rect2(Vector2.ZERO, size).grow(2.0 + 4.0 * (1.0 - _glow)))
	draw_style_box(_pill(Color(0.12, 0.16, 0.23, 0.10)), Rect2(Vector2.ZERO, size))
	for zone: Dictionary in zones:
		var from := size.x * clampf(float(zone["from"]), 0.0, 1.0)
		var to := size.x * clampf(float(zone["to"]), 0.0, 1.0)
		if to - from < 1.0:
			continue
		var tint: Color = zone["color"]
		tint.a = 0.22
		draw_rect(Rect2(Vector2(from, 0), Vector2(to - from, size.y)), tint)
	var current := size.x * clampf(_shown, 0.0, 1.0)
	if current > 0.0:
		draw_style_box(_pill(fill), Rect2(0, 2, current, size.y - 4))
	for zone: Dictionary in zones:
		var edge := size.x * clampf(float(zone["edge"]), 0.0, 1.0)
		draw_rect(Rect2(Vector2(edge - 1.0, -1.0), Vector2(2.0, size.y + 2.0)), zone["color"])
	if ghost >= 0.0:
		# Draw above the fill, including when the forecast moves to the left.
		var end := size.x * clampf(ghost, 0.0, 1.0)
		var band := Rect2(minf(current, end), 2, absf(current - end), size.y - 4)
		draw_rect(band, UiTheme.PARCHMENT)
		draw_rect(band, Color(ghost_color, 0.38))
		var tip := Vector2(end, size.y * 0.5)
		draw_circle(tip, 5.5, UiTheme.PARCHMENT)
		draw_circle(tip, 4.0, ghost_color)
		draw_circle(tip, 1.8, UiTheme.PARCHMENT)


static func marks_for(goal: GoalDef, labels: Dictionary, state: GameState, economy: EconomyModel) -> Dictionary:
	var marks := {}
	if goal == null:
		return marks
	for condition in goal.conditions:
		marks[condition.indicator] = {
			"goals": [{"value": condition.value, "op": TextFormatter.COMPARATORS[condition.comparator], "above": condition.comparator in [Condition.Comparator.GE, Condition.Comparator.GT], "text": TextFormatter.condition_text(labels, condition)}],
			"losses": [],
			"met": condition.evaluate(state, economy),
		}
	for condition in goal.loss_conditions:
		var entry: Dictionary = marks.get(condition.indicator, {"goals": [], "losses": [], "met": false})
		entry["losses"].append({"value": condition.value, "above": condition.comparator in [Condition.Comparator.GE, Condition.Comparator.GT], "text": TextFormatter.condition_text(labels, condition)})
		marks[condition.indicator] = entry
	return marks


func display(id: StringName, value: float, mark: Dictionary, forecast: float = NAN, baseline: float = NAN, forecast_color: Color = UiTheme.MUTED, celebrate: bool = false) -> void:
	var goals: Array = mark.get("goals", [])
	var losses: Array = mark.get("losses", [])
	# A fixed reference range stops tiny forecasts expanding to fill an entire bar.
	var ranges := {&"growth": [-2.0, 4.0], &"confidence": [0.0, 100.0], &"interest_rate": [0.0, 10.0], &"unemployment": [0.0, 12.0], &"inflation": [-4.0, 8.0]}
	var points: Array = [value]
	points.append_array(ranges.get(id, []))
	if not is_nan(baseline):
		points.append(baseline)
	if not is_nan(forecast):
		points.append(forecast)
	for goal: Dictionary in goals:
		points.append(float(goal["value"]))
	for loss: Dictionary in losses:
		points.append(float(loss["value"]))
	var low := float(points[0])
	var high := float(points[0])
	for point: float in points:
		low = minf(low, point)
		high = maxf(high, point)
	var span := high - low
	if span < 0.001:
		low -= 1.0
		high += 1.0
		span = high - low
	var pad := span * 0.08
	var window_low := low - pad
	var window_span := span + pad * 2.0
	# A goal paints the side that satisfies it green; a failure line paints the
	# side that loses the run red. No legend needed.
	var bands: Array = []
	for goal: Dictionary in goals:
		var at := (float(goal["value"]) - window_low) / window_span
		bands.append({"from": at if bool(goal["above"]) else 0.0, "to": 1.0 if bool(goal["above"]) else at, "edge": at, "color": UiTheme.POSITIVE})
	for loss: Dictionary in losses:
		var at := (float(loss["value"]) - window_low) / window_span
		bands.append({"from": at if bool(loss["above"]) else 0.0, "to": 1.0 if bool(loss["above"]) else at, "edge": at, "color": UiTheme.NEGATIVE})
	var tint_fill := UiTheme.ACCENT
	if goals.is_empty():
		# Only a failure line exists: neutral fill, the red zone carries the meaning.
		tint_fill = Color("637992")
	elif bool(mark.get("met", false)):
		tint_fill = UiTheme.POSITIVE
	var tip := -1.0 if is_nan(forecast) else (forecast - window_low) / window_span
	set_state((value - window_low) / window_span, tip, forecast_color, bands, tint_fill, celebrate)
