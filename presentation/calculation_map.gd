class_name CalculationMap
extends VBoxContainer

var open_button: DependencyThumbnail
var overlay: Control
var canvas: DependencyCanvas
var _viewport: Control
var _stage: Control
var _message: Label
var _zoom_label: Label
var _zoom := 1.0
var _pan := Vector2.ZERO
var _dragging := false
var _drag_button: MouseButton = MOUSE_BUTTON_NONE
var _has_data := false
var _sim: Simulation
var _next: GameState
var _focus := ""
var _back_button: Button
var _show_all: CheckBox
var _feedback: CheckBox
var _title: Label
var _detail: ImpactText
var _detail_scroll: ScrollContainer
var waterfall: ContributionWaterfall
var _chart_button: Button
var _graph_button: Button
var _chart_mode := true
var _card_change: Dictionary = {}
var _overview_charts: HBoxContainer
var mini_waterfalls: Dictionary = {}


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open_button = DependencyThumbnail.new()
	open_button.pressed.connect(open_overview)
	add_child(open_button)


func attach(host: Control) -> void:
	overlay = Control.new()
	overlay.name = "EconomyDependencyOverlay"
	overlay.z_index = 1000
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(overlay)
	overlay.hide()
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.06, 0.10, 0.18, 0.78)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(backdrop)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 24)
	overlay.add_child(margin)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme._panel_style(Color("f4f7fc"), Color("b6cbe3"), 14, 2, 16))
	margin.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	panel.add_child(content)
	var toolbar := HBoxContainer.new()
	content.add_child(toolbar)
	_title = Label.new()
	_title.text = "经济主干总览"
	_title.add_theme_font_size_override("font_size", 24)
	_title.add_theme_color_override("font_color", UiTheme.ACCENT_DARK)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(_title)
	_button(toolbar, "−", func() -> void: _set_zoom(_zoom / 1.2, _viewport.size / 2))
	_zoom_label = Label.new()
	_zoom_label.custom_minimum_size.x = 60
	_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toolbar.add_child(_zoom_label)
	_button(toolbar, "+", func() -> void: _set_zoom(_zoom * 1.2, _viewport.size / 2))
	_button(toolbar, "全图", fit_map)
	_button(toolbar, "关闭  Esc", close_map)
	var options := HBoxContainer.new()
	options.add_theme_constant_override("separation", 16)
	content.add_child(options)
	_back_button = Button.new()
	_back_button.text = "← 返回总览"
	_back_button.pressed.connect(show_overview)
	options.add_child(_back_button)
	_graph_button = Button.new()
	_graph_button.text = "依赖图"
	_graph_button.toggle_mode = true
	_graph_button.pressed.connect(func() -> void:
		_chart_mode = false
		_rebuild(true)
	)
	options.add_child(_graph_button)
	_chart_button = Button.new()
	_chart_button.text = "贡献瀑布图"
	_chart_button.toggle_mode = true
	_chart_button.pressed.connect(func() -> void:
		_chart_mode = true
		_rebuild(true)
	)
	options.add_child(_chart_button)
	_show_all = CheckBox.new()
	_show_all.text = "显示零贡献项"
	_show_all.toggled.connect(func(_value: bool) -> void: _rebuild(true))
	options.add_child(_show_all)
	_feedback = CheckBox.new()
	_feedback.text = "显示下一轮反馈"
	_feedback.toggled.connect(func(_value: bool) -> void: _rebuild(true))
	options.add_child(_feedback)
	_message = Label.new()
	_message.text = "总览仅展示增长主干 · 点击指标查看全部影响 · 滚轮缩放／拖动平移"
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.add_theme_color_override("font_color", UiTheme.MUTED)
	content.add_child(_message)
	_viewport = Control.new()
	_viewport.name = "DependencyViewport"
	_viewport.clip_contents = true
	_viewport.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_viewport.size_flags_stretch_ratio = 1.0
	_viewport.mouse_filter = Control.MOUSE_FILTER_STOP
	_viewport.gui_input.connect(_navigate)
	_viewport.resized.connect(func() -> void:
		if overlay.visible:
			fit_map()
	)
	content.add_child(_viewport)
	_stage = Control.new()
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport.add_child(_stage)
	canvas = DependencyCanvas.new()
	_stage.add_child(canvas)
	canvas.node_activated.connect(_activate_node)
	waterfall = ContributionWaterfall.new()
	_stage.add_child(waterfall)
	waterfall.hide()
	_overview_charts = HBoxContainer.new()
	_overview_charts.name = "OverviewWaterfalls"
	_overview_charts.add_theme_constant_override("separation", 12)
	_overview_charts.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_overview_charts.size_flags_stretch_ratio = 1.0
	content.add_child(_overview_charts)
	for id: String in EconomyDependencyGraph.INDICATORS:
		var chart := ContributionWaterfall.new()
		chart.compact = true
		chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
		chart.custom_minimum_size = Vector2(0, 180)
		chart.mouse_filter = Control.MOUSE_FILTER_STOP
		chart.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		chart.gui_input.connect(_mini_chart_input.bind(id))
		_overview_charts.add_child(chart)
		mini_waterfalls[id] = chart
	_detail_scroll = ScrollContainer.new()
	_detail_scroll.custom_minimum_size.y = 145
	_detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_detail_scroll.hide()
	content.add_child(_detail_scroll)
	_detail = ImpactText.create("")
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_scroll.add_child(_detail)


func render(sim: Simulation, next: GameState) -> void:
	_sim = sim
	_next = next
	_has_data = next != null
	_rebuild(false)
	# The thumbnail always shows the overview, independently of the modal's
	# current local selection, and shares the existing forecast snapshot.
	open_button.render(canvas.graph if _focus == "" else EconomyDependencyGraph.build(sim, next))
	if not _has_data:
		_focus = ""
		_detail_scroll.hide()
		close_map()


