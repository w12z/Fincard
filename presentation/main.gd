extends Control

var controller: GameController
var _screen: Control
var _sound_controls: HBoxContainer
var _base_canvas: Vector2i


func _ready() -> void:
	_base_canvas = get_window().content_scale_size
	get_window().size_changed.connect(_fit_table)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.build()
	_add_background()
	SfxAudio.ensure(self)
	controller = GameController.new()
	add_child(controller)
	# Standalone UI probes also instantiate this scene. Only the real entry point
	# should open a player's save slot.
	if get_tree().current_scene == self and scene_file_path == "res://presentation/main.tscn":
		controller.enable_autosave()
	controller.save_failed.connect(_show_save_error)
	_show_menu()
	_sound_controls = SfxAudio.controls(self)
	add_child(_sound_controls)
	_sound_controls.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_sound_controls.offset_left = -230
	_sound_controls.offset_right = -20
	_sound_controls.offset_top = 16
	_sound_controls.offset_bottom = 48


## Sunlit paper atelier animated backdrop.
func _add_background() -> void:
	UiTheme.add_living_backdrop(self)


func _show_menu() -> void:
	var menu := ScenarioMenu.new()
	_swap(menu)
	menu.setup(controller)
	menu.country_selected.connect(_show_country_profile)
	menu.resume_requested.connect(_on_resume_requested)


func _show_country_profile(scenario_id: StringName) -> void:
	var profile := CountryProfile.new()
	_swap(profile)
	profile.start_requested.connect(_on_start_requested)
	profile.back_requested.connect(_show_menu)
	profile.setup(controller, scenario_id)


func _on_start_requested(scenario_id: StringName) -> void:
	if not controller.has_save():
		_enter_game(scenario_id)
		return
	var confirm := ConfirmationDialog.new()
	confirm.name = "ReplaceSave"
	confirm.title = "开始新任期"
	confirm.dialog_text = "开始新任期将覆盖已有存档。确定继续吗？"
	confirm.ok_button_text = "覆盖并开始"
	confirm.cancel_button_text = "取消"
	confirm.confirmed.connect(_enter_game.bind(scenario_id))
	# CountryProfile locks its start button while the request is in flight.
	confirm.canceled.connect(func():
		confirm.queue_free()
		if _screen is CountryProfile:
			_screen._confirmed = false
			_screen._confirm_button.disabled = false
			_screen._confirm_button.grab_focus()
	)
	_screen.add_child(confirm)
	confirm.popup_centered()
	confirm.get_cancel_button().grab_focus()


func _on_resume_requested() -> void:
	if controller.resume_run():
		_enter_game(controller.simulation.state.scenario_id, true)
	else:
		_show_save_error(controller.save_error if controller.save_error != "" else "未找到上次的存档。")


func _show_save_error(message: String) -> void:
	var notice := AcceptDialog.new()
	notice.title = "存档提示"
	notice.dialog_text = message
	notice.ok_button_text = "知道了"
	notice.confirmed.connect(notice.queue_free)
	notice.canceled.connect(notice.queue_free)
	add_child(notice)
	notice.popup_centered()


func _enter_game(scenario_id: StringName, resuming: bool = false) -> void:
	var ui := GameUI.new()
	ui.remember_pace = get_tree().current_scene == self
	_swap(ui)
	ui.exit_requested.connect(_show_menu)
	ui.setup(controller, scenario_id, resuming)


func _swap(screen: Control) -> void:
	if _screen != null:
		remove_child(_screen)
		_screen.queue_free()
	_screen = screen
	_fit_table()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(screen)
	if is_instance_valid(_sound_controls):
		_sound_controls.visible = not screen is GameUI
		move_child(_sound_controls, get_child_count() - 1)


func _fit_table() -> void:
	var window := get_window()
	var canvas := _base_canvas
	# Keep the two card rows intact while giving text more pixels in small windows.
	if _screen is GameUI:
		var units := clampi(floori(minf(window.size.x / 16.0, window.size.y / 9.0)), 108, 120)
		canvas = Vector2i(16, 9) * units
	if window.content_scale_size != canvas:
		window.content_scale_size = canvas
