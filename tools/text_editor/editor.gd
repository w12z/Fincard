extends "res://tools/text_editor/widgets.gd"

const Documents := preload("res://tools/text_editor/documents.gd")
const Story := preload("res://tools/text_editor/story_index.gd")
const Inspector := preload("res://tools/text_editor/inspector.gd")
const FIELD_NAMES := {
	"face_text": "牌面短文", "display_name": "名称", "description": "正文", "title": "标题", "subtitle": "副标题",
	"epilogue": "尾声", "act": "篇章", "story_log": "执政纪要", "lock_reason": "锁定提示",
	"label": "选项文字", "detail": "规则详情", "flavor_text": "风味文字", "goal.description": "目标说明",
	"goal.review.arc_boom.description": "腾飞篇名称", "goal.review.arc_reform.description": "改革篇名称",
}
const TYPES := {"cards": "卡牌", "statuses": "共用状态", "aids": "外援", "events": "剧情事件", "scenarios": "剧本", "endings": "结局"}
const FILTERS := ["全部卡牌", "投资", "政策", "改革", "路线专属", "共用状态", "外援"]
var docs: Documents
var story: Story
var controller: GameController
var current := ""
var scenario := "arcadia"
var story_mode := false
var filter := 0
var history: Array[Dictionary] = []
var editing := {}
var data_dir := "res://data"

var tree := Tree.new()
var search := LineEdit.new()
var dropdown := OptionButton.new()
var card_tab: Button
var story_tab: Button
var save_button: Button
var reset_button: Button
var back_button: Button
var notice: Label
var count: Label
var heading: Label
var form: BoxContainer
var inspector: Inspector
var redraw := Timer.new()
var path_label: Label
var last_card := "cards/starter_infrastructure"
var modal: ConfirmationDialog
var rebuilding := false
var leaves := {}


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), LINE)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = configure()
	add_theme_constant_override("separation", 1)
	var top := box(panel(self, INK, 12), true, 12)
	caption(top, " FINCARD", Color("8bdacb"), 21, false)
	caption(top, "文本工坊  ", PAPER, 19, false)
	card_tab = action(top, "  卡牌  ", _tab.bind(false))
	story_tab = action(top, "  故事线  ", _tab.bind(true))
	notice = caption(top, "", Color("cedde7"), 14)
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	action(top, "重新加载", _request_reload, Color("344959"), PAPER)
	save_button = action(top, "检查并保存", _review, ACCENT, PAPER)
	var main := box(self, true, 1)
	main.size_flags_vertical = FILL
	var left := panel(main, PAPER, 12)
	left.custom_minimum_size.x = 278
	var nav := box(left)
	dropdown.clip_text = true
	dropdown.fit_to_longest_item = false
	dropdown.item_selected.connect(_filter)
	nav.add_child(dropdown)
	search.clear_button_enabled = true
	search.placeholder_text = "搜索名称、正文或 ID"
	search.text_changed.connect(func(_value): _list())
	nav.add_child(search)
	count = caption(nav, "", SOFT, 13)
	tree.hide_root = true
	tree.size_flags_vertical = FILL
	tree.item_selected.connect(_select)
	nav.add_child(tree)
	var paper := panel(main, PAPER, 20)
	paper.size_flags_horizontal = FILL
	paper.size_flags_stretch_ratio = 1.45
	var center := box(paper, false, 14)
	var tools := box(center, true)
	back_button = action(tools, "‹ 返回", _back)
	heading = caption(tools, "", INK, 19)
	reset_button = action(tools, "还原本条", _reset, FAINT, RED)
	form = viewport_box(center)
	var aside := panel(main, FAINT, 16)
	aside.custom_minimum_size.x = 316
	aside.size_flags_horizontal = FILL
	inspector = Inspector.new()
	aside.add_child(inspector)
	inspector.jump.connect(_jump)
	var bottom := box(panel(self, PAPER, 7), true)
	path_label = caption(bottom, "", SOFT, 13)
	action(bottom, "打开备份", _backups)
	redraw.one_shot = true
	redraw.wait_time = 0.24
	add_child(redraw)
	redraw.timeout.connect(_refresh)
	_load()


func _load() -> void:
	var updated := Documents.new()
	var issue := updated.load_data(data_dir)
	if issue != "":
		_message(issue)
		return
	docs = updated
	story = Story.new(docs)
	if controller:
		controller.queue_free()
	controller = GameController.new()
	add_child(controller)
	history.clear()
	redraw.stop()
	_setup_filter()
	_open(current if docs.records.has(current) else "cards/starter_infrastructure", false)


