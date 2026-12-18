class_name CardFace
extends RefCounted
## Hand-cut asymmetric card with folded dog-ear corner, off-center paper crease, and shader sheen.

const WIDTH := 200.0
const HAND_MIN_WIDTH := 144.0
const HEIGHT := 300.0


class CardSheet extends Control:
	var rarity_color := Color("737373")
	var type_color := Color("1e66c8")
	var rarity_level := 0
	var crease_seed := 0.35
	var playable := false
	var dog_ear := 22.0
	var subtle_seal := false
	var disabled_state := false
	var hovered := false
	var _hover_amount := 0.0
	var _shadow_layer: _ShadowLayer
	var _body_layer: _BodyLayer
	var _trim_layer: _TrimLayer
	var _body_material: ShaderMaterial

	func setup_layers(p_rarity: StringName, p_type_color: Color, p_seed: float, p_playable: bool, compact: bool) -> void:
		rarity_color = UiTheme.rarity_color(p_rarity)
		rarity_level = UiTheme.rarity_index(p_rarity)
		type_color = p_type_color
		crease_seed = p_seed
		playable = p_playable
		dog_ear = 15.0 if compact else 22.0
		mouse_filter = Control.MOUSE_FILTER_IGNORE

		_shadow_layer = _ShadowLayer.new()
		_shadow_layer.sheet = self
		_shadow_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_shadow_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_shadow_layer)

		_body_layer = _BodyLayer.new()
		_body_layer.sheet = self
		_body_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_body_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var base := Color("fdfaf3") if p_playable else Color("f7f2e7")
		_body_material = UiTheme.card_surface_material(rarity_level, crease_seed, type_color, base, rarity_color)
		_body_layer.material = _body_material
		add_child(_body_layer)

		_trim_layer = _TrimLayer.new()
		_trim_layer.sheet = self
		_trim_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_trim_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(_trim_layer)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			redraw_all()

	func set_hover_amount(value: float) -> void:
		_hover_amount = value
		if _body_material != null:
			_body_material.set_shader_parameter("hover", value)

	func set_visual_state(is_hovered: bool, is_disabled: bool) -> void:
		if hovered == is_hovered and disabled_state == is_disabled:
			return
		hovered = is_hovered
		disabled_state = is_disabled
		if _body_material != null:
			_body_material.set_shader_parameter("disabled_amt", 1.0 if is_disabled else 0.0)
		redraw_all()

	func redraw_all() -> void:
		if is_instance_valid(_shadow_layer):
			_shadow_layer.queue_redraw()
		if is_instance_valid(_body_layer):
			_body_layer.queue_redraw()
		if is_instance_valid(_trim_layer):
			_trim_layer.queue_redraw()

	func cut_size() -> float:
		return minf(dog_ear, minf(size.x, size.y) * 0.19)

	func polygon_points() -> PackedVector2Array:
		var w := size.x
		var h := size.y
		var cut := cut_size()
		# Asymmetric hand-trimmed sheet: small top-left chamfer, deep top-right dog-ear fold, wide bottom-left bevel.
		return PackedVector2Array([
			Vector2(4.0, 1.0),
			Vector2(w - cut, 0.0),
			Vector2(w, cut),
			Vector2(w - 1.0, h - 5.0),
			Vector2(w - 5.0, h - 1.0),
			Vector2(13.0, h),
			Vector2(0.0, h - 13.0),
			Vector2(1.0, 5.0),
		])

	class _ShadowLayer extends Control:
		var sheet: CardSheet
		func _draw() -> void:
			if sheet == null or size.x < 8.0 or size.y < 8.0:
				return
			var pts := sheet.polygon_points()
			var depth := 2 if sheet.hovered else 1
			var base_offset := Vector2(4.0, 8.0) if sheet.hovered else Vector2(2.5, 4.5)
			var base_alpha := 0.22 if sheet.hovered else 0.14
			if sheet.disabled_state:
				base_alpha = 0.08
			for layer in depth + 1:
				var shifted := PackedVector2Array()
				var step := base_offset + Vector2(layer * 1.5, layer * 2.2)
				for p in pts:
					shifted.append(p + step)
				draw_colored_polygon(shifted, Color(0.08, 0.12, 0.18, base_alpha / float(layer + 1)))

	class _BodyLayer extends Control:
		var sheet: CardSheet
		func _draw() -> void:
			if sheet == null or size.x < 8.0 or size.y < 8.0:
				return
			var pts := sheet.polygon_points()
			var colors := PackedColorArray()
			var uvs := PackedVector2Array()
			for p in pts:
				colors.append(Color.WHITE)
				uvs.append(Vector2(p.x / maxf(1.0, size.x), p.y / maxf(1.0, size.y)))
			draw_polygon(pts, colors, uvs)

	class _TrimLayer extends Control:
		var sheet: CardSheet
		func _draw() -> void:
			if sheet == null or size.x < 8.0 or size.y < 8.0:
				return
			var w := size.x
			var h := size.y
			var pts := sheet.polygon_points()
			var cut := sheet.cut_size()
			# Crisp diagonal crease catchlight + subtle shadow edge reinforcing shader fold.
			var p0 := Vector2(1.0, h * (0.24 + sheet.crease_seed * 0.24))
			var p1 := Vector2(w * (0.56 + fmod(sheet.crease_seed * 1.73, 1.0) * 0.34), h - 1.0)
			draw_line(p0, p1, Color(0.11, 0.14, 0.19, 0.075), 1.3, true)
			draw_line(p0 + Vector2(0, -1.3), p1 + Vector2(0, -1.3), Color(1.0, 1.0, 1.0, 0.42), 1.0, true)

			# Archival red margin rule & faint ledger baselines for policy-file materiality.
			draw_line(Vector2(9.5, 12.0), Vector2(9.5, h - 14.0), Color(0.78, 0.22, 0.24, 0.14), 1.0, true)
			if h >= 260.0:
				for py in [h * 0.42, h * 0.64]:
					draw_circle(Vector2(5.2, py), 2.1, Color(0.95, 0.93, 0.89, 0.85))
					draw_arc(Vector2(5.2, py), 2.1, 0.0, TAU, 14, Color(0.11, 0.14, 0.19, 0.22), 1.0, true)

			# Tilted official circular government seal watermark ("公章") in lower-right corner.
			var seal_r := 21.0 if h >= 260.0 else 14.0
			var seal_center := Vector2(w - 34.0 - sheet.crease_seed * 10.0, h - 34.0 - fmod(sheet.crease_seed * 3.1, 1.0) * 10.0)
			var seal_angle := (sheet.crease_seed - 0.5) * 0.6
			var seal_color := Color("c9363e", 0.15) if sheet.type_color != UiTheme.TYPE_INVESTMENT else Color(sheet.type_color.r, sheet.type_color.g, sheet.type_color.b, 0.14)
			if sheet.subtle_seal:
				seal_color.a = 0.05
			if sheet.disabled_state:
				seal_color.a *= 0.55
			draw_arc(seal_center, seal_r, 0.0, TAU, 36, seal_color, 1.5, true)
			draw_arc(seal_center, seal_r * 0.80, 0.0, TAU, 32, seal_color, 0.9, true)
			for i in 12:
				var a := seal_angle + float(i) * (TAU / 12.0)
				var tick_inner := seal_center + Vector2(cos(a), sin(a)) * (seal_r * 0.82)
				var tick_outer := seal_center + Vector2(cos(a), sin(a)) * (seal_r * 0.95)
				draw_line(tick_inner, tick_outer, seal_color, 1.0, true)
			var star := PackedVector2Array()
			for i in 10:
				var a := seal_angle - PI * 0.5 + float(i) * (PI / 5.0)
				var r := seal_r * (0.36 if i % 2 == 0 else 0.15)
				star.append(seal_center + Vector2(cos(a), sin(a)) * r)
			draw_colored_polygon(star, seal_color)

			# Top-right folded dog-ear flap and subtle cast shadow on the paper below.
			var flap_tip := Vector2(w - cut * 0.90, cut * 0.96)
			draw_colored_polygon(PackedVector2Array([
				flap_tip,
				Vector2(w, cut),
				Vector2(w - cut * 0.56, cut * 1.24),
			]), Color(0.10, 0.14, 0.20, 0.11))
			var flap_color := Color("ece4d2") if not sheet.disabled_state else Color("dcd9d2")
			draw_colored_polygon(PackedVector2Array([
				Vector2(w - cut, 0.0),
				Vector2(w, cut),
				flap_tip,
			]), flap_color)
			draw_polyline(PackedVector2Array([Vector2(w - cut, 0.0), flap_tip, Vector2(w, cut)]), Color(sheet.rarity_color.r, sheet.rarity_color.g, sheet.rarity_color.b, 0.52), 1.1, true)

			# Left-edge asymmetric bookmark pigment bar.
			var bar_color := sheet.type_color if not sheet.disabled_state else Color(sheet.type_color, 0.45)
			draw_colored_polygon(PackedVector2Array([
				Vector2(1.0, 14.0),
				Vector2(5.5, 16.0),
				Vector2(5.5, 52.0),
				Vector2(1.0, 56.0),
			]), bar_color)

			# Asymmetric rarity outline: heavier bottom & left edge, crisp fine top & right edge.
			var stroke := sheet.rarity_color if not sheet.disabled_state else sheet.rarity_color.lerp(Color("a3a3a3"), 0.55)
			if sheet.hovered and not sheet.disabled_state:
				stroke = stroke.lightened(0.14)
			var closed := pts.duplicate()
			closed.append(pts[0])
			draw_polyline(closed, stroke, 2.2 if sheet.hovered else 1.5, true)
			# Extra weight on bottom & left chamfer edges for tactile paper thickness.
			var thick := 3.2 if sheet.hovered else 2.4
			draw_line(pts[4], pts[5], stroke, thick, true)
			draw_line(pts[5], pts[6], stroke, thick, true)
			draw_line(pts[6], pts[7], stroke, thick, true)
			draw_line(pts[7], pts[0], stroke, thick, true)


