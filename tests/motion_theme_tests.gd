extends SceneTree

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)


func _run() -> void:
	var main = load("res://presentation/main.tscn").instantiate()
	root.add_child(main)
	var background: ShaderMaterial = main.get_node("LivingBackdrop").material
	var paper := UiTheme.card_surface_material(2, 0.27, UiTheme.VERDIGRIS)
	var button := UiTheme.button_sheen_material()
	var live := [background, paper, button]
	UiTheme.reduced_motion = true
	live.append(UiTheme.card_surface_material(3, 0.6, UiTheme.CRIMSON))
	for mat: ShaderMaterial in live:
		_check(mat.get_shader_parameter("reduced_motion") == true, "Existing and newly created shader materials must stop")
	var scratch := UiTheme.button_sheen_material()
	var ref: WeakRef = weakref(scratch)
	scratch = null
	_check(ref.get_ref() == null, "Motion preference must not keep old cards alive")
	for kind in ["HScrollBar", "VScrollBar"]:
		var grabber: StyleBoxFlat = main.theme.get_stylebox("grabber", kind)
		var thickness := grabber.get_minimum_size().x if kind == "VScrollBar" else grabber.get_minimum_size().y
		_check(thickness == 4 and grabber.bg_color.a < 1, "Use a translucent four-pixel thumb")
	main._show_country_profile(&"arcadia")
	_check(main._screen.modulate.a == 1 and main._outgoing == null, "Reduced motion replaces the screen immediately")
	var plot := GdpTimeline.new()
	root.add_child(plot)
	var history := [{"turn": 0, "gdp": 120.0, "source": "就职"}]
	plot.update_series(history, 122.0, false)
	history.append({"turn": 1, "gdp": 126.0, "source": "结算"})
	plot.update_series(history, 127.0, false)
	_check(not plot.is_processing() and plot._progress == 1.0, "Reduced motion always shows the latest GDP without a sweep")
	plot.free()
	UiTheme.reduced_motion = false
	for mat: ShaderMaterial in live:
		_check(mat.get_shader_parameter("reduced_motion") == false, "Changing back restores live materials")
	main._show_menu()
	_check(main._outgoing != null and not main._outgoing.can_process(), "Outgoing screen cannot receive gameplay events")
	main._show_country_profile(&"arcadia")
	await create_timer(0.35).timeout
	_check(main._outgoing == null and main._screen.modulate.a == 1, "A second navigation during the fade discards obsolete screens")
	var audio := SfxAudio.ensure(main)
	main.free()
	audio.free()
	await process_frame
	print("MOTION THEME TESTS %s (%d failures)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(int(failures != 0))
