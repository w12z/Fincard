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


func _show_country_profile(scenario_id: StringName) -> void:
	var profile := CountryProfile.new()
	_swap(profile)
	profile.start_requested.connect(_on_start_requested)
	profile.back_requested.connect(_show_menu)
	profile.setup(controller, scenario_id)


func _on_start_requested(scenario_id: StringName) -> void:
	var ui := GameUI.new()
	_swap(ui)
	ui.exit_requested.connect(_show_menu)
	ui.setup(controller, scenario_id)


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
