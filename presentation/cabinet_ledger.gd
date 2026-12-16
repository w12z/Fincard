class_name CabinetLedger
extends ColorRect
## One view shared by the active government and the final report.

func _init() -> void:
	name = "CabinetLedger"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.09, 0.12, 0.16, 0.42)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 220
	hide()


func show_members(state: GameState, labels: Dictionary, selected: StringName = &"") -> void:
	UiTheme.clear_children(self)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", UiTheme.panel_style(UiTheme.PARCHMENT, UiTheme.PANEL_BORDER, 24, 1, 24))
	center.add_child(panel)
	var body := VBoxContainer.new()
	body.custom_minimum_size.x = 740
	body.add_theme_constant_override("separation", 12)
	panel.add_child(body)
	var heading := HBoxContainer.new()
	body.add_child(heading)
	var title := _line("内阁贡献    /    第 %d 回合" % state.turn, 24, UiTheme.INK)
	title.add_theme_font_override("font", NarrativeText.FONT)
	heading.add_child(title)
	var close := Button.new()
	close.text = "关闭"
	close.pressed.connect(hide)
	heading.add_child(close)
	body.add_child(_line("统计本届任期内实际生效的次数及累计变化。常驻加成按任命时记录。", 16, UiTheme.MUTED))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = clampf(150 * state.cabinets.size(), 160, minf(620, get_viewport_rect().size.y - 220))
	body.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 12)
	scroll.add_child(list)
	var focus_row: Control
	for member in state.cabinets:
		var stats: Dictionary = state.cabinet_stats.get(member.id, {})
		list.add_child(UiTheme.hairline(false, UiTheme.PANEL_BORDER))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		list.add_child(row)
		if selected == member.id:
			focus_row = row
		var badge := CabinetPortrait.new()
		badge.setup(member, labels)
		badge.custom_minimum_size = Vector2(78,78)
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		badge.focus_mode = Control.FOCUS_NONE
		row.add_child(badge)
		var content := VBoxContainer.new()
		content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(content)
		var header := HBoxContainer.new()
		content.add_child(header)
		header.add_child(_line("%s   ·   %s" % [member.display_name, member.specialty], 19, UiTheme.INK))
		var times := _line("生效 %d 次" % int(stats.get("count", 0)), 16, UiTheme.BRASS_INK)
		times.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		header.add_child(times)
		var rule := _line(member.rule_text, 16, UiTheme.MUTED)
		rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(rule)
		var gains := _line(CabinetRules.summary(stats), 17, UiTheme.VERDIGRIS)
		gains.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(gains)
	show()
	close.grab_focus()
	if focus_row:
		scroll.call_deferred("ensure_control_visible", focus_row)


func _line(caption: String, font_size: int, ink: Color) -> Label:
	var line := Label.new()
	line.text = caption
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_theme_font_size_override("font_size", font_size)
	line.add_theme_color_override("font_color", ink)
	return line


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		hide()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		hide()
