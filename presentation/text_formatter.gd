class_name TextFormatter
extends RefCounted

const COMPARATORS := {
	Condition.Comparator.GE: "≥",
	Condition.Comparator.LE: "≤",
	Condition.Comparator.GT: ">",
	Condition.Comparator.LT: "<",
	Condition.Comparator.EQ: "=",
}


static func indicator(labels: Dictionary, id: StringName) -> String:
	return _lookup(labels, "indicators", id)


## Only compact generated rules. Narrative text keeps its authored language.
static func compact_indicators(text: String, labels: Dictionary) -> String:
	for id in EconomyCalculation.SHORT_NAMES:
		var full := indicator(labels, id)
		if not full.is_empty() and full != String(id):
			text = text.replace(full, EconomyCalculation.short_name(id))
	return text


## Generated rules in the game UI share one unit word with the log and the receipt.
static func compact_units(text: String) -> String:
	return text.replace("个百分点", "点")


static func coefficient(labels: Dictionary, id: StringName) -> String:
	return _lookup(labels, "coefficients", id)


static func modifier_target(labels: Dictionary, scope: StringName, id: StringName) -> String:
	if scope == Modifier.SCOPE_SPECIAL:
		return _lookup(labels, "special_modifiers", id)
	if scope == Modifier.SCOPE_REWARD:
		return _lookup(labels, "reward", id)
	if scope == Modifier.SCOPE_FISCAL:
		return _lookup(labels, "fiscal", id)
	if scope == Modifier.SCOPE_COEFFICIENT:
		return coefficient(labels, id)
	return indicator(labels, id)


static func modifier_op(op: int, value: float = 0.0) -> String:
	match op:
		Modifier.Op.ADD:
			return "增加" if value >= 0.0 else "减少"
		Modifier.Op.MUL:
			return "乘以"
		Modifier.Op.OVERRIDE:
			return "设为"
	return "?"


static func resource(labels: Dictionary, id: StringName) -> String:
	return _lookup(labels, "resources", id)


static func event_name(labels: Dictionary, id: StringName) -> String:
	return _lookup(labels, "events", id)


static func card_type_name(labels: Dictionary, id: StringName) -> String:
	var table: Dictionary = labels.get("card_types", {})
	if table is Dictionary and table.has(String(id)):
		return str(table[String(id)])
	match String(id):
		"policy":
			return "政策"
		"reform":
			return "改革"
		_:
			return "投资"


static func rarity_name(labels: Dictionary, id: StringName) -> String:
	return _lookup(labels, "rarities", id)


static func condition_text(labels: Dictionary, condition: Condition) -> String:
	return "%s %s %s" % [
		indicator(labels, condition.indicator),
		COMPARATORS.get(condition.comparator, "?"),
		fmt(condition.value) + EconomyCalculation.suffix(String(condition.indicator)),
	]


static func effect_text(labels: Dictionary, effect: Effect, card_type: StringName = &"") -> String:
	var body := _effect_body(labels, effect, false, false, card_type)
	if effect.condition != null:
		return "若 %s：\n%s" % [condition_text(labels, effect.condition), _indent(body)]
	return body


static func effects_text(labels: Dictionary, effects: Array, card_type: StringName = &"") -> String:
	var parts := PackedStringArray()
	for effect in effects:
		parts.append("• " + effect_text(labels, effect, card_type).replace("\n", "\n  "))
	return "\n".join(parts)


static func _indent(text: String) -> String:
	return "  " + text.replace("\n", "\n  ")


static func trigger_text(labels: Dictionary, trigger: Trigger) -> String:
	return "当「%s」时：\n%s" % [event_name(labels, Event.name_of(trigger.on_kind)), _indent(effects_text(labels, trigger.effects))]


static func signed(value: float) -> String:
	return "+%s" % fmt(value) if value >= 0.0 else fmt(value)


