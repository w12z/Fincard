class_name InterludeOverlay
extends Control
## Full-screen visual-novel interlude stage bridging macro statecraft and human moments.

signal finished(interlude_id: StringName)

const OVERLAY_Z := 220
const DIALOGUE_HEIGHT := 204.0
const CHARS_PER_SEC := 38.0
const TITLE_HOLD_SECONDS := 0.55

const INK_BG := Color(0.05, 0.07, 0.11, 1.0)
const BAND_BG := Color(0.07, 0.09, 0.14, 0.94)
const CARD_BG := Color(0.04, 0.06, 0.10, 0.88)
const BRASS_RULE := Color(0.84, 0.62, 0.25, 0.82)
const IVORY := Color("f7f1e3")
const WARM_GOLD := Color("dfc07c")
const MUTED_LIGHT := Color("b6b9c2")
const MICRO_GOLD := Color("e2aa49")


class CinemaScrim extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w <= 0.0 or h <= 0.0:
			return
		var top_h := minf(150.0, h * 0.24)
		var bot_top := maxf(0.0, h - DIALOGUE_HEIGHT - 150.0)
		var top_dark := Color(0.04, 0.06, 0.10, 0.84)
		var top_clear := Color(0.04, 0.06, 0.10, 0.0)
		draw_polygon(
			PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, top_h), Vector2(0, top_h)]),
			PackedColorArray([top_dark, top_dark, top_clear, top_clear])
		)
		var bot_clear := Color(0.04, 0.06, 0.10, 0.0)
		var bot_dark := Color(0.04, 0.06, 0.10, 0.82)
		draw_polygon(
			PackedVector2Array([Vector2(0, bot_top), Vector2(w, bot_top), Vector2(w, h), Vector2(0, h)]),
			PackedColorArray([bot_clear, bot_clear, bot_dark, bot_dark])
		)
		draw_line(Vector2(28.0, 72.0), Vector2(w - 28.0, 72.0), Color(BRASS_RULE.r, BRASS_RULE.g, BRASS_RULE.b, 0.28), 1.0)


var _interlude: InterludeDef
var _line_index := 0
var _current_bg := ""
var _current_portrait := ""
var _current_side := ""
var _instant_mode := false
var _title_card_active := false

var _bg_back: TextureRect
var _bg_front: TextureRect
var _bg_tween: Tween
var _ken_burns: Tween

var _stamp_panel: PanelContainer
var _stamp_label: Label
var _chapter_label: Label
var _title_label: Label
var _subtitle_label: Label
var _progress_label: Label
var _prev_button: Button
var _skip_button: Button

var _portrait_stage: Control
var _portrait_frame: PanelContainer
var _portrait_tex: TextureRect
var _portrait_tween: Tween

var _dialogue_band: Control
var _speaker_row: HBoxContainer
var _speaker_bar: ColorRect
var _speaker_label: Label
var _role_label: Label
var _tone_badge: PanelContainer
var _prose_label: NarrativeText
var _prompt_label: Label
var _type_tween: Tween
var _prompt_tween: Tween

var _title_card: ColorRect
var _card_chapter: Label
var _card_title: Label
var _card_subtitle: Label
var _card_tween: Tween


func _init() -> void:
	name = "InterludeOverlay"
	z_index = OVERLAY_Z
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()


func _build() -> void:
	var base := ColorRect.new()
	base.color = INK_BG
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(base)

	_bg_back = _make_bg_rect("BackdropBack")
	_bg_front = _make_bg_rect("BackdropFront")
	add_child(_bg_back)
	add_child(_bg_front)

	add_child(CinemaScrim.new())

	_build_header()
	_build_portrait_stage()
	_build_dialogue_band()
	_build_title_card()


func _make_bg_rect(node_name: String) -> TextureRect:
	var rect := TextureRect.new()
	rect.name = node_name
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.resized.connect(func() -> void: rect.pivot_offset = rect.size * 0.5)
	return rect


