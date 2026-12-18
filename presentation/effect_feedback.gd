class_name EffectFeedback
extends Control
## Presentation-only copies of card numbers, driven by resolved game events.

const TRAVEL_TIME := 0.58
const PULSE_SECONDS := 0.28
var generation := 0

## Emitted when a flying number reaches its destination, before it fades.
signal arrived(target: Control, cue: Dictionary)

static var _number_regex: RegEx


func _init() -> void:
	name = "EffectFeedback"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func clear() -> void:
	generation += 1
	UiTheme.clear_children(self)


static func _regex() -> RegEx:
	if _number_regex == null:
		_number_regex = RegEx.new()
		_number_regex.compile("[+\\-×]\\d+(?:\\.\\d+)?%?")
	return _number_regex


static func capture(card: Control) -> Dictionary:
	if not is_instance_valid(card) or not card.is_inside_tree():
		return {}
	var result := {"fallback": card.get_global_rect().get_center(), "tokens": [], "card": weakref(card)}
	var effects := card.find_child("Effects", true, false)
	if not (effects is ImpactText):
		return result
	var impact := effects as ImpactText
	for found in _regex().search_all(impact.plain_text):
		var bounds := impact.number_bounds(found.get_start(), found.get_end() - found.get_start())
		if not bounds.has_area() or (impact.visible_characters >= 0 and found.get_end() > impact.visible_characters):
			continue
		var origin: Vector2 = impact.get_global_transform() * bounds.position
		var line_start := impact.plain_text.left(found.get_start()).rfind("\n") + 1
		var line_end := impact.plain_text.find("\n", found.get_end())
		if line_end < 0:
			line_end = impact.plain_text.length()
		result["tokens"].append({"text": found.get_string(), "position": origin,
			"context": impact.plain_text.substr(line_start, line_end - line_start),
			"font_size": impact.get_theme_font_size("bold_font_size")})
	return result


## Group by play, not ID: a free repeat has its own card and resolved values.
## Sources are either one-based table positions or keys of live HUD elements.
static func batches(events: Array, sim: Simulation, labels: Dictionary) -> Array[Dictionary]:
	var plays := {}
	for event: Event in events:
		if event.kind != Event.Kind.CARD_PLAYED or event.params.get("turn") != sim.state.turn:
			continue
		var p := event.params
		plays[p["play_order"]] = {"play_order": p["play_order"], "card_id": p["card_id"],
			"turn": sim.state.turn, "automatic": p.get("automatic", false), "sources": {}, "cues": []}
	var order := 0
	for event: Event in events:
		var p := event.params
		if event.kind == Event.Kind.CARD_PLAYED:
			order = int(p["play_order"])
		elif event.kind in [Event.Kind.TURN_STARTED, Event.Kind.TURN_ENDED]:
			order = 0
		var owner := int(p.get("play_order", order))
		if not plays.has(owner):
			continue
		var sources: Dictionary = plays[owner]["sources"]
		var origin := int(p.get("source_order", 0))
		if event.kind in [Event.Kind.CARD_PLAYED, Event.Kind.STATUS_TRIGGERED] and p.has("status"):
			sources[origin if origin > 0 else "special:%s" % p["status"]] = true
			if int(p.get("parent_order", 0)) > 0:
				sources[p["parent_order"]] = true
		if p.has("extended_by"):
			sources[origin if origin > 0 else "%s:%s" % [p["scope"], p["target"]]] = true
		if event.kind == Event.Kind.INDICATOR_CHANGED and is_zero_approx(p["delta"]):
			continue
		# A full combo is earned by this specific resolved payout. The current
		# HUD meter can already include subsequent automatic plays.
		if p.get("indicator") == &"gdp" and p.has("scale_by") and float(p.get("delta", 0)) > 0:
			var card: CardDef = sim.card_db[plays[owner].card_id]
			for effect in card.effects:
				if effect.params.get("target") == "gdp" and effect.params.get("scale_by") == p.scale_by and effect.params.has("cap"):
					if float(p.delta) >= float(effect.params.cap):
						plays[owner]["capped"] = true
					break
		if p.get("scale_by") == "confidence_tiers":
			sources["indicator:confidence"] = true
		for source: int in p.get("source_orders", []):
			if source > 0 and source < owner:
				sources[source] = true
			elif source == 0 and p.get("scale_by") == "active_growth_mods":
				sources["coefficient:gdp_auto"] = true
	var result: Array[Dictionary] = []
	if not plays.is_empty():
		for cue in cues(events, sim, labels):
			if plays.has(cue["play_order"]):
				plays[cue["play_order"]]["cues"].append(cue)
		result.assign(plays.values())
	return result