static func style(button: CardButton, rarity: StringName, playable: bool = false) -> void:
	var styles := {}
	var border := UiTheme.rarity_color(rarity)
	for state in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		box.border_color = border
		box.set_border_width_all(0)
		box.content_margin_left = 10
		box.content_margin_right = 10
		box.content_margin_top = 8
		box.content_margin_bottom = 10
		styles[state] = box
	button.set_face_styles(styles)
	button.set_meta("playable_card", playable)


static func fill(button: Button, card: CardDef, labels: Dictionary, budget: String, political: String, options: Dictionary = {}) -> Control:
	var compact := bool(options.get("compact", false))
	var hand := bool(options.get("hand", false))
	var playable := bool(button.get_meta("playable_card", false))
	var face := Control.new()
	face.name = "CardFace"
	button.add_child(face)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := Panel.new()
	frame.name = "CardFrame"
	face.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.add_theme_stylebox_override("panel", button.get_theme_stylebox("normal"))

	var sheet := CardSheet.new()
	sheet.name = "CardSheet"
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var crease_seed := float(abs(hash(String(card.id))) % 1000) / 1000.0
	sheet.setup_layers(card.rarity, UiTheme.card_type_color(card.card_type), crease_seed, playable, compact)
	frame.add_child(sheet)

	var margin := MarginContainer.new()
	margin.name = "ContentMargin"
	face.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 13)
	margin.add_theme_constant_override("margin_right", 11)
	margin.add_theme_constant_override("margin_top", 7 if compact else 9)
	margin.add_theme_constant_override("margin_bottom", 6 if compact else 10)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 3 if compact else 5)
	margin.add_child(content)
	var automatic := bool(options.get("automatic", false))
	var duration := 0 if compact else _short_duration(card)
	content.add_child(_title_banner(card, 16 if hand or compact else 18, hand))
	var effects := _effects(card, labels, 32 if compact else 0, duration, bool(options.get("aid", false)), hand)
	var dense := effects.plain_text.count("\n") >= 2 or effects.plain_text.length() > 30
	sheet.subtle_seal = compact or dense
	if compact:
		var art := _art_window(card, 28)
		content.add_child(art)
		var tags := HBoxContainer.new()
		tags.size_flags_vertical = Control.SIZE_SHRINK_END
		tags.add_theme_constant_override("separation", 2)
		art.add_child(tags)
		if automatic:
			var auto_tag := _label("自动", UiTheme.BONE, 13)
			auto_tag.autowrap_mode = TextServer.AUTOWRAP_OFF
			auto_tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			auto_tag.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			auto_tag.add_theme_stylebox_override("normal", UiTheme.panel_style(UiTheme.BRASS_INK, Color.TRANSPARENT, 2, 0, 2))
			tags.add_child(auto_tag)
		if card.is_project:
			# Overlay the exposed edge of the picture without taking room from effects.
			var tag := _label("工程", UiTheme.TYPE_INVESTMENT, 14)
			tag.name = "ProjectTag"
			tag.autowrap_mode = TextServer.AUTOWRAP_OFF
			tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			tag.size_flags_vertical = Control.SIZE_SHRINK_END
			var paper := StyleBoxFlat.new()
			paper.bg_color = Color("f8f1e1")
			paper.set_content_margin_all(2)
			paper.corner_radius_top_right = 4
			tag.add_theme_stylebox_override("normal", paper)
			tags.add_child(tag)
		content.add_child(effects)
		# Give the printed rule as much space as it needs before expanding art.
		# The disclosure is an overlay, so it cannot increase the sheet height.
		var more := _label("… 悬停看完整规则", UiTheme.BRASS_INK, 13)
		more.name = "RuleOverflow"
		more.autowrap_mode = TextServer.AUTOWRAP_OFF
		more.hide()
		effects.add_child(more)
		effects.resized.connect(_fit_decree.bind(effects, art, more), CONNECT_DEFERRED)
	else:
		var aid := bool(options.get("aid", false))
		if not aid:
			content.add_child(_cost_strip(budget, political))
		if hand and dense:
			effects.add_theme_constant_override("line_separation", 0)
			effects.add_theme_font_size_override("normal_font_size", 15)
			effects.add_theme_font_size_override("bold_font_size", 14)
		var picture := _art_window(card, 50 if dense else 84)
		picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
		effects.size_flags_vertical = Control.SIZE_FILL
		content.add_child(picture)
		var type_row := HBoxContainer.new()
		if duration > 0:
			type_row.add_child(_duration_marks(duration, hand))
		var category := _category(card, labels, aid)
		category.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		type_row.add_child(category)
		content.add_child(type_row)
		content.add_child(effects)
		content.minimum_size_changed.connect(func() -> void:
			button.custom_minimum_size.x = maxf(HAND_MIN_WIDTH if hand else WIDTH, content.get_combined_minimum_size().x + 24)
			button.custom_minimum_size.y = maxf(HEIGHT, content.get_combined_minimum_size().y + 20)
		)
	UiTheme.ignore_mouse(face)
	if button is CardButton:
		button.attach_face(face)
	return face