static func fmt(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	var text := "%.3f" % value
	while text.ends_with("0"):
		text = text.trim_suffix("0")
	return text.trim_suffix(".")


static func fmt_1d(value: float) -> String:
	var rounded := snappedf(value, 0.1)
	if is_equal_approx(rounded, roundf(rounded)):
		return str(int(roundf(rounded)))
	return ("%.1f" % rounded).trim_suffix(".0")


static func signed_1d(value: float) -> String:
	var rounded := snappedf(value, 0.1)
	return "+%s" % fmt_1d(rounded) if rounded >= 0.0 else fmt_1d(rounded)


static func compact_value(id: StringName, value: float) -> String:
	var suffix := "%" if String(id) in ["inflation", "unemployment", "interest_rate", "growth"] else ""
	if id in [&"gdp", &"confidence", &"budget", &"political_capital"]:
		return str(int(roundf(value))) + suffix
	return fmt_1d(value) + suffix


static func trend_cue(sim: Simulation, id: StringName, current: float, future: float) -> Dictionary:
	var delta := future - current
	var abs_d := absf(delta)
	if is_equal_approx(current, future):
		return {"text": "", "color": UiTheme.MUTED}
	var color := EconomyForecast.change_color(sim, id, current, future)
	var bars := 1
	if id == &"gdp":
		bars = 3 if abs_d >= 3.0 else (2 if abs_d >= 1.0 else 1)
	elif id == &"confidence":
		bars = 3 if abs_d >= 6.0 else (2 if abs_d >= 2.0 else 1)
	else:
		bars = 3 if abs_d >= 1.2 else (2 if abs_d >= 0.4 else 1)
	var arrow := ("▲" if delta > 0.0 else "▼").repeat(bars)
	return {"text": arrow, "color": color}


static func status_tag(sim: Simulation, id: StringName, value: float) -> Dictionary:
	match id:
		&"gdp":
			var goal := sim.current_goal()
			if goal != null:
				for cond in goal.conditions:
					if cond.indicator == &"gdp" and cond.evaluate(sim.state, sim.economy):
						return {"text": "达标", "color": UiTheme.POSITIVE}
				for cond in goal.loss_conditions:
					if cond.indicator == &"gdp" and absf(value - cond.value) <= 15.0:
						return {"text": "危急", "color": UiTheme.NEGATIVE}
			return {"text": "", "color": UiTheme.MUTED}
		&"inflation":
			var target := sim.economy.coefficient(sim.state, &"inflation_target")
			if value < -4.0:
				return {"text": "通缩危险", "color": UiTheme.NEGATIVE}
			if value < target - 2.0:
				return {"text": "偏冷", "color": UiTheme.WARNING}
			if value <= target + 2.0:
				return {"text": "温和", "color": UiTheme.POSITIVE}
			if value <= target + 6.0:
				return {"text": "偏热", "color": UiTheme.WARNING}
			return {"text": "过热", "color": UiTheme.NEGATIVE}
		&"unemployment":
			if value <= 5.5:
				return {"text": "充分", "color": UiTheme.POSITIVE}
			if value <= 9.0:
				return {"text": "平稳", "color": UiTheme.MUTED}
			if value <= 16.0:
				return {"text": "承压", "color": UiTheme.WARNING}
			return {"text": "严峻", "color": UiTheme.NEGATIVE}
		&"confidence":
			if value >= 75.0:
				return {"text": "高涨", "color": UiTheme.POSITIVE}
			if value >= 50.0:
				return {"text": "平稳", "color": UiTheme.MUTED}
			if value >= 25.0:
				return {"text": "动摇", "color": UiTheme.WARNING}
			return {"text": "恐慌", "color": UiTheme.NEGATIVE}
		&"interest_rate":
			if value <= 2.0:
				return {"text": "宽松", "color": UiTheme.PRUSSIAN}
			if value <= 5.5:
				return {"text": "中性", "color": UiTheme.MUTED}
			return {"text": "紧缩", "color": UiTheme.WARNING}
		&"growth":
			if value >= 2.0:
				return {"text": "强劲", "color": UiTheme.POSITIVE}
			if value >= 0.5:
				return {"text": "稳健", "color": UiTheme.POSITIVE}
			if value >= 0.0:
				return {"text": "停滞", "color": UiTheme.WARNING}
			return {"text": "衰退", "color": UiTheme.NEGATIVE}
	return {"text": "", "color": UiTheme.MUTED}


static func card_face_effects_text(labels: Dictionary, effects: Array, duration_in_header: bool = false, card_type: StringName = &"") -> String:
	var parts := PackedStringArray()
	var last_metric := ""
	for effect: Effect in effects:
		var text := _card_face_effect(labels, effect, duration_in_header, card_type)
		var metric := str(effect.params.get("scale_by", ""))
		if metric == "confidence_tiers" and last_metric == metric:
			text = text.trim_prefix(_scale_rule(metric, card_type, true) + "：\n")
		parts.append(text)
		last_metric = metric
	return "\n".join(parts)


static func _card_face_effect(labels: Dictionary, effect: Effect, duration_in_header: bool, card_type: StringName) -> String:
	if effect.condition != null:
		return effect_text(labels, effect, card_type)
	var params := effect.params
	match effect.kind:
		Effect.Kind.DRAW_CARDS:
			return "抽%d张" % int(params.get("count", 0))
		Effect.Kind.BRANCH:
			var condition: Dictionary = params.get("condition", {})
			if condition.is_empty():
				return card_face_effects_text(labels, parse_effects(params.get("then", [])), false, card_type)
			var trigger := _branch_condition_text(labels, condition).replace("市场信心", "信心")
			if trigger == "本回合此前已出过牌" and params.get("else", []).is_empty():
				var steps := parse_effects(params.get("then", []))
				if steps.size() == 1 and steps[0].kind == Effect.Kind.GAIN_POLITICAL_CAPITAL and steps[0].condition == null:
					return "非首牌：" + _card_face_effect(labels, steps[0], false, card_type)
			var lines := PackedStringArray([trigger + "："])
			for key in ["then", "else"]:
				var branch := parse_effects(params.get(key, []))
				if branch.is_empty():
					continue
				var line := "否则：" if key == "else" else "  "
				for step in branch:
					if step.kind == Effect.Kind.BRANCH or step.condition != null:
						return _effect_body(labels, effect, false, false, card_type)
					var outcome := _card_face_effect(labels, step, false, card_type)
					if line != "  " and not line.ends_with("："):
						if line.strip_edges().length() + outcome.length() > 12:
							lines.append(line)
							line = "  "
						else:
							line += "，"
					line += outcome
				lines.append(line)
			return "\n".join(lines)
	return _effect_body(labels, effect, true, duration_in_header, card_type)


static func amount_text(id: StringName, value: float, short: bool = false) -> String:
	if id == &"budget_retention":
		return signed(value * 100.0) + " 个百分点"
	if not short and id in [&"inflation", &"unemployment", &"interest_rate", &"growth", &"gdp_auto", &"natural_unemployment", &"inflation_target"]:
		return signed(value) + " 个百分点"
	return signed(value)


static func _scale_rule(metric: String, card_type: StringName, short: bool) -> String:
	match metric:
		"policies_played_this_turn", "investments_played_this_turn":
			var policy := metric == "policies_played_this_turn"
			var kind := "政策" if policy else "投资"
			if short:
				return "本回合已出的%s牌" % kind
			return "本回合已打出的%s牌%s" % [kind, "（含本牌）" if CardDef.counts_toward(metric, card_type) else ""]
		"cards_played_this_turn":
			return "本回合出牌" if short else "本回合已打出的牌（含本牌）"
		"active_growth_mods":
			return "在建项目" if short else "仍提供增长的在建项目（标有「工程」，可跨回合）"
		"relief_plays":
			return "本回合此前的就业与信心联动" if short else "本回合此前直接提高信心或降低失业率的出牌次数（同时做到两项只计一次，重打另计，状态奖励和外援不计，含就业线每回合至多一次的转岗培训）"
		"policy_investment_switches":
			return "本回合截至本牌，政策与投资相邻切换" if short else "本回合政策与投资相邻切换的次数（含本牌，改革隔断相邻关系，已得次数保留）"
		"enacted_reforms":
			return "此前已颁的改革" if short else "此前已颁布的不同改革"
		"confidence_tiers":
			return "信心每满 20 点"
	return metric


static func _amount_effect(target: String, params: Dictionary, short: bool, card_type: StringName, window: String = "") -> String:
	var id := StringName(params.get("target", ""))
	var base := float(params.get("amount", params.get("value", 0.0)))
	var unit := "%" if params.get("percent", false) and id == &"gdp" else ""
	var body := target + ("" if short and id == &"gdp_auto" else " ") + amount_text(id, base, short) + unit + window
	if not params.has("scale_by"):
		return body
	var metric := str(params["scale_by"])
	var rule := _scale_rule(metric, card_type, short)
	var per := float(params.get("per_unit", 0.0))
	var bonus := amount_text(id, per, short) + unit
	# Two scaling effects must share one face. Keep the full timing and
	# attribution rules in the detail panel and derive both caps from data.
	if short and params.has("cap") and not is_zero_approx(per):
		var caption := ""
		match metric:
			"active_growth_mods": caption = "每项在建工程"
			"relief_plays": caption = "此前每次就业与信心联动"
			"policy_investment_switches": caption = "每次政策与投资切换（含本牌）"
		if not caption.is_empty():
			var limit := amount_text(id, absf(float(params.cap)), true) + unit
			var maximum := "最多降 " + limit.trim_prefix("+") if per < 0 else "上限 " + limit
			if not is_zero_approx(base):
				var cap := absf(float(params.cap) / per)
				if is_equal_approx(cap, roundf(cap)):
					var count_unit := "项" if metric == "active_growth_mods" else "次"
					return "%s\n%s\n另%s，至多%d%s" % [body, caption, bonus, roundi(cap), count_unit]
				return "%s\n%s\n额外 %s，%s" % [body, caption, bonus, maximum]
			return "%s\n%s %s%s，%s" % [caption, target, bonus, window, maximum]
	var each := "每张"
	if metric in ["active_growth_mods", "enacted_reforms"]:
		each = "每项"
	elif metric == "policy_investment_switches" or metric == "relief_plays":
		each = "每次"
	elif metric == "confidence_tiers":
		each = ""
	var extra := not is_zero_approx(base)
	var trigger := rule
	if not short:
		trigger = "打出时" + rule if metric == "confidence_tiers" else "打出时按%s计算" % rule
	var counts_self := CardDef.counts_toward(metric, card_type)
	if short and counts_self:
		if metric == "cards_played_this_turn":
			trigger = "本回合含本牌"
		else:
			each = "含本牌，" + each
	if extra:
		if short:
			body += "\n%s：\n%s %s" % [trigger, each, bonus]
		else:
			body += "。%s，%s额外 %s" % [trigger, each, bonus]
	else:
		body = trigger + "：" + ("\n" if short else "") + each + target + " " + bonus + window
	if params.has("cap"):
		var cap := absf(float(params["cap"]))
		var limit := amount_text(id, cap, short) + unit
		body += "\n" if short and (extra or window != "" or counts_self) else "，"
		if per < 0:
			body += ("额外最多降低 " if extra else "最多降低 ") + limit.trim_prefix("+")
		else:
			body += ("额外上限 " if extra else "上限 ") + limit
	if not short and (metric.ends_with("_played_this_turn") or metric in ["relief_plays", "policy_investment_switches"]):
		body += "。自动出牌也计入，后续出牌不再追加"
	return body


static func _modifier_text(labels: Dictionary, params: Dictionary, short: bool, in_header: bool, card_type: StringName) -> String:
	var id := StringName(params.get("target", ""))
	var scope := StringName(params.get("scope", "indicator"))
	var duration := int(params.get("duration", -1))
	if scope == Modifier.SCOPE_SPECIAL:
		if id == &"confidence_crash":
			return "【危机效果】" + _lookup(labels, "statuses", id)
		var stacks := int(params.get("stacks", 1))
		var title := "永久" if duration < 0 else ("本回合" if duration == 1 else "%d 回合" % duration)
		if labels.get("delayed_statuses", {}).has(String(id)):
			title += " · 下回合起"
		if stacks > 1:
			title += " · %d 层" % stacks
		var body := _lookup(labels, "status_descriptions" if short else "statuses", id)
		return title + "\n" + body if short else "【%s】%s" % [title, body]
	var target := modifier_target(labels, scope, id)
	var window := ""
	if not in_header:
		window = "永久" if duration < 0 else "%d 回合" % duration
		if duration >= 0 and scope == Modifier.SCOPE_FISCAL:
			window = "%d 财年" % duration if short else "接下来 %d 个财年" % duration
		window = "·" + window.replace(" ", "") if short else " · " + window
	var value := float(params.get("value", 0.0))
	match Modifier.op_from(params.get("op", "add")):
		Modifier.Op.MUL:
			return "%s ×%s%s" % [target, fmt(value), window]
		Modifier.Op.OVERRIDE:
			return "%s 设为 %s%s" % [target, fmt(value), window]
	if id == &"gdp_auto" and short:
		target = "潜在增长"
	elif id == &"u_revert" and value > 0:
		return "每回合失业率超出自然失业率的部分额外回落 %s%%%s" % [fmt(value * 100), window]
	elif id == &"natural_unemployment" and not short:
		target += "（回归基准）"
	elif scope == Modifier.SCOPE_REWARD:
		target = "卡牌与内阁奖励" + target
	return _amount_effect(target, params, short, card_type, window)


static func _effect_body(labels: Dictionary, effect: Effect, short: bool = false, in_header: bool = false, card_type: StringName = &"") -> String:
	var params := effect.params
	match effect.kind:
		Effect.Kind.ADJUST_INDICATOR:
			var id := StringName(params.get("target", ""))
			var name := indicator(labels, id)
			if short:
				name = EconomyCalculation.short_name(id, name)
			return _amount_effect(name, params, short, card_type)
		Effect.Kind.APPLY_MODIFIER:
			return _modifier_text(labels, params, short, in_header, card_type)
		Effect.Kind.REMOVE_MODIFIER:
			if params.get("scope", "") == "coefficient" and params.get("target", "") == "gdp_auto" \
				and params.get("temporary_only", false) and params.get("positive_only", false):
				return "清除所有临时潜在增长加成（保留永久效果）"
			return "清除「%s」效果" % modifier_target(labels, StringName(params.get("scope", "indicator")), StringName(params.get("target", "")))
		Effect.Kind.DRAW_CARDS:
			return "抽 %d 张牌" % int(params.get("count", 0))
		Effect.Kind.CHOOSE_DISCARD_DRAW:
			return "弃掉另 1 张手牌，抽 %d 张牌" % int(params.get("draw_count", 2))
		Effect.Kind.GAIN_BUDGET:
			if params.has("per_investment_played"):
				var refund := "本回合已打出的投资牌每张返还 %d 预算，最多返还 %d" % [int(params["per_investment_played"]), int(params.get("cap", 4))]
				return refund if short else refund + "。自动打出的投资牌也计入，使用外援不计"
			return _amount_effect("预算" if short else "财政预算", params, short, card_type)
		Effect.Kind.GAIN_POLITICAL_CAPITAL:
			return _amount_effect("政治点" if short else "政治行动点", params, short, card_type)
		Effect.Kind.BRANCH:
			var raw_condition = params.get("condition")
			var branch_condition := ""
			if raw_condition is Dictionary:
				branch_condition = _branch_condition_text(labels, raw_condition)
			var then_text := effects_text(labels, parse_effects(params.get("then", [])), card_type)
			var else_text := effects_text(labels, parse_effects(params.get("else", [])), card_type)
			if branch_condition == "":
				return then_text
			if else_text == "":
				return "若 %s：\n%s" % [branch_condition, _indent(then_text)]
			return "若 %s：\n%s\n否则：\n%s" % [branch_condition, _indent(then_text), _indent(else_text)]
		Effect.Kind.GAIN_CARD:
			return "获得卡牌「%s」" % _lookup(labels, "cards", StringName(params.get("card", "")))
		Effect.Kind.EXTEND_MODIFIERS:
			var target_label := modifier_target(labels, StringName(params.get("scope", "coefficient")), StringName(params.get("target", "")))
			var extension := "现有的限时%s加成各延长 %d 回合" % [target_label, maxi(1, int(params.get("amount", 1)))]
			if params.get("projects_only", false):
				extension = "在建项目各延长 %d 回合" % maxi(1, int(params.get("amount", 1)))
			if params.has("extension_cap"):
				extension += "（每项累计续建最多 %d 回合）" % int(params["extension_cap"])
			return extension
		Effect.Kind.SPEND_BUDGET_SCALE:
			var step := maxi(1, int(params.get("step", 2)))
			var max_spend := maxi(0, int(params.get("max_spend", 10)))
			var parts := PackedStringArray([("自动投入≤%d预算" if short else "自动投入最多 %d 预算") % max_spend, "每%d预算一档" % step])
			if not short:
				parts[1] += "，不足一档的预算保留"
			var growth_per := float(params.get("growth_per_unit", 0.0))
			if growth_per > 0.0:
				var growth_name := "潜在增长" if short else coefficient(labels, &"gdp_auto")
				parts.append(("每档%s%s·%d回合" if short else "每档%s %s · %d回合") % [growth_name, amount_text(&"gdp_auto", growth_per, short), int(params.get("duration", 3))])
			var conf_per := float(params.get("confidence_per_unit", 0.0))
			if not is_zero_approx(conf_per):
				parts.append("每档信心 " + signed(conf_per) if short else "每档立即获得 %s 信心" % fmt(conf_per))
			return "\n".join(parts) if short else "。".join(parts)
	return "未知效果"


static func _branch_condition_text(labels: Dictionary, raw_condition: Dictionary) -> String:
	if raw_condition.has("metric"):
		var metric := str(raw_condition.get("metric", ""))
		if metric == "cards_played_this_turn" and raw_condition.get("comparator", "ge") == "ge" and raw_condition.get("value") == 2:
			return "本回合此前已出过牌"
		var metric_names := {
			"policies_played_this_turn": "本回合已打出政策牌",
			"investments_played_this_turn": "本回合已打出投资牌",
			"cards_played_this_turn": "本回合出牌数（含本牌）",
			"active_growth_mods": "在建项目数",
			"relief_plays": "本回合此前就业与信心联动次数",
			"enacted_reforms": "已颁布改革数",
			"confidence_tiers": "市场信心档位（每20点）",
		}
		var op := str(COMPARATORS.get(Condition.COMPARATOR_NAMES.get(raw_condition.get("comparator", "ge"), Condition.Comparator.GE), "≥"))
		return "%s %s %s" % [metric_names.get(metric, metric), op, fmt(float(raw_condition.get("value", 0)))]
	return condition_text(labels, Condition.from_dict(raw_condition))


static func parse_effects(raw: Variant) -> Array[Effect]:
	var effects: Array[Effect] = []
	if not (raw is Array):
		return effects
	for entry in raw:
		if entry is Dictionary:
			effects.append(Effect.from_dict(entry))
	return effects


static func _lookup(labels: Dictionary, section: String, id: StringName) -> String:
	var table = labels.get(section)
	if table is Dictionary and table.has(id):
		return str(table[id])
	if table is Dictionary and table.has(String(id)):
		return str(table[String(id)])
	return String(id)