static func cues(events: Array, sim: Simulation, labels: Dictionary = {}) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var card_id: StringName = &""
	var order := 0
	for event: Event in events:
		var params := event.params
		if event.kind in [Event.Kind.TURN_STARTED, Event.Kind.TURN_ENDED]:
			card_id = &""
		if event.kind == Event.Kind.CARD_PLAYED:
			card_id = StringName(params.get("card_id", ""))
			order = int(params.get("play_order", 0))
		if card_id == &"":
			continue
		var cue := {"card_id": card_id, "play_order": order, "turn": sim.state.turn}
		if event.kind == Event.Kind.INDICATOR_CHANGED:
			var delta := float(params.get("delta", 0))
			if is_zero_approx(delta):
				continue
			var target := StringName(params["indicator"])
			cue.merge({"key": "indicator:%s" % target, "text": TextFormatter.signed(delta),
				"hint": TextFormatter.indicator(labels, target),
				"color": EconomyForecast.change_color(sim, target, float(params["previous"]), float(params["current"]))})
		elif event.kind == Event.Kind.RESOURCE_CHANGED and int(params["amount"]) > 0:
			cue.merge({"key": "resource:%s" % params["resource"], "text": TextFormatter.signed(params["amount"]),
				"color": UiTheme.POSITIVE})
		elif event.kind == Event.Kind.MODIFIER_APPLIED:
			var scope := StringName(params.get("scope", "indicator"))
			var target := StringName(params.get("target", ""))
			var modifier: Modifier
			for entry in sim.state.modifiers:
				if entry.scope == scope and entry.target == target and entry.source == StringName(params.get("source", "")):
					modifier = entry
			if modifier == null:
				continue
			var value := float(params.get("value", modifier.value))
			var number := "×1" if scope == Modifier.SCOPE_SPECIAL else TextFormatter.amount_text(target, value, true)
			if scope != Modifier.SCOPE_SPECIAL and modifier.op == Modifier.Op.MUL:
				number = "×" + TextFormatter.fmt(value)
			if scope != Modifier.SCOPE_SPECIAL and modifier.op == Modifier.Op.OVERRIDE:
				number = "=" + TextFormatter.fmt(value)
			if params.has("extended_by"):
				number = "+%d 回合" % params["extended_by"]
			cue.merge({"key": "%s:%s" % [scope, target], "text": number, "modifier": true,
				"hint": TextFormatter.modifier_target(labels, scope, target), "color": UiTheme.ACCENT})
		else:
			continue
		result.append(cue)
	return result


func fly(cue: Dictionary, origin: Dictionary, target: Control, delay: float = 0.0) -> void:
	if not is_instance_valid(target) or not target.is_inside_tree() or not target.is_visible_in_tree():
		return
	if UiTheme.reduced_motion:
		_pulse(target, cue["color"], cue)
		return
	var text := str(cue["text"])
	var source := {}
	for token: Dictionary in origin.get("tokens", []):
		if token["text"] == text and str(token.get("context", "")).contains(str(cue.get("hint", ""))):
			source = token
			break
	if source.is_empty():
		for token: Dictionary in origin.get("tokens", []):
			if token["text"] == text:
				source = token
				break
	var number := Label.new()
	number.text = text
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var linked := bool(cue.get("linked", false))
	number.add_theme_font_size_override("font_size", 26 if linked else int(source.get("font_size", 16)))
	number.add_theme_font_override("font", UiTheme.ledger_font() if text.contains("回合") or text.contains("百分点") else ImpactText.NUMBER_FONT)
	number.add_theme_color_override("font_color", Color("ffe296") if linked else ImpactText.GOLD)
	number.add_theme_color_override("font_outline_color", UiTheme.INK if linked else Color.WHITE)
	number.add_theme_constant_override("outline_size", 7 if linked else 4)
	number.set_meta("effect_key", cue["key"])
	add_child(number)
	number.global_position = source.get("position", origin.get("fallback", get_global_rect().get_center()))
	# Start above the printed token, even when several values leave together.
	number.position.y -= number.get_combined_minimum_size().y + 4.0
	var start := number.position
	var end := target.get_global_rect().get_center() - global_position - number.get_combined_minimum_size() * 0.5
	if target is Label:
		end.x = target.get_global_rect().end.x - global_position.x + 6
	var bend := (start + end) * 0.5 + Vector2(0, -60)
	number.pivot_offset = number.get_combined_minimum_size() * 0.5
	var tween := number.create_tween()
	number.modulate.a = 0.0
	if delay > 0:
		tween.tween_interval(delay)
		if linked and origin.has("card"):
			var owner_card: WeakRef = origin["card"]
			tween.tween_callback(func() -> void:
				# A rapid next play may have rebuilt the table during the charge.
				if owner_card.get_ref() == null:
					number.queue_free()
			)
	tween.tween_property(number, "modulate:a", 1.0, 0.06)
	tween.tween_method(func(t: float) -> void:
		number.position = start.lerp(bend, t).lerp(bend.lerp(end, t), t)
		number.scale = Vector2.ONE * (1.0 + sin(t * PI) * 0.65)
	, 0.0, 1.0, TRAVEL_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	# Rapid follow-up cards can rebuild the indicator/badge before arrival.
	# Capture a weak reference so even invoking the callback is safe.
	var destination: WeakRef = weakref(target)
	tween.tween_callback(func() -> void: _pulse(destination.get_ref(), cue["color"], cue))
	tween.tween_property(number, "modulate:a", 0.0, 0.12)
	tween.tween_callback(number.queue_free)


func _pulse(target: Control, color: Color, cue: Dictionary = {}) -> void:
	if not is_instance_valid(target) or not target.is_inside_tree():
		return
	if not cue.get("compact", false):
		if not cue.get("linked", false):
			SfxAudio.play(self, &"effect_arrive")
		elif cue.get("key") == "indicator:gdp" and str(cue.get("text", "")).begins_with("+"):
			SfxAudio.play(self, &"payout")
	if UiTheme.reduced_motion:
		arrived.emit(target, cue)
		return
	var pulse := Panel.new()
	pulse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color, 0.13)
	style.border_color = Color(color, 0.5)
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	pulse.add_theme_stylebox_override("panel", style)
	add_child(pulse)
	var start := Rect2(target.global_position - global_position - Vector2(5, 3), target.size + Vector2(10, 6))
	pulse.position = start.position
	pulse.size = start.size
	var tween := pulse.create_tween().set_parallel(true)
	tween.tween_property(pulse, "position", start.position - Vector2(3, 2), PULSE_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(pulse, "size", start.size + Vector2(6, 4), PULSE_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(pulse, "modulate:a", 0.0, PULSE_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(pulse.queue_free)
	arrived.emit(target, cue)
