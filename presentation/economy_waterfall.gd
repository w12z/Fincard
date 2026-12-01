class_name EconomyWaterfall
extends RefCounted


static func build(sim: Simulation, next: GameState, id: String, show_all: bool = false) -> Dictionary:
	if next == null or id not in EconomyCalculation.INDICATOR_IDS:
		return {}
	var branch: Dictionary = {}
	for candidate in EconomyCalculation.branches(sim, next):
		if candidate["key"] == id:
			branch = candidate
	if branch.is_empty():
		return {}
	var parts := EconomyCalculation.flatten_terms(branch)
	var result := {
		"id": id,
		"title": branch["title"],
		"current": float(branch["current"]),
		"future": float(branch["future"]),
		"delta": float(branch["value"]),
		"rows": [],
		"unit": EconomyCalculation.unit(id),
		"level_suffix": EconomyCalculation.suffix(id),
		"color": EconomyForecast.change_color(sim, StringName(id), branch["current"], branch["future"]),
	}
	var running := float(branch["current"])
	result["rows"].append({"key": "current", "title": "当前值", "from": running, "to": running, "value": running, "kind": "start", "color": UiTheme.ACCENT_DARK, "detail": "本回合当前值"})
	for term in parts:
		var value := float(term["value"])
		if not show_all and is_zero_approx(value):
			continue
		var after := running + value
		result["rows"].append({"key": term["key"], "title": term["title"], "from": running, "to": after, "value": value, "kind": "delta", "color": EconomyForecast.change_color(sim, StringName(id), running, after), "detail": EconomyDependencyGraph.details(term)})
		running = after
	# Bounds and post-settlement triggers above are authoritative differences,
	# not estimated individual cabinet contributions. Do not count them twice.
	result["rows"].append({"key": "future", "title": "最终预测", "from": float(branch["future"]), "to": float(branch["future"]), "value": float(branch["future"]), "kind": "total", "color": result["color"], "detail": "结算后预计值"})
	return result
