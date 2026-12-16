extends "res://tools/text_editor/widgets.gd"

signal jump(key: String)
const Story := preload("res://tools/text_editor/story_index.gd")
const Documents := preload("res://tools/text_editor/documents.gd")
var docs: Documents
var story: Story
var controller: GameController
var scenario: String
var current := ""
var content: BoxContainer
var labels: Dictionary
var rules: Label
var route := ""
var chapter := ""


func _ready() -> void:
	content = viewport_box(self)


func show_record(source: Documents, index: Story, game: GameController, key: String, country: String) -> void:
	docs = source
	story = index
	controller = game
	labels = controller.labels
	if current != key:
		content.get_parent().scroll_vertical = 0
	if scenario != country:
		route = ""
		chapter = ""
	scenario = country
	current = key
	clear(content)
	var d: Dictionary = docs.records[key]
	match key.get_slice("/", 0):
		"cards", "aids": _card(d, key.begins_with("aids/"))
		"statuses": _status(d)
		"scenarios": _scenario(d)
		_: _story(d)


func _heading(text: String) -> void:
	caption(content, text, SOFT, 14)


func _go(key: String, prefix := "") -> void:
	if docs.records.has(key):
		var label := prefix + docs.title(key)
		var b := action(content, label + "  ›", jump.emit.bind(key), PAPER, BLUE, true)
		b.tooltip_text = key


func _raw(data: Variant) -> void:
	var t := TextEdit.new()
	t.text = JSON.stringify(data, "  ", false)
	t.editable = false
	t.visible = false
	t.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	t.custom_minimum_size.y = 225
	t.add_theme_font_size_override("font_size", 13)
	var toggle := action(content, "查看底层规则  ▾", func(): t.visible = not t.visible, PAPER, SOFT)
	toggle.toggle_mode = true
	toggle.toggled.connect(func(on): toggle.text = "收起底层规则  ▴" if on else "查看底层规则  ▾")
	content.add_child(t)


func _card(d: Dictionary, aid: bool) -> void:
	_heading("游戏牌面    /    基础费用")
	var card := CardFace.aid_card(AidDef.from_dict(d)) if aid else CardDef.from_dict(d)
	var center := CenterContainer.new()
	content.add_child(center)
	var b := CardButton.new()
	b.theme = UiTheme.build()
	b.custom_minimum_size = Vector2(CardFace.WIDTH, CardFace.HEIGHT)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.focus_mode = Control.FOCUS_NONE
	center.add_child(b)
	CardFace.style(b, card.rarity, true)
	CardFace.fill(b, card, labels, str(card.cost), str(card.political_cost), {"aid": aid})
	var meta := "外援  ·  %d 份" % int(d.get("uses", 1)) if aid else "%s  ·  %s  ·  %s" % [TextFormatter.card_type_name(labels, card.card_type), TextFormatter.rarity_name(labels, card.rarity), "每局一次" if card.once_per_run else "可循环"]
	if card.recovery_route != &"":
		meta += "\n%s %s  ·  第 %d 回合起" % [story.routes.get(String(card.recovery_route), ""), Story.Chapters.get(String(card.requires_flag), ""), card.reward_min_turn]
	caption(content, meta, ACCENT, 14).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var details := box(panel(content, PAPER, 13, 8))
	caption(details, "实际效果  ·  游戏规则", ACCENT)
	rules = caption(details, TextFormatter.effects_text(labels, card.effects, card.card_type), INK, 16)
	if d.get("description", "") != "":
		_heading("叙事预览")
		content.add_child(NarrativeText.create(d.description, SOFT, 15))
	for id in _statuses(d):
		_go("statuses/" + id, "共用状态  ·  ")
	_raw(d.effects)


func _statuses(d: Dictionary) -> Array:
	var result := []
	for effect in d.get("effects", []):
		var target: String = effect.get("params", {}).get("target", "")
		if docs.records.has("statuses/" + target) and not result.has(target):
			result.append(target)
	return result


func _status(d: Dictionary) -> void:
	_heading("规则来源  ·  只读")
	caption(content, d.rule, BLUE)
	caption(content, "生效时间  %s\n叠加  %s" % ["下回合开始" if d.get("start_next_turn", false) else "当回合", "允许" if d.get("stackable", false) else "不叠加"])
	caption(content, labels.statuses[d.id], ACCENT)
	_raw(d)
	_heading("直接引用此状态的卡牌")
	for key: String in docs.records:
		if key.begins_with("cards/") and d.id in _statuses(docs.records[key]):
			_go(key)


func _conditions(d: Dictionary, parent: Node) -> void:
	var parts := PackedStringArray()
	for c in d.get("conditions", []):
		parts.append(TextFormatter.condition_text(labels, Condition.from_dict(c)))
	if d.has("gdp_multiplier"):
		parts.append("GDP ≥ 评审值 × %s（向上取整）" % d.gdp_multiplier)
	if not parts.is_empty():
		caption(parent, "  ·  ".join(parts), ACCENT, 14)


func _scenario(d: Dictionary) -> void:
	_heading("评审与胜利条件" if d.goal.has("review") else "胜利条件")
	_conditions(d.goal, content)
	for arc in Story.Chapters:
		if d.goal.get("review", {}).has(arc):
			_heading(Story.Chapters[arc] + "篇")
			_conditions(d.goal.review[arc], content)
	_timeline()