func set_card_change(value: Dictionary) -> void:
	_card_change = value
	open_button.highlight_changes(_card_change.get("highlight", {}))
	_highlight_card_change()


func _highlight_card_change() -> void:
	var ids: Dictionary = _card_change.get("highlight", {}) if _focus == "" else _card_change.get("term_changes", {}).get("growth_now" if _focus == "growth" else _focus, {})
	canvas.highlight_changes(ids)


func open_waterfall(id: String) -> void:
	if not _has_data:
		return
	_focus = id
	_chart_mode = true
	canvas.selected = ""
	_rebuild(false)
	open_map()


func _rebuild(refit: bool) -> void:
	_stop_drag()
	canvas.render(EconomyDependencyGraph.build(_sim, _next, _focus, _show_all.button_pressed, _feedback.button_pressed))
	var overview := _focus == "" and _has_data
	_overview_charts.visible = overview
	if overview:
		for id: String in mini_waterfalls:
			mini_waterfalls[id].render(EconomyWaterfall.build(_sim, _next, id, _show_all.button_pressed))
	var chart := _chart_mode and _focus in EconomyDependencyGraph.INDICATORS and _has_data
	canvas.visible = not chart
	waterfall.visible = chart
	if chart:
		waterfall.render(EconomyWaterfall.build(_sim, _next, _focus, _show_all.button_pressed))
	_chart_button.visible = _focus in EconomyDependencyGraph.INDICATORS
	_graph_button.visible = _chart_button.visible
	_chart_button.set_pressed_no_signal(chart)
	_graph_button.set_pressed_no_signal(not chart)
	_title.text = canvas.graph.get("title", "经济主干总览")
	if chart:
		_title.text = String(waterfall.data.get("title", "")) + " · 贡献瀑布图"
	_message.text = "上方：指标关系 · 下方：四项贡献瀑布图（点击放大） · 各图使用独立局部刻度" if overview else "悬停查看公式与来源 · 本轮使用结算前数值 · 预测不含未来事件及新增奖励"
	_back_button.visible = _focus != ""
	_feedback.visible = _focus == "" and _next != null and _next.turn > _sim.state.turn
	if canvas.selected != "" and not chart:
		_show_details(canvas.selected)
	else:
		_detail_scroll.hide()
	if refit and overlay.visible:
		_highlight_card_change()
		fit_map.call_deferred()


func _activate_node(id: String) -> void:
	_stop_drag()
	for node: Dictionary in canvas.graph["nodes"]:
		if node["id"] != id:
			continue
		if node.get("action", "") != "":
			_focus = node["action"]
			_chart_mode = true
			canvas.selected = ""
			_detail_scroll.hide()
			_rebuild(true)
		else:
			_show_details(id)
		return


func _show_details(id: String) -> void:
	for node: Dictionary in canvas.graph["nodes"]:
		if node["id"] == id:
			_detail.plain_text = node["title"] + "  " + node["value"] + "\n" + node["tooltip"]
			_detail.text = ImpactText.highlight(_detail.plain_text)
			_detail_scroll.show()
			return


func show_overview() -> void:
	_focus = ""
	canvas.selected = ""
	_detail_scroll.hide()
	_rebuild(true)


func open_map() -> void:
	if not _has_data:
		return
	overlay.get_parent().move_child(overlay, -1)
	overlay.show()
	_highlight_card_change()
	fit_map.call_deferred()


func open_overview() -> void:
	if not _has_data:
		return
	show_overview()
	open_map()


func _mini_chart_input(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_stop_drag()
		open_waterfall(id)
		accept_event()


func close_map() -> void:
	overlay.hide()
	_stop_drag()


func fit_map() -> void:
	var extent: Vector2 = waterfall.extent if waterfall.visible else canvas.graph.get("size", EconomyDependencyGraph.SIZE)
	_zoom = minf(_viewport.size.x / extent.x, _viewport.size.y / extent.y)
	_pan = (_viewport.size - extent * _zoom) / 2
	_transform()


func _set_zoom(value: float, origin: Vector2) -> void:
	var next := clampf(value, 0.35, 2.0)
	_pan = origin - (origin - _pan) * next / _zoom
	_zoom = next
	_transform()


func _transform() -> void:
	_stage.position = _pan
	_stage.scale = Vector2.ONE * _zoom
	_zoom_label.text = "%d%%" % roundi(_zoom * 100)


func _navigate(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE]:
			if event.pressed:
				_dragging = true
				_drag_button = event.button_index
			else:
				_stop_drag()
		accept_event()


func _input(event: InputEvent) -> void:
	# Read release before GUI handling: the pointer may now be over a node,
	# outside the viewport, or over a replacement node after navigation.
	if event is InputEventMouseButton and not event.pressed and event.button_index == _drag_button:
		_stop_drag()
	if not is_instance_valid(overlay) or not overlay.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close_map()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _dragging:
		var mask := MOUSE_BUTTON_MASK_LEFT if _drag_button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_MIDDLE
		if (event.button_mask & mask) == 0:
			_stop_drag()
		else:
			_pan += event.relative
			_transform()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and _viewport.get_global_rect().has_point(event.position):
		# Nodes stop button events, but scrolling over a node still zooms the map.
		_set_zoom(_zoom * (1.15 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15), event.position - _viewport.global_position)
		get_viewport().set_input_as_handled()


func _stop_drag() -> void:
	_dragging = false
	_drag_button = MOUSE_BUTTON_NONE


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_stop_drag()


func _button(parent: Control, title: String, action: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(44, 40)
	button.pressed.connect(action)
	parent.add_child(button)