static func _fit_decree(effects: ImpactText, art: Control, more: Label) -> void:
	if not is_instance_valid(effects) or not effects.is_inside_tree() or effects.size.x <= 0:
		return
	var height := effects.get_content_height()
	var available := effects.size.y + art.size.y
	var art_height := clampf(available - height - 1, 32, 98)
	if not is_equal_approx(art.custom_minimum_size.y, art_height):
		art.custom_minimum_size.y = art_height
		if not is_equal_approx(art.size.y, art_height):
			return
	var overflow := height > effects.size.y
	more.visible = overflow
	if not overflow:
		effects.visible_characters = -1
		return
	var boundary := effects.size.y - more.get_combined_minimum_size().y
	more.position.y = maxf(0, boundary)
	var visible_chars := 0
	for line in effects.get_line_count():
		if effects.get_line_offset(line) + effects.get_line_height(line) > boundary:
			break
		visible_chars = effects.get_line_range(line).y
	effects.visible_characters = visible_chars


static func _title_banner(card: CardDef, font_size: int, wrap: bool) -> Control:
	var type_color := UiTheme.card_type_color(card.card_type)
	var block := VBoxContainer.new()
	block.name = "TitleBand"
	block.add_theme_constant_override("separation", 3)
	var inset := MarginContainer.new()
	# Leave right room so the title never crowds the top-right dog-ear fold.
	inset.add_theme_constant_override("margin_right", 12 if wrap else 16)
	inset.add_theme_constant_override("margin_left", 2)
	block.add_child(inset)
	var title := _label(card.display_name, type_color, font_size, false)
	title.name = "CardName"
	title.add_theme_font_override("font", UiTheme.card_title_font())
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	if wrap:
		# A wrapping Label with ellipsis has no intrinsic minimum height in Godot.
		title.custom_minimum_size.y = 22
		if card.display_name.length() >= 7:
			title.add_theme_font_size_override("font_size", 15)
	else:
		title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	inset.add_child(title)
	# Classic official "红头文件" asymmetric double rule beneath the serif headline.
	var rules := VBoxContainer.new()
	rules.add_theme_constant_override("separation", 2)
	for spec in [[108.0, 2.0, 0.80, 0.30], [84.0, 1.0, 0.48, 0.18]]:
		var line_row := HBoxContainer.new()
		line_row.add_theme_constant_override("separation", 0)
		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(spec[0] * (0.80 if wrap else 1.0), spec[1])
		bar.color = Color(type_color.r, type_color.g, type_color.b, spec[2])
		line_row.add_child(bar)
		var tail := UiTheme.hairline(false, Color(type_color.r, type_color.g, type_color.b, spec[3]))
		tail.custom_minimum_size = Vector2(0.0, spec[1])
		tail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line_row.add_child(tail)
		rules.add_child(line_row)
	block.add_child(rules)
	return block