func _requirements(d: Dictionary, parent: Node) -> void:
	for kind in ["requires_flags", "forbids_flags"]:
		for flag in d.get(kind, []):
			var lead := "需要" if kind == "requires_flags" else "排除"
			var sources: Array = story.inputs.get(flag, []).filter(func(src): return story.compatible(src.key, current))
			if sources.is_empty():
				caption(parent, lead + "  ·  " + Story.Special.get(flag, flag), GOLD, 14)
			else:
				caption(parent, lead + "  ·  " + flag + ("（任选其一）" if sources.size() > 1 else ""), GOLD, 13)
				for src in sources:
					var text := docs.title(src.key)
					if src.choice >= 0:
						text += "  /  " + docs.records[src.key].choices[src.choice].label
					action(parent, "←  " + text, jump.emit.bind(src.key), FAINT, BLUE, true)
	for id in d.get("requires_cabinets", []):
		var member: CabinetDef = controller.cabinets.get(id)
		caption(parent, "需要内阁  ·  " + (member.display_name if member else id), GOLD, 14)


func _outcomes(d: Dictionary, parent: Node) -> void:
	for future in d.get("followup_events", []):
		_link(parent, "events/" + future.event, "+%d 回合  →  " % int(future.get("delay", 1)))
	for flag in d.get("set_flags", []):
		caption(parent, "记录  ·  " + flag, SOFT, 13)
		for ref in story.outputs.get(flag, []):
			if not story.compatible(current, ref.key):
				continue
			var label := "排除  ·  " if ref.excluded else "关联  →  "
			if ref.choice != -1:
				label += "选项 %d  ·  " % (ref.choice + 1)
			_link(parent, ref.key, label)
	if d.has("recovery_route"):
		for row in story.rows[scenario]:
			if row.route == d.recovery_route and row.kind == "event":
				_link(parent, row.key, story.routes[row.route] + "  →  ")
				break
	for effect in d.get("effects", []):
		if effect.kind == "gain_card":
			_link(parent, "cards/" + effect.params.card, "获得  ·  ")
	var reward: Dictionary = d.get("card_reward", {})
	for id in reward.get("cards", []):
		_link(parent, "cards/" + id, "候选  ·  ")
	for r in reward.get("route_groups", {}):
		var group: GroupDef = controller.groups.get(reward.route_groups[r])
		if group:
			for id in group.members:
				_link(parent, "cards/" + String(id), story.routes[r] + "  ·  ")


func _link(parent: Node, key: String, prefix: String) -> void:
	if docs.records.has(key):
		action(parent, prefix + docs.title(key) + "  ›", jump.emit.bind(key), MINT, ACCENT, true)


func _story(d: Dictionary) -> void:
	var row := story.info(scenario, current)
	if row.is_empty():
		_heading("未排入剧本")
		return
	if row.route != "":
		route = row.route
	if row.chapter != "":
		chapter = row.chapter
	var name: String = story.routes.get(row.route, "共用")
	var when: String = "第 %d 回合" % row.turn if row.turn else row.label
	if "末" in row.label:
		when += "末"
	_heading("%s   /   %s %s" % [when, name, Story.Chapters.get(row.chapter, "")])
	if row.kind == "random":
		var until := "至第 %d 回合" % d.max_turn if d.has("max_turn") else "起"
		caption(content, "第 %d 回合%s · 冷却 %d 回合" % [int(d.get("min_turn", 1)), until, int(d.get("cooldown", 6))], SOFT)
	if row.get("origin", "") != "":
		_go(row.origin, "回访来源  ·  ")
	if d.has("outcome"):
		caption(content, "匹配优先级  %d  ·  %s" % [d.get("priority", 0), "达标" if d.outcome == "won" else "失败"], BLUE)
		if d.has("requires_loss_reason"):
			caption(content, "原因  ·  " + d.requires_loss_reason, GOLD, 14)
		_conditions(d, content)
	else:
		var art := ArtAssets.event_picture(d.get("art_id", d.id), 105)
		if art != null:
			content.add_child(art)
	var info := box(panel(content, PAPER, 12, 8))
	caption(info, docs.title(current), INK, 17)
	info.add_child(NarrativeText.create(d.get("epilogue", d.get("description", "")), SOFT, 15))
	_requirements(d, info)
	if d.has("effects"):
		caption(info, TextFormatter.effects_text(labels, TextFormatter.parse_effects(d.effects)), BLUE, 14)
	_outcomes(d, info)
	var choices: Array = d.get("choices", [])
	if not choices.is_empty():
		_heading("选项与分支  ·  关联项仍需满足其他条件")
	for i in choices.size():
		var branch := box(panel(content, PAPER, 12, 8), false, 7)
		caption(branch, "%02d   %s" % [i + 1, choices[i].label], INK)
		_requirements(choices[i], branch)
		_outcomes(choices[i], branch)
	_timeline()


func _timeline() -> void:
	var routes: Dictionary = docs.records["scenarios/" + scenario].get("recovery_routes", {})
	if not routes.is_empty():
		if route == "":
			route = routes.keys()[0]
		if chapter == "":
			chapter = "arc_boom"
		_heading("路线时间线  ·  含条件互斥的候选事件")
		var selector := OptionButton.new()
		for r in routes:
			for arc in Story.Chapters:
				selector.add_item(routes[r] + "  /  " + Story.Chapters[arc] + "篇")
				selector.set_item_metadata(selector.item_count - 1, [r, arc])
				if route == r and chapter == arc:
					selector.select(selector.item_count - 1)
		content.add_child(selector)
		var lane := box(content, false, 5)
		selector.item_selected.connect(func(i):
			var pick: Array = selector.get_item_metadata(i)
			route = pick[0]
			chapter = pick[1]
			_lane(lane)
		)
		_lane(lane)
	else:
		_heading("路线时间线")
		_lane(box(content, false, 5))


func _lane(lane: BoxContainer) -> void:
	clear(lane)
	for row in story.path_rows(scenario, route, chapter):
		var active: bool = current == row.key
		action(lane, row.label + "    " + docs.title(row.key), jump.emit.bind(row.key), ACCENT if active else PAPER, PAPER if active else BLUE, true)
