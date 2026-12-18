extends Control
## One short, non-blocking pass from the contributors to the resolved card.

const INK := Color("093f47")
const GOLD := Color("ffc866")
const LIGHT := Color("fff9df")
const TRAVEL := 0.35
const AFTERGLOW := 0.58
# D major pentatonic, one attack per contributing proposal.
const STEPS := [0, 4, 7, 9, 12, 14, 16, 19]
const FINALES := {
	&"combo_construction_launch": &"chain_launch",
	&"combo_employment_payday": &"chain_payday",
	&"combo_fiscal_clearing": &"chain_clearing",
}
var _accent: StringName
var _gain := 1.0

static var _glow: GradientTexture2D
var _sources: Array[Control]
var _target: CardButton
var _automatic: bool
var _interval: float
var _beat := 0
var _elapsed := 0.0
var impact_time: float


func _init() -> void:
	name = "ChainFeedback"
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	if _glow == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.54, 1.0])
		gradient.colors = PackedColorArray([Color.WHITE, Color(Color.WHITE, 0.76),
			Color(Color.WHITE, 0.28), Color(Color.WHITE, 0.0)])
		_glow = GradientTexture2D.new()
		_glow.width = 256
		_glow.height = 256
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
		_glow.gradient = gradient


static func accent_for(batch: Dictionary) -> StringName:
	if batch.get("capped", false):
		return FINALES.get(batch.card_id, &"chain_burst")
	return &"chain_burst" if batch.sources.size() >= 3 else &"chain_hit"


static func play_compact(context: Node, batches: Array[Dictionary]) -> void:
	# Fast mode can rebuild the table before the next frame. Sound the strongest
	# resolved link immediately and leave the delayed visual trails silent.
	var chosen := &""
	for batch in batches:
		batch["compact"] = true
		if batch.sources.is_empty() and not batch.get("capped", false):
			continue
		var accent := accent_for(batch)
		if chosen == &"" or SfxAudio.PRIORITY[accent] > SfxAudio.PRIORITY[chosen]:
			chosen = accent
	if chosen != &"":
		SfxAudio.play(context, chosen, 1.08, 0.85)


func play(sources: Array[Control], target: CardButton, batch: Dictionary) -> float:
	_sources = sources
	_target = target
	_automatic = batch.automatic
	_gain = 0.78 if _automatic else 1.0
	_accent = &"" if batch.get("compact", false) else accent_for(batch)
	_interval = minf(0.12, 0.34 / maxf(1, sources.size() - 1))
	impact_time = TRAVEL + _interval * (sources.size() - 1)
	return impact_time


func _process(delta: float) -> void:
	_elapsed += delta
	if not is_instance_valid(_target) or not _target.is_visible_in_tree() or _elapsed >= impact_time + AFTERGLOW:
		# A new card can replace the old table during the wind-up. Resolve its
		# accent once, even when its destination has just disappeared.
		if _beat <= _sources.size() and _accent != &"":
			SfxAudio.play(self, _accent, 1.0, _gain * 0.8)
		queue_free()
		return
	while _beat < _sources.size() and _elapsed >= _beat * _interval:
		var source := _sources[_beat]
		if is_instance_valid(source) and source.is_visible_in_tree():
			if source is CardButton and not UiTheme.reduced_motion:
				source.chain_pulse(false)
			# Compress very long chains into a bounded register, including the
			# last note. Keep individual tick levels below the final downbeat.
			var note := floori(_beat * minf(1.0, float(STEPS.size() - 1) / maxi(1, _sources.size() - 1)))
			var pitch := pow(2.0, STEPS[note] / 12.0)
			if _accent != &"":
				SfxAudio.play(self, &"chain_tick", pitch, _gain * (0.72 + note * 0.034))
			if _beat == _sources.size() - 1 and _accent not in [&"", &"chain_hit"]:
				SfxAudio.play(self, &"chain_lift", 1.0, _gain)
		_beat += 1
	if _beat == _sources.size() and _elapsed >= impact_time:
		if not UiTheme.reduced_motion:
			_target.chain_pulse(true)
		if _accent != &"":
			SfxAudio.play(self, _accent, 1.0, _gain)
		_beat += 1
	queue_redraw()


func _anchor(control: Control) -> Vector2:
	var rect := control.get_global_rect()
	if control is CardButton:
		# In a crowded fan only the left edge of an earlier card is exposed.
		var table := control.get_parent() as CardTable
		var order := int(control.get_meta("play_order"))
		if order < table._cards.size():
			rect.size.x = clampf(table._cards[order].global_position.x - rect.position.x, 24, rect.size.x)
		var viewport_rect: Rect2 = table.get_parent().get_global_rect()
		var point := rect.position + rect.size * Vector2(0.5, 0.33)
		point.x = clampf(point.x, viewport_rect.position.x + 8, viewport_rect.end.x - 8)
		return point - global_position
	return rect.get_center() - global_position