static func _cost_strip(budget: String, political: String) -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	var badge := PanelContainer.new()
	badge.name = "CostSeal"
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.93, 0.90, 0.83, 0.65)
	style.border_color = Color(UiTheme.BRASS.r, UiTheme.BRASS.g, UiTheme.BRASS.b, 0.55)
	style.border_width_left = 2
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_right = 3
	style.corner_radius_bottom_left = 5
	style.content_margin_left = 8
	style.content_margin_right = 10
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	badge.add_theme_stylebox_override("panel", style)
	var costs := HBoxContainer.new()
	costs.name = "Costs"
	costs.alignment = BoxContainer.ALIGNMENT_BEGIN
	costs.add_theme_constant_override("separation", 10)
	for item in [[&"budget", budget], [&"political", political]]:
		var amount := ResourceAmount.create(item[0], item[1], UiTheme.TEXT, true)
		costs.add_child(amount)
		amount.visible = item[1] != "0"
	if budget == "0" and political == "0":
		var free_label := _label("免费", UiTheme.TEXT, 15)
		free_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		costs.add_child(free_label)
	badge.add_child(costs)
	row.add_child(badge)
	return row


static func _art_window(card: CardDef, height: float) -> Control:
	var window := PanelContainer.new()
	window.name = "ArtWindow"
	var style := StyleBoxFlat.new()
	style.bg_color = Color("192431")
	style.border_color = Color("2b394a")
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.corner_radius_top_left = 2
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_right = 2
	style.corner_radius_bottom_left = 6
	style.set_content_margin_all(2)
	window.add_theme_stylebox_override("panel", style)
	window.add_child(ArtAssets.card_picture(card.art_id if card.art_id != &"" else card.id, height))
	return window


