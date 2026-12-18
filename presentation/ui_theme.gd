class_name UiTheme
extends RefCounted
## Sunlit Editorial Atelier: unified living paper canvas, frameless zones, vivid pigments.

# Material palette
const DESK := Color("eae3d5")
const CHARCOAL := Color("1b2430")
const STAGE_TRAY := Color(0.95, 0.93, 0.89, 0.0)
const STAGE_TRAY_BORDER := Color(0.79, 0.50, 0.07, 0.25)
const PARCHMENT := Color("faf6ee")
const PARCHMENT_SHADE := Color("eee6d6")
const INK := Color("1b2430")
const BONE := Color("fffdf8")
const BRASS := Color("c97f12")
const BRASS_INK := Color("8c5408")
const CRIMSON := Color("af3234")
const VERDIGRIS := Color("08694f")
const PRUSSIAN := Color("1e66c8")

# Readable HUD tones harmonized for the sunlit light-to-mid canvas
const MUTED_LIGHT := Color("5c6878")
const POSITIVE_BRIGHT := Color("128765")
const NEGATIVE_BRIGHT := Color("d13b3b")
const WARNING_BRIGHT := Color("b86b0e")

# Names the rest of the code base already uses
const BG_TOP := Color("f5efe4")
const BG_BOTTOM := Color("dce5e8")
const TEXT := INK
const MUTED := Color("485568")
const ACCENT := PRUSSIAN
const ACCENT_DARK := Color("184b96")
const POSITIVE := VERDIGRIS
const NEGATIVE := CRIMSON
const WARNING := BRASS_INK
const PANEL_BG := PARCHMENT
const PANEL_BORDER := Color(0.11, 0.14, 0.19, 0.14)
const CARD_BORDER := BRASS
const EVENT_BG := Color("fff4e4")
const EVENT_BORDER := Color("c9363e")
const EVENT_ACCENT := Color("b82534")

const TYPE_INVESTMENT := Color("174e9c")
const TYPE_POLICY := Color("086856")
const TYPE_REFORM := Color("b8255a")

const TYPE_COLORS := {
	"investment": TYPE_INVESTMENT,
	"policy": TYPE_POLICY,
	"reform": TYPE_REFORM,
}

# Pass the shader uniform through a signal so live materials update immediately.
# Freed cards disconnect automatically, without keeping their textures alive.
class MotionSettings extends RefCounted:
	signal changed(parameter: StringName, enabled: bool)


static var _motion := MotionSettings.new()
static var reduced_motion := false:
	set(value):
		if reduced_motion == value:
			return
		reduced_motion = value
		_motion.changed.emit(&"reduced_motion", value)