func _draw() -> void:
	if not is_instance_valid(_target) or UiTheme.reduced_motion:
		return
	var end := _anchor(_target)
	var release := maxf(0, _elapsed - impact_time)
	var fade := 1.0 - smoothstep(0.08, AFTERGLOW, release)
	var charge := smoothstep(0, impact_time, _elapsed)
	var strength_limit := minf(0.18, 0.06 * _sources.size())
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiTheme.INK, strength_limit * charge * fade))
	if _accent not in [&"", &"chain_hit"]:
		# Darken the perimeter at the downbeat, never pan the table or delay input.
		var emphasis := smoothstep(0.32, 1.0, charge) * fade
		for step in 12:
			var inset := 3.0 + step * 6.0
			draw_rect(Rect2(Vector2.ZERO, size).grow(-inset), Color(INK, 0.24 * emphasis * (1.0 - step / 12.0)), false, 6.0)
	for i in _sources.size():
		var source := _sources[i]
		var age := _elapsed - i * _interval
		if age < 0 or not is_instance_valid(source) or not source.is_visible_in_tree():
			continue
		var start := _anchor(source)
		var t := clampf(age / TRAVEL, 0.0, 1.0)
		var strength := smoothstep(0.0, 0.06, age) * (1 - smoothstep(0.0, 0.21, release))
		if strength <= 0.0:
			continue
		var radius := 47.0 if source is CardButton else 23.0
		_halo(start, radius * 2.3, Color(INK, 0.88 * strength))
		_ring(start, radius * (0.6 + 0.4 * sin(t * PI * 0.8)), age * 2, strength)
		_flare(start, radius * (1.0 - 0.68 * t), strength)
		_trail(start, end, t, strength, i)
	_halo(end, 134 * charge, Color(INK, 0.95 * fade))
	if _elapsed < impact_time:
		_ring(end, 52.0 * charge, -_elapsed * 2, charge)
		_flare(end, 50 * charge, charge)
	else:
		_burst(end, release, fade)


func _halo(center: Vector2, radius: float, tint: Color) -> void:
	draw_texture_rect(_glow, Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2), false, tint)


func _ring(center: Vector2, radius: float, angle: float, alpha: float) -> void:
	draw_arc(center, radius, 0, TAU, 72, Color(LIGHT, 0.95 * alpha), 1.6, true)
	for i in 4:
		var start := angle + PI * 0.5 * i
		draw_arc(center, radius + 5, start, start + 1.2, 24, Color(GOLD, alpha), 2.6, true)
		draw_circle(center + Vector2.from_angle(start) * (radius + 5), 2.6, Color(LIGHT, alpha), true, -1, true)


func _flare(center: Vector2, radius: float, alpha: float) -> void:
	if radius < 0.5:
		return
	_halo(center, radius, Color(GOLD, alpha))
	var points := PackedVector2Array()
	for i in 8:
		var length := radius * (1.75 if i % 4 == 0 else 0.85) if i % 2 == 0 else radius * 0.12
		points.append(center + Vector2.from_angle(i * PI / 4 - 0.12) * length)
	draw_colored_polygon(points, Color(LIGHT, alpha))


func _trail(start: Vector2, end: Vector2, t: float, strength: float, index: int) -> void:
	var bend := start.lerp(end, 0.5)
	bend.y -= minf(180, 44 + start.distance_to(end) * 0.17 + (index % 3) * 17)
	bend.y = maxf(16, bend.y)
	var path := PackedVector2Array()
	for j in 29:
		var u := t * t * j / 28.0
		path.append(start.bezier_interpolate(bend, bend, end, u))
	draw_polyline(path, Color(INK, strength * 0.16), 14.0, true)
	draw_polyline(path, Color(INK, strength * 0.42), 6.5, true)
	draw_polyline(path, Color(GOLD, strength), 3.3, true)
	draw_polyline(path, Color(LIGHT, strength), 1.7, true)
	if t < 1.0:
		for j in range(13, 29):
			var tail := float(j - 12) / 16
			var offset := Vector2.from_angle(j * 2.4 + t * 5) * (1.0 - tail) * 24
			draw_circle(path[j] + offset, 0.9 + tail * 1.7, Color(LIGHT, strength * tail), true, -1, true)
			_halo(path[j], 12.0 + tail * 28, Color(GOLD, strength * tail * 0.55))
		_flare(path[28], 32, strength)


func _burst(center: Vector2, age: float, fade: float) -> void:
	var power := minf(1.0, 0.45 + _sources.size() * 0.15)
	var expansion := 1.0 - pow(1.0 - minf(1, age / 0.44), 3)
	var radius := 48 + 130 * expansion * power
	_halo(center, radius * 1.55, Color(INK, 0.86 * fade))
	_ring(center, radius, age, (1.0 - expansion) * 0.88)
	for i in 9:
		var dir := Vector2.from_angle(i * 2.4 - 0.12)
		var cross := dir.orthogonal() * (3.5 + i % 4)
		var tip := center + dir * (134 + i % 5 * 30) * power
		draw_colored_polygon(PackedVector2Array([center - cross, tip, center + cross]), Color(LIGHT, 1.0 - expansion))
	for i in 32:
		var dir := Vector2.from_angle(i * 2.4)
		var pos := center + dir * radius * (0.66 + (i * 7 % 11) * 0.061)
		var tail := dir * (4 + (i % 4) * 14 * (1.0 - expansion))
		draw_line(pos - tail, pos, Color(GOLD if i % 3 else LIGHT, fade), 1.5 + i % 3, true)
	_flare(center, 165 * power * (1.0 - expansion), fade)
	# Engraved rosette over the illustration, leaving the printed effects visible.
	var seal := 38.0 * (1.0 + 0.26 * (1.0 - smoothstep(0, 0.15, age)))
	draw_circle(center, seal, Color(INK, fade), true, -1, true)
	_ring(center, seal, -age, fade)
	var pattern := PackedVector2Array()
	for i in 241:
		var a := TAU * i / 240.0
		pattern.append(center + Vector2.from_angle(a) * (seal - 7 + 3 * sin(20 * a)))
	draw_polyline(pattern, Color(GOLD, 0.85 * fade), 1.2, true)
	var word := "再动" if _automatic else "联动"
	match _accent:
		&"chain_launch": word = "齐发"
		&"chain_payday": word = "发薪"
		&"chain_clearing": word = "清算"
	draw_string(UiTheme.display_font(), center + Vector2(-40, 8), word, HORIZONTAL_ALIGNMENT_CENTER, 80, 25, Color(LIGHT, fade))
