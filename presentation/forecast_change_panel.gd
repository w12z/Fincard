class_name ForecastChangePanel
extends PanelContainer

var data: Dictionary = {}
var _content: VBoxContainer
var _pulse: Tween


func _init() -> void:
	add_theme_stylebox_override("panel", UiTheme._panel_style(Color("edf6ff"), Color("7aa6db"), 8, 2, 10))
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 5)
	add_child(_content)
	hide()


func clear() -> void:
	data = {}
	if _pulse != null:
		_pulse.kill()
	modulate = Color.WHITE
	hide()


func show_pending(card_name: String) -> void:
	data = {}
	_reset_content()
	_content.add_child(ImpactText.create(card_name + " · 预测对比", UiTheme.ACCENT_DARK))
	_content.add_child(ImpactText.create("完成本次选牌后更新；不猜测尚未完成的选择。", UiTheme.MUTED, 12))
	show()


func render(value: Dictionary, _sim: Simulation, labels: Dictionary) -> void:
	data = value
	_reset_content()
	if data.is_empty():
		hide()
		return
	_content.add_child(ImpactText.create("本次出牌 · " + String(data["name"]), UiTheme.ACCENT_DARK, 14))
	for driver: Dictionary in data["drivers"]:
		_content.add_child(ImpactText.create("%s %s" % [driver["name"], TextFormatter.signed(driver["delta"])], UiTheme.TEXT, 12))
	if data["rows"].is_empty():
		_content.add_child(ImpactText.create("本轮经济指标预测未改变", UiTheme.MUTED, 13))
	for row: Dictionary in data["rows"]:
		var id := StringName(row["id"])
		var suffix := "%" if id in [&"inflation", &"unemployment", &"interest_rate", &"growth"] else ""
		var short_name: String = {&"gdp": "GDP", &"inflation": "通胀", &"unemployment": "失业率", &"confidence": "信心", &"interest_rate": "利率", &"growth": "增长率"}.get(id, TextFormatter.indicator(labels, id))
		var text := "%s预测\n%s%s → %s%s" % [short_name, TextFormatter.fmt(row["before"]), suffix, TextFormatter.fmt(row["after"]), suffix]
		var label := ImpactText.create(text, UiTheme.TEXT, 13)
		label.text += " [color=#%s](%s)[/color]" % [row["color"].to_html(false), TextFormatter.signed(row["delta"])]
		label.tooltip_text = "差值单位：" + ("个百分点" if suffix != "" else ("GDP" if id == &"gdp" else "信心点"))
		_content.add_child(label)
	_content.add_child(ImpactText.create("含本次连带触发；百分率差值为百分点。", UiTheme.MUTED, 11))
	show()
	if _pulse != null:
		_pulse.kill()
	_pulse = create_tween()
	_pulse.tween_property(self, "modulate", Color("c5e5ff"), 0.16)
	_pulse.tween_property(self, "modulate", Color.WHITE, 0.55)


func _reset_content() -> void:
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
