extends SceneTree

var failures := 0
var controller: GameController


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _settle() -> void:
	for frame in 6:
		await process_frame


func _mouse(point: Vector2, pressed: bool, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = button
	event.pressed = pressed
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed and button == MOUSE_BUTTON_LEFT else (MOUSE_BUTTON_MASK_MIDDLE if pressed and button == MOUSE_BUTTON_MIDDLE else 0)
	root.push_input(event, true)


func _motion(point: Vector2, relative: Vector2, mask: int = 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.relative = relative
	event.button_mask = mask
	root.push_input(event, true)


func _click_node(view: CalculationMap, key: String) -> void:
	var point: Vector2 = view.canvas.cards[key].get_global_rect().get_center()
	_motion(point, Vector2.ZERO)
	_mouse(point, true)
	_expect(not view._dragging, "Pressing a node must not start canvas dragging: %s" % key)
	_mouse(point, false)
	await _settle()
	_expect(not view._dragging, "Releasing a node leaves no drag state: %s" % key)
	var pan := view._pan
	_motion(point + Vector2(40, 20), Vector2(40, 20))
	await _settle()
	_expect(view._pan == pan, "Mouse movement after node click must not move the canvas: %s" % key)


func _run() -> void:
	controller = GameController.new()
	controller.seed_value = 7
	root.add_child(controller)
	controller.rules["random_event_chance"] = 0
	controller.start_run(&"arcadia")
	controller.simulation.apply_command(Command.choose_reward([]))
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	var view := CalculationMap.new()
	host.add_child(view)
	view.attach(host)
	view.render(controller.simulation, controller.simulation.forecast_next_turn())
	view.open_map()
	await _settle()
	await _click_node(view, "interest")
	_expect(view._detail_scroll.visible, "Real mouse click opens node details")
	await _click_node(view, "next_confidence")
	_expect(view._focus == "confidence", "Real mouse click navigates to the local graph")
	view._graph_button.pressed.emit()
	await _settle()
	await _click_node(view, "term_growth")
	_expect(view._detail_scroll.visible, "Local contributions remain clickable after navigation")
	view.show_overview()
	await _settle()
	var blank := view._viewport.global_position + Vector2(12, 12)
	_mouse(blank, true)
	_expect(view._dragging, "Blank canvas still starts dragging")
	var before := view._pan
	_motion(blank + Vector2(30, 15), Vector2(30, 15), MOUSE_BUTTON_MASK_LEFT)
	_expect(view._pan == before + Vector2(30, 15), "Held mouse pans the blank canvas")
	# Release over a button rather than the original blank area.
	var target: Vector2 = view.canvas.cards["interest"].get_global_rect().get_center()
	_mouse(target, false)
	_expect(not view._dragging, "Release over a node ends a blank-canvas drag")
	before = view._pan
	_motion(target + Vector2(20, 20), Vector2(20, 20))
	_expect(view._pan == before, "Released drag cannot follow later pointer movement")
	var zoom := view._zoom
	_mouse(target, true, MOUSE_BUTTON_WHEEL_UP)
	_expect(view._zoom > zoom and not view._dragging, "Wheel zoom works over a node without starting a drag")
	view.fit_map()
	_mouse(blank, true, MOUSE_BUTTON_MIDDLE)
	before = view._pan
	_motion(blank + Vector2(20, 10), Vector2(20, 10), MOUSE_BUTTON_MASK_MIDDLE)
	_expect(view._pan == before + Vector2(20, 10), "Middle-button blank-canvas panning remains usable")
	_mouse(Vector2(-20, -20), false, MOUSE_BUTTON_MIDDLE)
	_expect(not view._dragging, "Releasing outside the viewport also ends panning")
	_mouse(blank, true)
	before = view._pan
	_motion(blank + Vector2(20, 10), Vector2(20, 10))
	_expect(not view._dragging and view._pan == before, "Motion without a held button cancels stale drag state defensively")
	_mouse(blank, false)
	_mouse(blank, true)
	view.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_expect(not view._dragging, "Losing application focus cancels panning")
	_mouse(blank, false)
	view.close_map()
	view.open_map()
	await _settle()
	await _click_node(view, "next_gdp")
	_expect(view._focus == "gdp", "Closing and reopening leaves nodes interactive")
	host.free()
	controller.free()
	await create_timer(0.35).timeout
	print("CALCULATION MAP INPUT TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(0 if failures == 0 else 1)