func _setup_filter() -> void:
	paint(card_tab, Color("344959") if story_mode else MINT, PAPER if story_mode else ACCENT)
	paint(story_tab, MINT if story_mode else Color("344959"), ACCENT if story_mode else PAPER)
	search.text = ""
	dropdown.clear()
	if story_mode:
		for id in story.rows:
			dropdown.add_item(docs.title("scenarios/" + id))
		dropdown.select(story.rows.keys().find(scenario))
	else:
		for f in FILTERS:
			dropdown.add_item(f)
		dropdown.select(filter)


func _tab(stories: bool) -> void:
	if docs == null:
		return
	_jump("scenarios/" + scenario if stories else last_card)


func _filter(index: int) -> void:
	if story_mode:
		_jump("scenarios/" + str(story.rows.keys()[index]))
	else:
		filter = index
		_list()
		if not leaves.is_empty() and not leaves.has(current):
			_open(leaves.keys()[0], false)


func _matches(key: String, group: String) -> bool:
	var needle := search.text.strip_edges().to_lower()
	if needle == "" or needle in (key + " " + group).to_lower():
		return true
	for f in docs.fields(key):
		if needle in docs.read(key, f).to_lower():
			return true
	return false


func _list() -> void:
	rebuilding = true
	tree.clear()
	leaves.clear()
	var parent := tree.create_item()
	var folders := {}
	if story_mode:
		_leaf(parent, folders, "scenarios/" + scenario, "", "路线总览  ")
		for row in story.rows[scenario]:
			var group := story.group(row)
			if row.route != "" and row.chapter != "":
				group += "/" + Story.Chapters[row.chapter] + "篇"
			_leaf(parent, folders, row.key, group, row.label + "  ")
	else:
		for key: String in docs.records:
			var category := key.get_slice("/", 0)
			var d: Dictionary = docs.records[key]
			if category == "cards" and filter <= 4:
				var kind := TextFormatter.card_type_name(controller.labels, d.card_type)
				if filter in [1, 2, 3] and kind != FILTERS[filter]:
					continue
				if filter == 4 and not d.has("recovery_route"):
					continue
				var group: String = story.routes.get(d.get("recovery_route", ""), kind)
				_leaf(parent, folders, key, group, "")
			elif (category == "aids" and filter == 6) or (category == "statuses" and filter == 5):
				_leaf(parent, folders, key, TYPES[category], "")
	for folder: TreeItem in folders.values():
		folder.collapsed = search.text.is_empty() and not folder.get_meta("active", false) and folders.size() > 1
	if leaves.has(current):
		leaves[current].select(0)
		tree.ensure_cursor_is_visible()
	count.text = "%d 条  ·  %s" % [leaves.size(), "选择节点查看分支" if story_mode else "按类型与路线分组"]
	if leaves.is_empty():
		count.text = "没有匹配项，请更换关键词"
	rebuilding = false


func _leaf(parent: TreeItem, folders: Dictionary, key: String, group: String, prefix: String) -> void:
	if not docs.records.has(key) or not _matches(key, group):
		return
	var path := ""
	for name in group.split("/", false):
		path += "/" + name
		if not folders.has(path):
			var folder := tree.create_item(parent)
			folder.set_text(0, name)
			folder.set_custom_color(0, BLUE)
			folder.set_selectable(0, false)
			folders[path] = folder
		parent = folders[path]
		if current == key:
			parent.set_meta("active", true)
	var item := tree.create_item(parent)
	item.set_metadata(0, key)
	item.set_meta("prefix", prefix)
	leaves[key] = item
	_label_item(key)


func _label_item(key: String) -> void:
	if not leaves.has(key):
		return
	var item: TreeItem = leaves[key]
	var value: String = ("• " if docs.changes.has(key) else "") + item.get_meta("prefix") + docs.title(key)
	item.set_text(0, value)
	item.set_tooltip_text(0, value + "\n" + key)


func _select() -> void:
	if rebuilding or not tree.get_selected():
		return
	var key = tree.get_selected().get_metadata(0)
	if key != null and key != current:
		_open.call_deferred(key, true, false)


func _jump(key: String) -> void:
	if not docs.records.has(key):
		return
	_remember()
	var category := key.get_slice("/", 0)
	story_mode = category in ["events", "scenarios", "endings"]
	if category in ["scenarios", "endings"]:
		scenario = key.get_slice("/", 1)
	elif category == "events" and story.info(scenario, key).is_empty():
		for id in story.rows:
			if not story.info(id, key).is_empty():
				scenario = id
				break
	elif not story_mode:
		filter = {"aids": 6, "statuses": 5}.get(category, 0)
	_setup_filter()
	_open(key, false)


func _remember() -> void:
	if current != "":
		history.append({"key": current, "story": story_mode, "scenario": scenario, "filter": filter, "query": search.text})


func _back() -> void:
	if history.is_empty():
		return
	var entry: Dictionary = history.pop_back()
	story_mode = entry.story
	scenario = entry.scenario
	filter = entry.filter
	_setup_filter()
	search.text = entry.query
	_open(entry.key, false)