static func _paper_material(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter(&"reduced_motion", reduced_motion)
	_motion.changed.connect(mat.set_shader_parameter)
	return mat


static var _ledger_font: Font
static var _ui_medium_font: Font
static var _card_title_font: Font
static var _display_font: Font
static var _brand_font: Font
static var _textures := {}
static var _canvas_shader: Shader
static var _card_shader: Shader
static var _button_sheen_shader: Shader

const PATCH_MARGINS := {
	"brass": 26,
}


static func texture_of(texture_name: String) -> Texture2D:
	if not _textures.has(texture_name):
		_textures[texture_name] = ArtAssets.texture("res://assets/ui/%s.webp" % texture_name)
	return _textures[texture_name]


static func _get_canvas_shader() -> Shader:
	if _canvas_shader == null:
		_canvas_shader = Shader.new()
		_canvas_shader.code = """
shader_type canvas_item;

uniform bool reduced_motion = false;
uniform sampler2D paper_tex : repeat_enable, filter_linear_mipmap;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 uv = UV;
	float time = reduced_motion ? 0.0 : TIME;
	// Sunlit diagonal atmospheric wash: pearl ivory top-left -> champagne center -> misty slate-celadon bottom-right.
	vec3 top_left = vec3(0.968, 0.946, 0.904);
	vec3 mid_tone = vec3(0.928, 0.904, 0.858);
	vec3 bot_right = vec3(0.846, 0.884, 0.898);
	float diag = clamp(uv.x * 0.56 + uv.y * 0.44, 0.0, 1.0);
	vec3 col = mix(top_left, mid_tone, smoothstep(0.0, 0.58, diag));
	col = mix(col, bot_right, smoothstep(0.45, 1.0, diag));

	// Subtle living warm breath upper-left & cool depth lower-right.
	float breath = 0.5 + 0.5 * sin(time * 0.25);
	float warm_glow = exp(-length((uv - vec2(0.24, 0.18)) * vec2(1.1, 1.5)) * 2.1);
	col += vec3(0.032, 0.024, 0.010) * warm_glow * (0.85 + 0.15 * breath);

	// Cotton paper grain modulation (neutral centered so it enriches texture without yellowing).
	vec3 paper = texture(paper_tex, uv * vec2(2.4, 1.5)).rgb;
	col *= mix(vec3(1.0), paper / vec3(0.89, 0.85, 0.77), 0.16);

	// Slow drifting diagonal sunlit window rays.
	float beam_coord = uv.x * 0.78 - uv.y * 0.55;
	float ray_a = exp(-pow((beam_coord - 0.16 - 0.045 * sin(time * 0.22)) / 0.17, 2.0));
	float ray_b = exp(-pow((beam_coord + 0.24 - 0.035 * cos(time * 0.17)) / 0.12, 2.0));
	col += vec3(0.046, 0.040, 0.026) * (ray_a * 0.85 + ray_b * 0.55);

	// Drifting soft light motes across the sunlit table.
	vec2 mote_uv = uv * vec2(8.5, 5.0) + vec2(time * 0.025, -time * 0.038);
	vec2 cell = floor(mote_uv);
	vec2 f = fract(mote_uv) - 0.5;
	float h = hash21(cell);
	if (!reduced_motion && h > 0.72) {
		vec2 offset = vec2(hash21(cell + 13.7), hash21(cell + 71.3)) - 0.5;
		float d = length(f - offset * 0.48);
		float twinkle = 0.55 + 0.45 * sin(time * (0.7 + h) + h * 12.0);
		col += vec3(0.030, 0.028, 0.018) * smoothstep(0.18, 0.02, d) * twinkle;
	}

	// Whisper-soft outer edge vignette so edges frame naturally without hard borders.
	float edge = length((uv - 0.5) * vec2(1.05, 1.12));
	col -= vec3(0.038, 0.032, 0.024) * smoothstep(0.46, 0.92, edge);

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
"""
	return _canvas_shader


static func _get_card_shader() -> Shader:
	if _card_shader == null:
		_card_shader = Shader.new()
		_card_shader.code = """
shader_type canvas_item;

uniform bool reduced_motion = false;
uniform sampler2D paper_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 base_tint : source_color = vec4(0.992, 0.978, 0.946, 1.0);
uniform vec4 accent_tint : source_color = vec4(0.12, 0.40, 0.78, 1.0);
uniform vec4 rarity_tint : source_color = vec4(0.45, 0.45, 0.45, 1.0);
uniform float crease_seed = 0.35;
uniform float rarity_level = 0.0;
uniform float hover = 0.0;
uniform float disabled_amt = 0.0;

void fragment() {
	vec2 uv = UV;
	// Subtle organic cotton paper texture unique per card seed.
	vec3 paper = texture(paper_tex, uv * vec2(1.1, 1.5) + vec2(crease_seed * 0.47, crease_seed * 0.31)).rgb;
	vec3 col = base_tint.rgb * mix(vec3(1.0), paper / vec3(0.90, 0.86, 0.78), 0.24);

	// Asymmetric upper-left watercolor pigment wash + soft warm lower-right tone.
	float wash = exp(-length((uv - vec2(0.16, 0.11)) * vec2(0.95, 1.25)) * 2.2);
	col = mix(col, accent_tint.rgb, wash * (0.095 + hover * 0.045));
	float corner_warmth = smoothstep(0.35, 1.2, uv.x * 0.65 + uv.y * 0.65);
	col = mix(col, col * vec3(0.975, 0.962, 0.942), corner_warmth * 0.45);

	// Asymmetric diagonal fold crease (off-center by design).
	vec2 p0 = vec2(0.0, 0.24 + crease_seed * 0.24);
	vec2 p1 = vec2(0.56 + fract(crease_seed * 1.73) * 0.34, 1.0);
	vec2 dir = normalize(p1 - p0);
	vec2 nrm = vec2(-dir.y, dir.x);
	float dist = dot(uv - p0, nrm);

	// Distinct paper plane tilt across the fold + crisp groove highlight/shadow.
	float side = smoothstep(-0.008, 0.008, dist);
	col += mix(0.022, -0.028, side);
	float groove = exp(-pow(dist / 0.009, 2.0));
	float ridge = exp(-pow((dist + 0.011) / 0.010, 2.0));
	col -= vec3(0.068, 0.062, 0.056) * groove;
	col += vec3(0.044, 0.042, 0.036) * ridge * (1.0 + hover * 0.8);

	// Secondary subtle cross-hairline crease near bottom-left for tactile realism.
	float d2 = dot(uv - vec2(0.0, 0.72), normalize(vec2(0.45, 0.28)));
	col -= vec3(0.024) * exp(-pow(d2 / 0.007, 2.0)) * smoothstep(0.55, 0.0, uv.x);

	// Living gloss sweep on hover across the angled surface.
	if (!reduced_motion && hover > 0.0) {
		float hover_band = exp(-pow(((uv.x * 0.7 + uv.y * 0.45) - (0.38 + 0.22 * sin(TIME * 2.2))) / 0.24, 2.0));
		col += vec3(0.065, 0.062, 0.054) * hover * hover_band;
	}

	// Alive rarity shimmer for Rare (1), Legendary (2), Special (3).
	if (rarity_level >= 0.5) {
		if (!reduced_motion) {
			float band_pos = fract(TIME * 0.095 + crease_seed * 0.7) * 2.2 - 0.5;
			float foil = exp(-pow(((uv.x * 0.8 + uv.y * 0.45) - band_pos) / 0.14, 2.0));
			float strength = 0.045 + rarity_level * 0.025 + hover * 0.05;
			col += mix(rarity_tint.rgb, vec3(1.0, 0.96, 0.86), 0.45) * foil * strength;
		}
		float edge_rim = smoothstep(0.38, 0.56, max(abs(uv.x - 0.5), abs(uv.y - 0.5)));
		col = mix(col, rarity_tint.rgb, edge_rim * (0.04 + rarity_level * 0.02));
	}

	// Unplayable / disabled soft wash without harsh flat grey.
	if (disabled_amt > 0.01) {
		float lum = dot(col, vec3(0.299, 0.587, 0.114));
		vec3 muted = mix(col, vec3(lum * 0.94, lum * 0.94, lum * 0.96), 0.55);
		col = mix(col, muted, disabled_amt);
	}

	COLOR = vec4(clamp(col, 0.0, 1.0), COLOR.a);
}
"""
	return _card_shader


static func _get_button_sheen_shader() -> Shader:
	if _button_sheen_shader == null:
		_button_sheen_shader = Shader.new()
		_button_sheen_shader.code = """
shader_type canvas_item;
uniform bool reduced_motion = false;

void fragment() {
	vec4 tex = COLOR;
	float t = reduced_motion ? 1.0 : fract(TIME * 0.22);
	float diag = UV.x * 0.75 + UV.y * 0.35;
	float center = mix(-0.35, 1.45, smoothstep(0.0, 0.42, t));
	float band = exp(-pow((diag - center) / 0.10, 2.0)) * step(t, 0.45);
	tex.rgb += vec3(0.085, 0.07, 0.035) * band * tex.a * smoothstep(0.35, 0.8, tex.r);
	COLOR = tex;
}
"""
	return _button_sheen_shader


static func add_living_backdrop(host: Control) -> ColorRect:
	var backdrop_rect := ColorRect.new()
	backdrop_rect.name = "LivingBackdrop"
	backdrop_rect.color = Color.WHITE
	backdrop_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mat := _paper_material(_get_canvas_shader())
	var paper := texture_of("paper")
	if paper != null:
		mat.set_shader_parameter("paper_tex", paper)
	backdrop_rect.material = mat
	host.add_child(backdrop_rect)
	host.move_child(backdrop_rect, 0)
	return backdrop_rect


static func card_surface_material(rarity_level: int, crease_seed: float, accent: Color, base: Color = Color("fdfaf3"), rarity_tint: Color = Color("737373")) -> ShaderMaterial:
	var mat := _paper_material(_get_card_shader())
	var paper := texture_of("paper")
	if paper != null:
		mat.set_shader_parameter("paper_tex", paper)
	mat.set_shader_parameter("base_tint", base)
	mat.set_shader_parameter("accent_tint", accent)
	mat.set_shader_parameter("rarity_tint", rarity_tint)
	mat.set_shader_parameter("crease_seed", crease_seed)
	mat.set_shader_parameter("rarity_level", float(rarity_level))
	mat.set_shader_parameter("hover", 0.0)
	mat.set_shader_parameter("disabled_amt", 0.0)
	return mat


static func button_sheen_material() -> ShaderMaterial:
	return _paper_material(_get_button_sheen_shader())


static func hairline(vertical: bool = false, color: Color = Color(0.11, 0.14, 0.19, 0.18)) -> TextureRect:
	var grad := Gradient.new()
	var transparent := Color(color.r, color.g, color.b, 0.0)
	grad.colors = PackedColorArray([transparent, color, color, transparent])
	grad.offsets = PackedFloat32Array([0.0, 0.14, 0.86, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_LINEAR
	tex.fill_from = Vector2(0.5, 0.0) if vertical else Vector2(0.0, 0.5)
	tex.fill_to = Vector2(0.5, 1.0) if vertical else Vector2(1.0, 0.5)
	tex.width = 4 if vertical else 128
	tex.height = 128 if vertical else 4
	var line := TextureRect.new()
	line.texture = tex
	line.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	line.stretch_mode = TextureRect.STRETCH_SCALE
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if vertical:
		line.custom_minimum_size = Vector2(1, 24)
		line.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		line.custom_minimum_size = Vector2(24, 1)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return line


static func soft_wash(color_start: Color, color_end: Color, horizontal: bool = false) -> TextureRect:
	var grad := Gradient.new()
	grad.colors = PackedColorArray([color_start, color_end])
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_LINEAR
	tex.fill_from = Vector2(0.0, 0.5) if horizontal else Vector2(0.5, 0.0)
	tex.fill_to = Vector2(1.0, 0.5) if horizontal else Vector2(0.5, 1.0)
	tex.width = 64
	tex.height = 64
	var wash := TextureRect.new()
	wash.texture = tex
	wash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wash.stretch_mode = TextureRect.STRETCH_SCALE
	wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return wash


static func asymmetric_section_header(title: String, accent: Color = BRASS) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tick := Panel.new()
	tick.custom_minimum_size = Vector2(4, 15)
	tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tick_style := StyleBoxFlat.new()
	tick_style.bg_color = accent
	tick_style.corner_radius_top_left = 1
	tick_style.corner_radius_top_right = 3
	tick_style.corner_radius_bottom_right = 1
	tick_style.corner_radius_bottom_left = 3
	tick.add_theme_stylebox_override("panel", tick_style)
	tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(tick)
	var label := Label.new()
	label.text = title
	label.add_theme_font_override("font", NarrativeText.FONT)
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", INK)
	row.add_child(label)
	var rule := hairline(false, Color(accent.r, accent.g, accent.b, 0.28))
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(rule)
	return {"row": row, "title": label}


static func asymmetric_panel_style(bg: Color, border: Color, border_width: int = 1, margin: int = 12, shadow: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.border_width_left = maxi(border_width, 1 if border_width > 0 else 0) + (1 if border_width > 0 else 0)
	style.border_width_bottom = maxi(border_width, 1 if border_width > 0 else 0) + (1 if border_width > 0 else 0)
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 16
	style.corner_radius_bottom_right = 5
	style.corner_radius_bottom_left = 12
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin
	style.content_margin_bottom = margin
	if shadow > 0:
		style.shadow_color = Color(0.11, 0.14, 0.19, 0.16)
		style.shadow_size = shadow
		style.shadow_offset = Vector2(2, 4)
	return style


static func backdrop(host: Control, texture_name: String, tint: Color = Color.WHITE, inset: float = 0.0) -> Control:
	var texture := texture_of(texture_name)
	if texture == null:
		return null
	var patch := int(PATCH_MARGINS.get(texture_name, 0))
	var rect: Control
	if patch > 0:
		var nine := NinePatchRect.new()
		nine.texture = texture
		nine.patch_margin_left = patch
		nine.patch_margin_right = patch
		nine.patch_margin_top = patch
		nine.patch_margin_bottom = patch
		rect = nine
	else:
		var plain := TextureRect.new()
		plain.texture = texture
		plain.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		plain.stretch_mode = TextureRect.STRETCH_SCALE
		rect = plain
	rect.name = "Backdrop"
	rect.modulate = tint
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.offset_left = inset
	rect.offset_top = inset
	rect.offset_right = -inset
	rect.offset_bottom = -inset
	host.add_child(rect)
	host.move_child(rect, 0)
	return rect


static func texture_style(texture_name: String, pad_x: int, pad_y: int, tint: Color = Color.WHITE) -> StyleBox:
	var texture := texture_of(texture_name)
	if texture == null:
		return null
	var style := StyleBoxTexture.new()
	style.texture = texture
	var patch := int(PATCH_MARGINS.get(texture_name, 0))
	style.texture_margin_left = patch
	style.texture_margin_right = patch
	style.texture_margin_top = patch
	style.texture_margin_bottom = patch
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	style.modulate_color = tint
	return style


class Sheet extends Control:
	var texture: Texture2D
	var base := Color("fcf8f0")
	var outline := Color(0.11, 0.14, 0.19, 0.34)
	var accent := Color("c97f12")
	var dog_ear := 24.0
	var wobble := 2.5
	var shadow := true
	var hovered := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _cut() -> float:
		return minf(dog_ear, minf(size.x, size.y) * 0.22)

	func _points() -> PackedVector2Array:
		var w := size.x
		var h := size.y
		var cut := _cut()
		return PackedVector2Array([
			Vector2(wobble * 1.4, wobble * 0.5),
			Vector2(w - cut, 0),
			Vector2(w, cut),
			Vector2(w - wobble * 0.4, h * 0.58),
			Vector2(w - wobble * 1.2, h - wobble * 1.6),
			Vector2(w * 0.44, h - wobble * 0.3),
			Vector2(14.0, h),
			Vector2(0, h - 12.0),
			Vector2(wobble * 0.6, h * 0.36),
		])

	func _draw() -> void:
		var pts := _points()
		if pts.size() < 3 or size.x < 8.0 or size.y < 8.0:
			return
		if shadow:
			var shifted := PackedVector2Array()
			var offset := Vector2(4, 7) if hovered else Vector2(2, 4)
			for point in pts:
				shifted.append(point + offset)
			draw_colored_polygon(shifted, Color(0.10, 0.14, 0.20, 0.18 if hovered else 0.12))
		if texture != null:
			var colors := PackedColorArray()
			var uvs := PackedVector2Array()
			for point in pts:
				colors.append(base)
				uvs.append(point / size)
			draw_polygon(pts, colors, uvs, texture)
		else:
			draw_colored_polygon(pts, base)
		# Subtle off-center diagonal fold crease across the sheet.
		draw_line(Vector2(2, size.y * 0.32), Vector2(size.x * 0.66, size.y - 2), Color(0.11, 0.14, 0.19, 0.08), 1.4, true)
		draw_line(Vector2(2, size.y * 0.32 - 1.4), Vector2(size.x * 0.66, size.y - 3.4), Color(1.0, 1.0, 1.0, 0.45), 1.0, true)
		# Top-right folded corner flap + soft flap shadow.
		var cut := _cut()
		var flap := PackedVector2Array([
			Vector2(size.x - cut, 0),
			Vector2(size.x, cut),
			Vector2(size.x - cut * 0.92, cut * 1.04),
		])
		draw_colored_polygon(PackedVector2Array([
			Vector2(size.x - cut * 0.92, cut * 1.04),
			Vector2(size.x, cut),
			Vector2(size.x - cut * 0.65, cut * 1.32),
		]), Color(0.11, 0.14, 0.19, 0.10))
		draw_colored_polygon(flap, base.darkened(0.10))
		var closed := pts.duplicate()
		closed.append(pts[0])
		draw_polyline(closed, accent if hovered else outline, 2.0 if hovered else 1.2, true)


static func sheet(host: Control, texture_name: String, dog_ear: float = 24.0, accent: Color = BRASS, outline: Color = Color(0.11, 0.14, 0.19, 0.34)) -> Sheet:
	var paper := Sheet.new()
	paper.name = "Sheet"
	paper.texture = texture_of(texture_name)
	paper.accent = accent
	paper.outline = outline
	paper.dog_ear = dog_ear
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(paper)
	host.move_child(paper, 0)
	return paper


static func empty_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	style.border_color = Color(0.0, 0.0, 0.0, 0.0)
	style.set_border_width_all(0)
	style.set_corner_radius_all(0)
	style.shadow_size = 0
	return style


static func inner_rule(host: Control, inset: float = 4.0, color: Color = Color(0.08, 0.08, 0.08, 0.22)) -> Panel:
	var rule := Panel.new()
	rule.name = "InnerRule"
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	style.border_color = color
	style.set_border_width_all(1)
	rule.add_theme_stylebox_override("panel", style)
	rule.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rule.offset_left = inset
	rule.offset_top = inset
	rule.offset_right = -inset
	rule.offset_bottom = -inset
	host.add_child(rule)
	host.move_child(rule, 1 if host.get_child_count() > 1 else 0)
	return rule


static func card_type_color(type_id: StringName) -> Color:
	return TYPE_COLORS.get(String(type_id), TYPE_INVESTMENT)


static func rarity_color(rarity: StringName) -> Color:
	return {&"common": Color("737373"), &"rare": Color("2563b8"), &"legendary": Color("b58112"), &"special": Color("d9363e")}.get(rarity, Color("737373"))


static func rarity_index(rarity: StringName) -> int:
	match rarity:
		&"rare":
			return 1
		&"legendary":
			return 2
		&"special":
			return 3
	return 0


static func ledger_font() -> Font:
	if _ledger_font == null:
		var sans := load("res://assets/fonts/SourceHanSansCN-Regular.otf") as FontFile
		var font := FontVariation.new()
		font.base_font = sans
		font.fallbacks = [NarrativeText.FONT]
		_ledger_font = font
	return _ledger_font


static func ui_medium_font() -> Font:
	if _ui_medium_font == null:
		var medium := load("res://assets/fonts/SourceHanSansCN-Medium.otf") as FontFile
		var font := FontVariation.new()
		font.base_font = medium
		font.fallbacks = [ledger_font()]
		_ui_medium_font = font
	return _ui_medium_font


static func card_title_font() -> Font:
	if _card_title_font == null:
		var semibold := load("res://assets/fonts/SourceHanSerifCN-SemiBold.otf") as FontFile
		var font := FontVariation.new()
		font.base_font = semibold
		font.fallbacks = [NarrativeText.FONT, ledger_font()]
		_card_title_font = font
	return _card_title_font


static func display_font() -> Font:
	if _display_font == null:
		var mincho := load("res://assets/fonts/HuiwenMincho.ttf") as FontFile
		var font := FontVariation.new()
		font.base_font = mincho
		font.fallbacks = [card_title_font(), ledger_font()]
		_display_font = font
	return _display_font


static func brand_font() -> Font:
	if _brand_font == null:
		var cinzel := load("res://assets/fonts/Cinzel.ttf") as FontFile
		var font := FontVariation.new()
		font.base_font = cinzel
		font.variation_opentype = {&"wght": 700.0}
		font.spacing_glyph = 2
		font.fallbacks = [display_font()]
		_brand_font = font
	return _brand_font


static func modifier_color(index: int) -> Color:
	const HUES := [0.58, 0.48, 0.63, 0.53, 0.68, 0.44, 0.61]
	return Color.from_hsv(HUES[index % HUES.size()], 0.58, 0.56)


static func style_modifier_badge(badge: Button, index: int) -> void:
	var color := modifier_color(index)
	for state in ["normal", "hover", "pressed", "focus"]:
		var background := Color(1.0, 0.99, 0.96, 0.44 if state == "normal" else 0.86)
		var border := Color(color.r, color.g, color.b, 0.34 if state == "normal" else 0.68)
		var style := asymmetric_panel_style(background, border, 1, 4, 0)
		style.content_margin_left = 5
		style.content_margin_right = 5
		style.content_margin_top = 4
		style.content_margin_bottom = 4
		badge.add_theme_stylebox_override(state, style)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		badge.add_theme_color_override(state, color)


static func style_recent_modifier_badge(badge: Button, current_turn: bool) -> void:
	var border := VERDIGRIS if current_turn else BRASS
	var background := Color(0.86, 0.99, 0.91, 0.88) if current_turn else Color(1.0, 0.95, 0.80, 0.88)
	for state in ["normal", "hover", "pressed", "focus"]:
		var style := asymmetric_panel_style(background if state == "normal" else background.darkened(0.04), border, 2, 4, 0)
		style.border_width_left = 2
		badge.add_theme_stylebox_override(state, style)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		badge.add_theme_color_override(state, border.darkened(0.25))


static func _style_scrollbars(theme: Theme) -> void:
	var blank := ImageTexture.create_from_image(Image.create_empty(1, 1, false, Image.FORMAT_RGBA8))
	for kind in [&"VScrollBar", &"HScrollBar"]:
		for icon in ["decrement", "increment"]:
			for suffix in ["", "_highlight", "_pressed"]:
				theme.set_icon(icon + suffix, kind, blank)
		var shades := {"scroll": 0.09, "scroll_focus": 0.16, "grabber": 0.55, "grabber_highlight": 0.78, "grabber_pressed": 1.0}
		for key: String in shades:
			var bar := StyleBoxFlat.new()
			bar.bg_color = Color(BRASS_INK, shades[key])
			bar.set_corner_radius_all(2)
			var length := 11 if key.begins_with("grabber") else 0
			bar.content_margin_left = 2 if kind == &"VScrollBar" else length
			bar.content_margin_right = bar.content_margin_left
			bar.content_margin_top = 2 if kind == &"HScrollBar" else length
			bar.content_margin_bottom = bar.content_margin_top
			theme.set_stylebox(key, kind, bar)


static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font = ledger_font()
	theme.default_font_size = 16
	_style_scrollbars(theme)

	theme.set_stylebox("panel", "PanelContainer", asymmetric_panel_style(Color(0.99, 0.97, 0.94, 0.94), PANEL_BORDER, 1, 12, 10))
	theme.set_stylebox("panel", "Panel", asymmetric_panel_style(Color(0.99, 0.97, 0.94, 0.94), PANEL_BORDER, 1, 12, 10))
	theme.set_type_variation("EventPanel", "PanelContainer")
	theme.set_stylebox("panel", "EventPanel", asymmetric_panel_style(EVENT_BG, EVENT_BORDER, 2, 16, 14))
	theme.set_type_variation("EventChoice", "Button")
	theme.set_stylebox("normal", "EventChoice", asymmetric_panel_style(Color(1.0, 0.99, 0.96, 0.88), Color("dfb982"), 1, 12, 2))
	theme.set_stylebox("hover", "EventChoice", asymmetric_panel_style(Color("fff1d8"), EVENT_BORDER, 1, 12, 4))
	theme.set_stylebox("pressed", "EventChoice", asymmetric_panel_style(Color("fde4ba"), EVENT_ACCENT, 2, 12, 0))
	theme.set_stylebox("focus", "EventChoice", asymmetric_panel_style(Color(1.0, 0.96, 0.90, 0.5), EVENT_BORDER, 2, 12, 0))
	theme.set_stylebox("disabled", "EventChoice", asymmetric_panel_style(Color(0.91, 0.89, 0.85, 0.72), Color(0.75, 0.72, 0.67, 0.5), 1, 12, 0))
	theme.set_color("font_color", "EventChoice", INK)
	theme.set_color("font_hover_color", "EventChoice", EVENT_ACCENT)
	theme.set_color("font_pressed_color", "EventChoice", EVENT_ACCENT)
	theme.set_color("font_focus_color", "EventChoice", EVENT_ACCENT)
	theme.set_color("font_disabled_color", "EventChoice", MUTED)

	theme.set_color("font_color", "Label", INK)
	theme.set_color("default_color", "RichTextLabel", INK)
	theme.set_constant("line_separation", "RichTextLabel", 3)
	theme.set_color("color", "HSeparator", Color(0.11, 0.14, 0.19, 0.14))

	var btn_norm := asymmetric_panel_style(Color(1.0, 0.99, 0.96, 0.68), Color(0.11, 0.14, 0.19, 0.22), 1, 8, 2)
	btn_norm.content_margin_left = 14
	btn_norm.content_margin_right = 14
	btn_norm.content_margin_top = 7
	btn_norm.content_margin_bottom = 7
	var btn_hover := asymmetric_panel_style(Color(1.0, 1.0, 1.0, 0.94), PRUSSIAN, 1, 8, 4)
	btn_hover.content_margin_left = 14
	btn_hover.content_margin_right = 14
	btn_hover.content_margin_top = 7
	btn_hover.content_margin_bottom = 7
	var btn_press := asymmetric_panel_style(Color("e6effd"), ACCENT_DARK, 1, 8, 0)
	btn_press.content_margin_left = 14
	btn_press.content_margin_right = 14
	btn_press.content_margin_top = 7
	btn_press.content_margin_bottom = 7
	var btn_dis := asymmetric_panel_style(Color(0.88, 0.87, 0.84, 0.55), Color(0.11, 0.14, 0.19, 0.12), 1, 8, 0)
	btn_dis.content_margin_left = 14
	btn_dis.content_margin_right = 14
	btn_dis.content_margin_top = 7
	btn_dis.content_margin_bottom = 7
	theme.set_stylebox("normal", "Button", btn_norm)
	theme.set_stylebox("hover", "Button", btn_hover)
	theme.set_stylebox("pressed", "Button", btn_press)
	theme.set_stylebox("disabled", "Button", btn_dis)
	theme.set_stylebox("focus", "Button", btn_hover)
	theme.set_color("font_color", "Button", INK)
	theme.set_color("font_hover_color", "Button", ACCENT_DARK)
	theme.set_color("font_pressed_color", "Button", ACCENT_DARK)
	theme.set_color("font_focus_color", "Button", ACCENT_DARK)
	theme.set_color("font_disabled_color", "Button", MUTED)

	theme.set_stylebox("panel", "TooltipPanel", asymmetric_panel_style(Color("fcf8f0"), BRASS, 1, 10, 10))
	theme.set_color("font_color", "TooltipLabel", INK)
	theme.set_color("font_shadow_color", "TooltipLabel", Color.TRANSPARENT)
	theme.set_font_size("font_size", "TooltipLabel", 16)

	theme.set_type_variation("PrimaryButton", "Button")
	var brass_normal := asymmetric_panel_style(Color("e89e22"), Color("9b610a"), 1, 9, 6)
	brass_normal.content_margin_left = 22
	brass_normal.content_margin_right = 22
	brass_normal.border_width_bottom = 3
	brass_normal.border_width_left = 2
	var brass_hover := asymmetric_panel_style(Color("f5b236"), Color("7f4d06"), 1, 9, 8)
	brass_hover.content_margin_left = 22
	brass_hover.content_margin_right = 22
	brass_hover.border_width_bottom = 3
	brass_hover.border_width_left = 2
	var brass_pressed := asymmetric_panel_style(Color("cf8714"), Color("6e4204"), 1, 9, 0)
	brass_pressed.content_margin_left = 22
	brass_pressed.content_margin_right = 22
	var brass_disabled := asymmetric_panel_style(Color(0.75, 0.70, 0.58, 0.65), Color(0.50, 0.45, 0.35, 0.45), 1, 9, 0)
	brass_disabled.content_margin_left = 22
	brass_disabled.content_margin_right = 22
	theme.set_stylebox("normal", "PrimaryButton", brass_normal)
	theme.set_stylebox("hover", "PrimaryButton", brass_hover)
	theme.set_stylebox("pressed", "PrimaryButton", brass_pressed)
	theme.set_stylebox("disabled", "PrimaryButton", brass_disabled)
	theme.set_stylebox("focus", "PrimaryButton", brass_hover)
	theme.set_color("font_color", "PrimaryButton", Color("141a24"))
	theme.set_color("font_hover_color", "PrimaryButton", Color("141a24"))
	theme.set_color("font_pressed_color", "PrimaryButton", Color("141a24"))
	theme.set_color("font_focus_color", "PrimaryButton", Color("141a24"))
	theme.set_color("font_disabled_color", "PrimaryButton", Color("48505c"))

	theme.set_color("font_color", "CheckBox", INK)
	theme.set_color("font_hover_color", "CheckBox", ACCENT_DARK)
	theme.set_color("font_pressed_color", "CheckBox", ACCENT_DARK)
	theme.set_icon("checked", "CheckBox", _checkbox_icon(true))
	theme.set_icon("unchecked", "CheckBox", _checkbox_icon(false))

	theme.set_type_variation("CountryButton", "Button")
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		theme.set_stylebox(state, "CountryButton", empty_style())
	theme.set_type_variation("CountryPanel", "PanelContainer")
	theme.set_stylebox("panel", "CountryPanel", empty_style())
	theme.set_type_variation("CabinetPortrait", "Button")
	theme.set_stylebox("normal", "CabinetPortrait", asymmetric_panel_style(Color("faf5ea"), BRASS, 2, 0, 4))
	theme.set_stylebox("hover", "CabinetPortrait", asymmetric_panel_style(Color("ffffff"), Color("e8a128"), 3, 0, 6))
	theme.set_stylebox("pressed", "CabinetPortrait", asymmetric_panel_style(Color("f3ead8"), BRASS_INK, 3, 0, 0))
	theme.set_stylebox("focus", "CabinetPortrait", asymmetric_panel_style(Color(0, 0, 0, 0), BRASS, 3, 0, 0))
	theme.set_type_variation("AidButton", "Button")
	theme.set_stylebox("normal", "AidButton", asymmetric_panel_style(Color(1.0, 0.96, 0.86, 0.86), BRASS, 1, 8, 2))
	theme.set_stylebox("hover", "AidButton", asymmetric_panel_style(Color("ffe8b8"), BRASS_INK, 1, 8, 4))

	return theme


static func stage_background() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color("f6f1e6"), Color("dfe7ea")])
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.width = 256
	texture.height = 256
	texture.fill_from = Vector2(0.38, 0.32)
	texture.fill_to = Vector2(0.85, 1.15)
	return texture


static func gradient_background() -> GradientTexture2D:
	return stage_background()


static func panel_style(bg: Color, border: Color, radius: int, border_width: int, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin
	style.content_margin_bottom = margin
	style.shadow_color = Color(0.11, 0.14, 0.19, 0.14)
	style.shadow_size = 6
	style.shadow_offset = Vector2(1, 3)
	return style


static func button_style(bg: Color, border: Color, radius: int, pad_x: int, pad_y: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = pad_x
	style.content_margin_right = pad_x
	style.content_margin_top = pad_y
	style.content_margin_bottom = pad_y
	return style


static func ignore_mouse(control: Control) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in control.get_children():
		if child is Control:
			ignore_mouse(child)


static func clear_children(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


static func _checkbox_icon(checked: bool) -> ImageTexture:
	var size := 16
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var fill := PRUSSIAN if checked else Color.WHITE
	var border := ACCENT_DARK if checked else Color("94a3b8")
	image.fill(Color.TRANSPARENT)
	for y in size:
		for x in size:
			var corner := (x < 2 or x >= size - 2) and (y < 2 or y >= size - 2)
			if corner and ((x == 0 or x == size - 1) and (y == 0 or y == size - 1)):
				continue
			var on_edge := x == 0 or x == size - 1 or y == 0 or y == size - 1
			image.set_pixel(x, y, border if on_edge else fill)
	if checked:
		for point in [
			Vector2i(4, 8), Vector2i(5, 9), Vector2i(6, 10), Vector2i(7, 11),
			Vector2i(8, 9), Vector2i(9, 8), Vector2i(10, 7), Vector2i(11, 6), Vector2i(12, 5),
		]:
			image.set_pixel(point.x, point.y, Color.WHITE)
			image.set_pixel(point.x, point.y - 1, Color.WHITE)
	return ImageTexture.create_from_image(image)