func _build_header() -> void:
	var header := MarginContainer.new()
	header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	header.offset_bottom = 74.0
	header.mouse_filter = Control.MOUSE_FILTER_PASS
	for side in ["left", "right"]:
		header.add_theme_constant_override("margin_" + side, 28)
	header.add_theme_constant_override("margin_top", 18)
	header.add_theme_constant_override("margin_bottom", 12)
	add_child(header)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 14)
	bar.mouse_filter = Control.MOUSE_FILTER_PASS
	header.add_child(bar)

	_stamp_panel = PanelContainer.new()
	_stamp_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamp_label = Label.new()
	_stamp_label.text = "幕间演出"
	_stamp_label.add_theme_font_override("font", NarrativeText.FONT)
	_stamp_label.add_theme_font_size_override("font_size", 14)
	_stamp_panel.add_child(_stamp_label)
	bar.add_child(_stamp_panel)

	_chapter_label = Label.new()
	_chapter_label.add_theme_font_size_override("font_size", 14)
	_chapter_label.add_theme_color_override("font_color", WARM_GOLD)
	_chapter_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(_chapter_label)

	_title_label = Label.new()
	_title_label.add_theme_font_override("font", UiTheme.display_font())
	_title_label.add_theme_font_size_override("font_size", 21)
	_title_label.add_theme_color_override("font_color", IVORY)
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_size_override("font_size", 14)
	_subtitle_label.add_theme_color_override("font_color", MUTED_LIGHT)
	_subtitle_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_subtitle_label.clip_text = true
	_subtitle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(_subtitle_label)

	_progress_label = Label.new()
	_progress_label.add_theme_font_size_override("font_size", 14)
	_progress_label.add_theme_color_override("font_color", WARM_GOLD)
	_progress_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(_progress_label)

	_prev_button = _make_header_button("上句")
	_prev_button.pressed.connect(func() -> void:
		_prev_button.release_focus()
		step_back()
	)
	bar.add_child(_prev_button)

	_skip_button = _make_header_button("跳过演出")
	_skip_button.pressed.connect(func() -> void:
		_skip_button.release_focus()
		skip()
	)
	bar.add_child(_skip_button)


func _make_header_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", IVORY)
	btn.add_theme_color_override("font_hover_color", WARM_GOLD)
	btn.add_theme_color_override("font_disabled_color", Color(0.65, 0.67, 0.72, 0.45))
	btn.add_theme_stylebox_override("normal", UiTheme.button_style(Color(0.11, 0.14, 0.20, 0.78), Color(BRASS_RULE, 0.48), 1, 14, 5))
	btn.add_theme_stylebox_override("hover", UiTheme.button_style(Color(0.17, 0.21, 0.28, 0.92), WARM_GOLD, 1, 14, 5))
	btn.add_theme_stylebox_override("pressed", UiTheme.button_style(Color(0.08, 0.11, 0.16, 0.95), WARM_GOLD, 1, 14, 5))
	btn.add_theme_stylebox_override("disabled", UiTheme.button_style(Color(0.10, 0.12, 0.16, 0.45), Color(BRASS_RULE, 0.18), 1, 14, 5))
	return btn


func _build_portrait_stage() -> void:
	_portrait_stage = Control.new()
	_portrait_stage.name = "PortraitStage"
	_portrait_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portrait_stage.offset_top = 80.0
	_portrait_stage.offset_bottom = -DIALOGUE_HEIGHT
	_portrait_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_portrait_stage)

	_portrait_frame = PanelContainer.new()
	_portrait_frame.name = "PortraitFrame"
	_portrait_frame.custom_minimum_size = Vector2(236, 294)
	_portrait_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := UiTheme.asymmetric_panel_style(Color(0.09, 0.11, 0.16, 0.94), WARM_GOLD, 8, 2, 0)
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 18
	style.corner_radius_bottom_right = 2
	style.corner_radius_bottom_left = 2
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	style.shadow_size = 16
	style.shadow_offset = Vector2(0, 4)
	_portrait_frame.add_theme_stylebox_override("panel", style)
	_portrait_frame.visible = false
	_portrait_stage.add_child(_portrait_frame)

	_portrait_tex = TextureRect.new()
	_portrait_tex.name = "PortraitTexture"
	_portrait_tex.custom_minimum_size = Vector2(218, 276)
	_portrait_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_frame.add_child(_portrait_tex)