func _open(key: String, remember := true, rebuild := true) -> void:
	if remember:
		_remember()
	current = key
	if not story_mode:
		last_card = key
	redraw.stop()
	_sync_labels()
	if rebuild:
		_list()
	back_button.disabled = history.is_empty()
	var kind := current.get_slice("/", 0)
	var d: Dictionary = docs.records[key]
	heading.text = TYPES[kind] + "  /  " + docs.title(key)
	path_label.text = "  data/" + docs.files[key].trim_prefix(docs.root_dir + "/") + ("     ·     " + d.id if kind == "endings" else "")
	clear(form)
	form.get_parent().scroll_vertical = 0
	editing.clear()
	if kind == "scenarios":
		_map(d)
	if kind == "statuses":
		caption(form, "共用文字会影响所有引用该状态的卡牌。规则参数保持不变。", GOLD)
	if kind == "endings" and story.info(scenario, key).kind == "review":
		caption(form, "这条记录用于第五年评审。当前游戏仅引用标题。", GOLD)
	var prev := -1
	for field in docs.fields(key):
		var i := int(field.get_slice(".", 1)) if field.begins_with("choices.") else -1
		if i != prev:
			prev = i
			caption(form, "选项  %02d" % (i + 1), ACCENT, 17)
			if d.choices[i].has("effects"):
				var effects := TextFormatter.parse_effects(d.choices[i].effects)
				caption(form, "效果  ·  " + TextFormatter.effects_text(controller.labels, effects), BLUE, 14)
		_field(field, kind)
	_status()
	inspector.show_record(docs, story, controller, current, scenario)


func _field(field: String, kind: String) -> void:
	var part: String = field.split(".")[-1]
	var title: String = FIELD_NAMES.get(field, FIELD_NAMES.get(part, field))
	if field == "description" and kind == "cards":
		title = "卡牌叙事  ·  悬停可见"
	elif field == "description" and kind == "aids":
		title = "外援叙事  ·  悬停可见"
	elif field == "description" and kind == "statuses":
		title = "规则短文"
	elif field.begins_with("choices.") and part == "description":
		title = "选项叙事"
	var row := box(form, true)
	caption(row, title, SOFT, 14)
	var value := docs.read(current, field)
	var length_label := caption(row, "%d 字" % value.length(), SOFT, 13, false)
	var input: Control
	if part in ["title", "subtitle", "display_name", "act"]:
		var line := LineEdit.new()
		line.text = value
		line.text_changed.connect(func(_s): _modified(field, line.text, length_label))
		input = line
	else:
		var multi := TextEdit.new()
		multi.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		multi.text = value
		if field == "face_text":
			var card := CardDef.from_dict(docs.records[current])
			multi.placeholder_text = TextFormatter.card_face_effects_text(controller.labels, card.effects, CardFace._short_duration(card) > 0, card.card_type)
			var copy_rule := action(row, "填入自动短文", func():
				multi.begin_complex_operation()
				multi.select_all()
				multi.insert_text_at_caret(multi.placeholder_text)
				multi.end_complex_operation()
				multi.grab_focus()
			)
			copy_rule.disabled = not value.is_empty()
			multi.text_changed.connect(func(): copy_rule.disabled = not multi.text.is_empty())
		multi.custom_minimum_size.y = 84 if part in ["label", "lock_reason", "story_log"] else (200 if kind in ["cards", "endings"] else 128)
		multi.text_changed.connect(func(): _modified(field, multi.text, length_label))
		input = multi
		if field == "face_text":
			multi.custom_minimum_size.y = 115
	input.add_theme_font_size_override("font_size", 17)
	form.add_child(input)
	editing[field] = input
	if field == "face_text":
		caption(form, "留空使用自动生成的短文。手写内容只覆盖牌面，悬停详情和结算仍使用游戏规则。", SOFT, 14)


func _modified(field: String, text: String, counter: Label) -> void:
	if not is_instance_valid(counter) or not counter.is_inside_tree():
		return
	docs.edit(current, field, text)
	counter.text = "%d 字" % text.length()
	_label_item(current)
	_status()
	redraw.start()


func _status() -> void:
	save_button.disabled = docs.changes.is_empty()
	reset_button.disabled = not docs.changes.has(current)
	notice.text = "所有更改已保存" if docs.changes.is_empty() else "%d 条草稿未保存" % docs.changes.size()


func _refresh() -> void:
	_status()
	heading.text = TYPES[current.get_slice("/", 0)] + "  /  " + docs.title(current)
	_sync_labels()
	inspector.show_record(docs, story, controller, current, scenario)


