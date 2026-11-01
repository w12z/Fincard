class_name ForecastChange
extends RefCounted

const INDICATORS: Array[StringName] = [&"gdp", &"inflation", &"unemployment", &"confidence", &"interest_rate", &"growth"]
const DRIVERS := {
	&"gdp_auto": "潜在增长", &"inflation_target": "通胀目标", &"natural_unemployment": "自然失业率",
	&"infl_anchor": "额外通胀回归", &"u_revert": "额外就业回归",
}


static func capture(sim: Simulation, predicted: GameState = null) -> Dictionary:
	if predicted == null:
		predicted = sim.forecast_next_turn()
	if predicted == null:
		return {}
	var data := {"turn": sim.state.turn, "forecast": {}, "drivers": {}, "current": {}, "terms": {}, "drag": EconomyBuilder.inflation_growth_drag(sim.state, sim.economy)}
	for id in INDICATORS:
		data["forecast"][id] = sim.economy.value(predicted, id)
		data["current"][id] = sim.economy.value(sim.state, id)
	for id: StringName in DRIVERS:
		data["drivers"][id] = sim.economy.coefficient(sim.state, id)
	for branch in EconomyCalculation.branches(sim, predicted):
		if branch["key"] not in ["gdp", "inflation", "unemployment", "confidence", "growth_now"]:
			continue
		var terms := {}
		for child: Dictionary in branch["children"]:
			if child["key"] == "equation":
				for term: Dictionary in child["children"]:
					terms[term["key"]] = float(term["value"])
			else:
				terms[child["key"]] = float(child["value"])
		data["terms"][branch["key"]] = terms
	return data


static func compare(sim: Simulation, before: Dictionary, predicted: GameState, card_id: StringName) -> Dictionary:
	if before.is_empty() or predicted == null or int(before["turn"]) != sim.state.turn:
		return {}
	var after := capture(sim, predicted)
	var card: CardDef = sim.card_db.get(card_id)
	var result := {"card_id": card_id, "name": card.display_name if card != null else String(card_id), "turn": sim.state.turn, "rows": [], "drivers": [], "highlight": {}, "term_changes": {}}
	for id in INDICATORS:
		var old := float(before["forecast"][id])
		var future := float(after["forecast"][id])
		if not is_equal_approx(old, future):
			result["rows"].append({"id": id, "before": old, "after": future, "delta": future - old, "color": EconomyForecast.change_color(sim, id, old, future)})
			if id in [&"gdp", &"inflation", &"unemployment", &"confidence"]:
				result["highlight"]["next_" + String(id)] = true
	for id: StringName in DRIVERS:
		var old := float(before["drivers"][id])
		var current := float(after["drivers"][id])
		if not is_equal_approx(old, current):
			result["drivers"].append({"name": DRIVERS[id], "before": old, "after": current, "delta": current - old})
			if id == &"gdp_auto":
				result["highlight"]["potential"] = true
	for id in [&"confidence", &"interest_rate", &"inflation", &"unemployment", &"gdp"]:
		var old := float(before["current"][id])
		var current := float(after["current"][id])
		if not is_equal_approx(old, current):
			result["drivers"].append({"name": {&"confidence": "即时信心", &"interest_rate": "有效利率", &"inflation": "即时通胀", &"unemployment": "即时失业率", &"gdp": "即时GDP"}[id], "before": old, "after": current, "delta": current - old})
			if id == &"confidence":
				result["highlight"]["confidence"] = true
			elif id == &"interest_rate":
				result["highlight"]["interest"] = true
	if not is_equal_approx(float(before["current"][&"growth"]), float(after["current"][&"growth"])):
		result["highlight"]["growth"] = true
	if not is_equal_approx(float(before["drag"]), float(after["drag"])):
		result["highlight"]["drag"] = true
	for id in after["terms"]:
		var keys: Dictionary = before["terms"].get(id, {}).duplicate()
		keys.merge(after["terms"][id])
		var changed := {}
		for key in keys:
			if not is_equal_approx(float(before["terms"].get(id, {}).get(key, 0)), float(after["terms"][id].get(key, 0))):
				changed["term_" + String(key)] = true
		if not changed.is_empty():
			changed["total"] = true
			changed["result"] = true
		result["term_changes"][id] = changed
	return result
