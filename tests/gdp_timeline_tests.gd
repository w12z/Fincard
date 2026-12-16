extends SceneTree

const Chart := preload("res://presentation/gdp_timeline.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)


func _run() -> void:
	var plot := Chart.new()
	root.add_child(plot)
	plot.theme = UiTheme.build()
	plot.size = Vector2(900, 72)
	plot.update_series([], 0, false)
	await process_frame
	var history: Array[Dictionary] = [{"turn": 1, "gdp": 128.0, "source": "就职"}]
	plot.update_series(history, 128.01, false)
	_expect(plot._bounds.y - plot._bounds.x > 4, "Tiny opening forecasts must not look like a large shock")
	_expect(not plot._toggle.visible and not plot.is_processing(), "Start without fake animation or irrelevant controls")
	var actual: float = history[0].gdp
	plot.update_series(history, 138, false)
	_expect(plot.is_processing() and history.size() == 1 and history[0].gdp == actual, "Only the projection changes on a forecast update")
	history.append({"turn": 1, "gdp": 136.0, "source": "船台齐发"})
	history.append({"turn": 1, "gdp": 144.0, "source": "船台齐发 · 自动"})
	plot.update_series(history, 146.0, true)
	_expect(plot._previous_count == 1 and plot._history.size() == 3, "Two actual same-turn changes animate independently of the forecast")
	plot._process(0.10)
	var elapsed := plot._progress
	plot.update_series(history, 146.0, true)
	_expect(plot._progress == elapsed, "Repeated renders do not restart animation")
	plot._process(0.15)
	_expect(not plot.is_processing(), "Fast animation settles in a quarter second")
	for turn in range(2, 57):
		history.append({"turn": turn, "gdp": 135.0 + 3.0 * turn + 10.0 * sin(turn), "source": "回合结算"})
	plot.update_series(history, 0, false)
	plot._process(1.0)
	_expect(plot._toggle.visible and history[plot._start].turn == 49, "The eighth most recent turn starts the default window")
	_expect(plot._actual_width(plot._plot()) == plot._plot().size.x, "No forecast area when projection is unavailable")
	plot._toggle.pressed.emit()
	_expect(plot._start == 0 and plot._overview and plot._bounds.x < 128, "The complete mandate includes early turns")
	var motion := InputEventMouseMotion.new()
	motion.position = plot._plot().position
	plot._gui_input(motion)
	_expect(plot._hover == 0, "The first history point can be inspected")
	motion.position = plot._plot().end
	plot._gui_input(motion)
	_expect(plot._hover == history.size() - 1, "The last solid point can be inspected")
	plot.mouse_exited.emit()
	_expect(plot._hover == -1, "No stale crosshair after moving to a card")
	history.append({"turn": 56, "gdp": 95.0, "source": "金融危机"})
	plot.update_series(history, 94, false)
	_expect(plot._overview and plot._bounds.x < 94 and plot._bounds.y > 300, "The viewport includes both a fall and its forecast")
	await process_frame
	plot.size = Vector2(1200, 86)
	plot.update_series([{"turn": 0, "gdp": 100, "source": "就职"}], -1, false)
	_expect(plot._start == 0 and not plot._overview and plot._forecast == 0, "Starting another country clears old data")
	_expect(not plot.is_processing() and not plot._toggle.visible, "No old animations remain after restart")
	plot.free()
	print("GDP TIMELINE TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