func _sync_labels() -> void:
	for id in controller.cards:
		controller.labels.cards[String(id)] = docs.title("cards/" + String(id))
	for id in controller.statuses:
		controller.statuses[id] = StatusDef.from_dict(docs.records["statuses/" + String(id)])
	controller._populate_status_labels()


func _map(d: Dictionary) -> void:
	var routes: Dictionary = d.get("recovery_routes", {})
	if routes.is_empty():
		caption(form, "首航签约  →  伙伴回信  →  三年任期结局", ACCENT, 16)
		return
	var area := box(panel(form, FAINT, 12, 8), false, 8)
	action(area, "第 24 回合末   ·   选择复苏路线", _jump.bind("events/arcadia_ev_recovery_direction"), INK, PAPER)
	var lanes := box(area, true, 6)
	for route in routes:
		var lane := box(lanes, false, 5)
		lane.size_flags_horizontal = FILL
		var entries := story.path_rows(d.id, route, "")
		for row in entries:
			if row.route == route:
				action(lane, routes[route], _jump.bind(row.key), PAPER, BLUE).clip_text = true
				break
		var fork := caption(lane, "↓  第 40 回合", SOFT, 13)
		fork.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		for arc in Story.Chapters:
			for row in story.path_rows(d.id, route, arc):
				if row.route == route and row.chapter == arc:
					var boom: bool = arc == "arc_boom"
					action(lane, Story.Chapters[arc] + "篇", _jump.bind(row.key), MINT if boom else Color("faeddc"), ACCENT if boom else GOLD)
					break
	caption(area, "第 56 回合终审   ·   点击上方路线可跳转至对应章节", SOFT, 13)


func _reset() -> void:
	_confirm("还原本条", "放弃本条尚未保存的文字？其他草稿会保留。", "还原", func():
		docs.revert(current)
		_open(current, false)
	)


func _request_reload() -> void:
	if docs == null or docs.changes.is_empty():
		_load()
	else:
		_confirm("重新加载", "将放弃全部未保存的草稿，并重新读取项目文件。", "放弃并加载", _load)


func _review() -> void:
	if docs == null or docs.changes.is_empty():
		return
	var lines := PackedStringArray()
	for key in docs.changes:
		lines.append("◆  " + docs.title(key) + "    " + key)
		for field: String in docs.changes[key]:
			var name: String = FIELD_NAMES.get(field, FIELD_NAMES.get(field.split(".")[-1], field))
			if field.begins_with("choices."):
				name = "选项 %d · %s" % [int(field.get_slice(".", 1)) + 1, name]
			var before: String = docs.changes[key][field]
			var after := docs.read(key, field)
			if field == "face_text":
				before = before if before != "" else "（自动生成）"
				after = after if after != "" else "（自动生成）"
			lines.append("%s\n−  %s\n+  %s\n" % [name, before, after])
	_confirm("检查更改   ·   写入前自动备份原文件", "\n".join(lines), "保存全部", _save)


func _save() -> void:
	var issue := docs.save()
	_list()
	_status()
	if issue != "":
		_message(issue)
	else:
		notice.text = "已备份并保存 · 重启游戏生效"


func _backups() -> void:
	var dir := ProjectSettings.globalize_path(Documents.BACKUPS)
	if DirAccess.dir_exists_absolute(dir):
		OS.shell_open(dir)
	else:
		_message("首次保存时会在此处备份原文件。\n" + dir)


func ask_quit() -> void:
	if docs == null or docs.changes.is_empty():
		get_tree().quit()
	else:
		_confirm("还有未保存的草稿", "退出会丢失 %d 条草稿。可取消退出，再点击「检查并保存」。" % docs.changes.size(), "放弃并退出", get_tree().quit)


func _message(value: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "文本工坊"
	dialog.dialog_text = value
	add_child(dialog)
	dialog.close_requested.connect(dialog.queue_free)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.popup_centered()


func _confirm(title: String, detail: String, accept: String, callback: Callable) -> void:
	if is_instance_valid(modal) and modal.visible:
		return
	modal = ConfirmationDialog.new()
	modal.title = title
	modal.ok_button_text = accept
	modal.cancel_button_text = "取消"
	var content := TextEdit.new()
	content.editable = false
	content.add_theme_color_override("font_readonly_color", INK)
	content.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	content.custom_minimum_size = Vector2(610, 410 if accept == "保存全部" else 100)
	content.text = detail
	modal.add_child(content)
	add_child(modal)
	modal.confirmed.connect(callback)
	modal.canceled.connect(modal.queue_free)
	modal.confirmed.connect(modal.queue_free)
	modal.popup_centered()


func _input(event: InputEvent) -> void:
	if is_instance_valid(modal) and modal.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.is_command_or_control_pressed():
		match event.keycode:
			KEY_S: _review()
			KEY_F:
				search.grab_focus()
				search.select_all()
			_: return
		get_viewport().set_input_as_handled()