func _build_dialogue_band() -> void:
	_dialogue_band = PanelContainer.new()
	_dialogue_band.name = "DialogueBand"
	_dialogue_band.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_dialogue_band.offset_top = -DIALOGUE_HEIGHT
	_dialogue_band.mouse_filter = Control.MOUSE_FILTER_PASS
	var band_style := StyleBoxFlat.new()
	band_style.bg_color = BAND_BG
	band_style.border_width_top = 2
	band_style.border_color = BRASS_RULE
	_dialogue_band.add_theme_stylebox_override("panel", band_style)
	add_child(_dialogue_band)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_theme_constant_override("margin_left", 96)
	margin.add_theme_constant_override("margin_right", 96)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 18)
	_dialogue_band.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(vbox)

	_speaker_row = HBoxContainer.new()
	_speaker_row.add_theme_constant_override("separation", 12)
	_speaker_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_speaker_row)

	_speaker_bar = ColorRect.new()
	_speaker_bar.custom_minimum_size = Vector2(4, 24)
	_speaker_bar.color = UiTheme.CRIMSON
	_speaker_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speaker_row.add_child(_speaker_bar)

	_speaker_label = Label.new()
	_speaker_label.add_theme_font_override("font", NarrativeText.FONT)
	_speaker_label.add_theme_font_size_override("font_size", 22)
	_speaker_label.add_theme_color_override("font_color", IVORY)
	_speaker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speaker_row.add_child(_speaker_label)

	_role_label = Label.new()
	_role_label.add_theme_font_size_override("font_size", 15)
	_role_label.add_theme_color_override("font_color", WARM_GOLD)
	_role_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_role_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speaker_row.add_child(_role_label)

	_tone_badge = PanelContainer.new()
	_tone_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tone_badge.add_theme_stylebox_override("panel", UiTheme.button_style(Color(0.24, 0.17, 0.08, 0.85), MICRO_GOLD, 1, 10, 3))
	var tone_text := Label.new()
	tone_text.text = "微观切面"
	tone_text.add_theme_font_size_override("font_size", 13)
	tone_text.add_theme_color_override("font_color", MICRO_GOLD)
	_tone_badge.add_child(tone_text)
	_speaker_row.add_child(_tone_badge)

	_prose_label = NarrativeText.create("", IVORY, 22)
	_prose_label.name = "DialogueText"
	_prose_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_prose_label.add_theme_constant_override("line_spacing", 9)
	vbox.add_child(_prose_label)

	var footer := HBoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(footer)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(spacer)

	_prompt_label = Label.new()
	_prompt_label.text = "点击或按空格继续 ▸"
	_prompt_label.add_theme_font_size_override("font_size", 14)
	_prompt_label.add_theme_color_override("font_color", WARM_GOLD)
	_prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(_prompt_label)


func _build_title_card() -> void:
	_title_card = ColorRect.new()
	_title_card.name = "TitleCard"
	_title_card.color = CARD_BG
	_title_card.visible = false
	_title_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_title_card)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_card.add_child(center)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 14)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(stack)

	_card_chapter = Label.new()
	_card_chapter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_chapter.add_theme_font_size_override("font_size", 16)
	_card_chapter.add_theme_color_override("font_color", WARM_GOLD)
	stack.add_child(_card_chapter)

	_card_title = Label.new()
	_card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_title.add_theme_font_override("font", UiTheme.display_font())
	_card_title.add_theme_font_size_override("font_size", 36)
	_card_title.add_theme_color_override("font_color", IVORY)
	stack.add_child(_card_title)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(220, 2)
	divider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	divider.color = BRASS_RULE
	stack.add_child(divider)

	_card_subtitle = Label.new()
	_card_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_subtitle.add_theme_font_size_override("font_size", 16)
	_card_subtitle.add_theme_color_override("font_color", MUTED_LIGHT)
	stack.add_child(_card_subtitle)


func play(interlude: InterludeDef, skip_title_card: bool = false, instant_text: bool = false) -> void:
	if interlude == null or interlude.lines.is_empty():
		return
	_kill_tweens()
	_interlude = interlude
	_line_index = 0
	_current_bg = ""
	_current_portrait = ""
	_current_side = ""
	_instant_mode = instant_text or UiTheme.reduced_motion
	_chapter_label.text = interlude.chapter_tag
	_title_label.text = interlude.title
	_subtitle_label.text = interlude.subtitle
	_card_chapter.text = interlude.chapter_tag
	_card_title.text = interlude.title
	_card_subtitle.text = interlude.subtitle
	visible = true
	_render_line(true)
	if not skip_title_card and not UiTheme.reduced_motion:
		_play_title_card()
	else:
		_title_card_active = false
		_title_card.visible = false
	_start_prompt_pulse()


func stop() -> void:
	_kill_tweens()
	visible = false
	_interlude = null
	_title_card_active = false
	_title_card.visible = false


func skip() -> void:
	if _interlude == null:
		return
	var completed_id := _interlude.id
	stop()
	finished.emit(completed_id)


func step_back() -> void:
	if _interlude == null or _line_index <= 0:
		return
	_title_card_active = false
	_title_card.visible = false
	_line_index -= 1
	_render_line(true)