static func _category(card: CardDef, labels: Dictionary, aid: bool) -> Label:
	var text := "外援" if aid else TextFormatter.card_type_name(labels, card.card_type)
	if card.is_project:
		text += " · 工程"
	if card.once_per_run:
		text += " · 一次性"
	var strip := _label(text, UiTheme.TEXT, 14, false)
	strip.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	strip.name = "Category"
	return strip


static func _short_duration(card: CardDef) -> int:
	if card.effects.size() != 1 or card.once_per_run:
		return 0
	var effect: Effect = card.effects[0]
	if effect.kind != Effect.Kind.APPLY_MODIFIER or effect.condition != null or effect.params.get("scope", "indicator") in ["special", "fiscal"]:
		return 0
	var count := int(effect.params.get("duration", 0))
	return count if count in range(1, 7) else 0


static func _duration_marks(count: int, narrow: bool) -> Control:
	if narrow:
		var caption := _label("%d回合" % count, UiTheme.BRASS_INK, 14)
		caption.autowrap_mode = TextServer.AUTOWRAP_OFF
		return caption
	var row := HBoxContainer.new()
	var unit := _label("回合", UiTheme.TEXT, 14)
	unit.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(unit)
	var marks := Control.new()
	marks.custom_minimum_size = Vector2(count * 10, 16)
	marks.draw.connect(func() -> void:
		for index in count:
			marks.draw_circle(Vector2(5 + index * 10, marks.size.y / 2), 3.5, UiTheme.BRASS_INK, true, -1, true)
	)
	row.add_child(marks)
	return row


static func _effects(card: CardDef, labels: Dictionary, minimum_height: float, duration: int, aid: bool, hand: bool = false) -> ImpactText:
	var text := card.face_text.strip_edges()
	if text.is_empty():
		text = TextFormatter.card_face_effects_text(labels, card.effects, duration > 0, card.card_type)
		if hand:
			# Keep a duration with its unit on narrow proposals, even with
			# mixed Latin digits and Chinese text. Never rewrite authored prose.
			var lines := text.split("\n")
			for i in lines.size():
				if "潜在增长" in lines[i] and lines[i].ends_with("回合") and "·" in lines[i]:
					lines[i] = lines[i].replace("·", "\n持续")
			text = "\n".join(lines)
	if aid:
		text = "每份：" + text
	var effects := ImpactText.create(text, UiTheme.TEXT, 16)
	effects.add_theme_font_size_override("bold_font_size", 15)
	effects.add_theme_constant_override("line_separation", 1 if minimum_height > 0 else 2)
	effects.name = "Effects"
	effects.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if minimum_height > 0:
		effects.add_theme_font_size_override("normal_font_size", 15)
		effects.add_theme_font_size_override("bold_font_size", 14)
		effects.add_theme_constant_override("line_separation", -1)
		effects.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
		effects.fit_content = false
		effects.clip_contents = true
		effects.custom_minimum_size.y = minimum_height
	return effects


static func aid_card(aid: AidDef, count: int = -1) -> CardDef:
	var card := CardDef.new()
	card.id = aid.id
	card.description = aid.description
	var quantity := aid.uses if count < 0 else count
	card.display_name = aid.display_name + (" ×%d" % quantity if aid.uses > 1 else "")
	card.card_type = &"investment"
	card.rarity = &"common"
	card.effects = aid.effects
	return card


static func _label(text: String, color: Color, font_size: int, centered: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
	return label