func advance() -> void:
	if _interlude == null:
		return
	if _title_card_active:
		_dismiss_title_card()
		return
	if _type_tween != null and _type_tween.is_valid():
		_finish_typewriter()
		return
	if _line_index + 1 < _interlude.lines.size():
		_line_index += 1
		_render_line(false)
		return
	skip()


func jump_to_line(index: int, instant_text: bool = true) -> void:
	if _interlude == null or _interlude.lines.is_empty():
		return
	_title_card_active = false
	_title_card.visible = false
	if _card_tween != null and _card_tween.is_valid():
		_card_tween.kill()
	_line_index = clampi(index, 0, _interlude.lines.size() - 1)
	_instant_mode = instant_text
	_render_line(true)


func _render_line(immediate_backdrop: bool) -> void:
	if _interlude == null or _line_index < 0 or _line_index >= _interlude.lines.size():
		return
	var line: Dictionary = _interlude.lines[_line_index]
	var total := _interlude.lines.size()
	_progress_label.text = "%d / %d" % [_line_index + 1, total]
	_prev_button.disabled = _line_index == 0

	var tone := str(line.get("tone", "macro"))
	var is_micro := tone == "micro"
	_stamp_label.text = "微观切面 · 幕间" if is_micro else "幕间演出"
	var stamp_accent := MICRO_GOLD if is_micro else UiTheme.CRIMSON
	_stamp_label.add_theme_color_override("font_color", stamp_accent)
	_stamp_panel.add_theme_stylebox_override("panel", UiTheme.button_style(Color(0.08, 0.09, 0.13, 0.72), stamp_accent, 1, 10, 3))
	_tone_badge.visible = is_micro

	var bg_name := str(line.get("bg", ""))
	if bg_name != "" and bg_name != _current_bg:
		_update_backdrop(bg_name, immediate_backdrop)

	var speaker := str(line.get("speaker", ""))
	var role := str(line.get("role", ""))
	if speaker.is_empty() and role.is_empty():
		_speaker_row.visible = false
	else:
		_speaker_row.visible = true
		_speaker_label.text = speaker
		_role_label.text = role
		_speaker_bar.color = MICRO_GOLD if is_micro else UiTheme.CRIMSON

	var portrait_name := str(line.get("portrait", ""))
	var side := str(line.get("side", "left"))
	_update_portrait(portrait_name, side, immediate_backdrop)

	var text := str(line.get("text", ""))
	_prose_label.text = text
	_prompt_label.text = "进入决策 ▸" if _line_index == total - 1 else "点击或按空格继续 ▸"
	_start_typewriter(text)


func _update_backdrop(bg_name: String, immediate: bool) -> void:
	var tex := ArtAssets.texture("res://assets/events/%s.webp" % bg_name)
	_current_bg = bg_name
	if tex == null:
		return
	if _bg_tween != null and _bg_tween.is_valid():
		_bg_tween.kill()
	if _ken_burns != null and _ken_burns.is_valid():
		_ken_burns.kill()
	if immediate or UiTheme.reduced_motion or _bg_front.texture == null:
		_bg_front.texture = tex
		_bg_front.modulate = Color.WHITE
		_bg_front.scale = Vector2.ONE
		_bg_back.texture = tex
	else:
		_bg_back.texture = _bg_front.texture
		_bg_back.scale = _bg_front.scale
		_bg_front.texture = tex
		_bg_front.scale = Vector2.ONE
		_bg_front.modulate = Color(1, 1, 1, 0)
		_bg_tween = create_tween()
		_bg_tween.tween_property(_bg_front, "modulate:a", 1.0, 0.42).set_trans(Tween.TRANS_SINE)
	if not _instant_mode:
		_bg_front.pivot_offset = _bg_front.size * 0.5
		_ken_burns = create_tween()
		_ken_burns.tween_property(_bg_front, "scale", Vector2(1.045, 1.045), 14.0).set_trans(Tween.TRANS_SINE)


func _update_portrait(portrait_name: String, side: String, immediate: bool) -> void:
	var tex: Texture2D = null
	if portrait_name != "":
		tex = ArtAssets.texture("res://assets/portraits/%s.webp" % portrait_name)
	if tex == null:
		_current_portrait = ""
		_current_side = ""
		_portrait_frame.visible = false
		return
	var changed := portrait_name != _current_portrait or side != _current_side or not _portrait_frame.visible
	_current_portrait = portrait_name
	_current_side = side
	_portrait_tex.texture = tex
	_portrait_frame.visible = true
	_position_portrait_frame(side)
	if changed and not immediate and not _instant_mode:
		if _portrait_tween != null and _portrait_tween.is_valid():
			_portrait_tween.kill()
		var shift := -18.0 if side == "left" else (18.0 if side == "right" else 0.0)
		var base_left := _portrait_frame.offset_left
		var base_right := _portrait_frame.offset_right
		_portrait_frame.modulate = Color(1, 1, 1, 0)
		_portrait_frame.offset_left = base_left + shift
		_portrait_frame.offset_right = base_right + shift
		_portrait_tween = create_tween().set_parallel()
		_portrait_tween.tween_property(_portrait_frame, "modulate:a", 1.0, 0.24).set_trans(Tween.TRANS_CUBIC)
		_portrait_tween.tween_property(_portrait_frame, "offset_left", base_left, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_portrait_tween.tween_property(_portrait_frame, "offset_right", base_right, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_portrait_frame.modulate = Color.WHITE


func _position_portrait_frame(side: String) -> void:
	var w := 236.0
	var h := 294.0
	if side == "right":
		_portrait_frame.anchor_left = 1.0
		_portrait_frame.anchor_right = 1.0
		_portrait_frame.anchor_top = 1.0
		_portrait_frame.anchor_bottom = 1.0
		_portrait_frame.offset_left = -72.0 - w
		_portrait_frame.offset_right = -72.0
	elif side == "center":
		_portrait_frame.anchor_left = 0.5
		_portrait_frame.anchor_right = 0.5
		_portrait_frame.anchor_top = 1.0
		_portrait_frame.anchor_bottom = 1.0
		_portrait_frame.offset_left = -w * 0.5
		_portrait_frame.offset_right = w * 0.5
	else:
		_portrait_frame.anchor_left = 0.0
		_portrait_frame.anchor_right = 0.0
		_portrait_frame.anchor_top = 1.0
		_portrait_frame.anchor_bottom = 1.0
		_portrait_frame.offset_left = 72.0
		_portrait_frame.offset_right = 72.0 + w
	_portrait_frame.offset_top = -h
	_portrait_frame.offset_bottom = 0.0


func _start_typewriter(text: String) -> void:
	if _type_tween != null and _type_tween.is_valid():
		_type_tween.kill()
	if _instant_mode or text.is_empty():
		_prose_label.visible_characters = -1
		return
	var count := text.length()
	_prose_label.visible_characters = 0
	var duration := clampf(float(count) / CHARS_PER_SEC, 0.18, 2.6)
	_type_tween = create_tween()
	_type_tween.tween_property(_prose_label, "visible_characters", count, duration)
	_type_tween.finished.connect(func() -> void: _prose_label.visible_characters = -1)


func _finish_typewriter() -> void:
	if _type_tween != null and _type_tween.is_valid():
		_type_tween.kill()
	_prose_label.visible_characters = -1


func _play_title_card() -> void:
	if _card_tween != null and _card_tween.is_valid():
		_card_tween.kill()
	_title_card_active = true
	_title_card.visible = true
	_title_card.modulate = Color(1, 1, 1, 0)
	_card_tween = create_tween()
	_card_tween.tween_property(_title_card, "modulate:a", 1.0, 0.25)
	_card_tween.tween_interval(TITLE_HOLD_SECONDS)
	_card_tween.tween_property(_title_card, "modulate:a", 0.0, 0.25)
	_card_tween.finished.connect(_dismiss_title_card)


func _dismiss_title_card() -> void:
	if _card_tween != null and _card_tween.is_valid():
		_card_tween.kill()
	_title_card_active = false
	_title_card.visible = false


func _start_prompt_pulse() -> void:
	if _prompt_tween != null and _prompt_tween.is_valid():
		_prompt_tween.kill()
	if _instant_mode:
		_prompt_label.modulate = Color.WHITE
		return
	_prompt_tween = create_tween().set_loops()
	_prompt_tween.tween_property(_prompt_label, "modulate:a", 0.45, 0.75).set_trans(Tween.TRANS_SINE)
	_prompt_tween.tween_property(_prompt_label, "modulate:a", 1.0, 0.75).set_trans(Tween.TRANS_SINE)


func _kill_tweens() -> void:
	for tw in [_bg_tween, _ken_burns, _portrait_tween, _type_tween, _prompt_tween, _card_tween]:
		if tw != null and tw.is_valid():
			tw.kill()


func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		advance()
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			advance()
			get_viewport().set_input_as_handled()
		elif event.keycode in [KEY_LEFT, KEY_BACKSPACE]:
			step_back()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE:
			skip()
			get_viewport().set_input_as_handled()
