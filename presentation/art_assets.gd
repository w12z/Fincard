class_name ArtAssets
extends RefCounted

static var _textures: Dictionary = {}

# Vertical focal point in the original artwork for wide event banners.
const EVENT_FOCUS_Y := {
	&"after_construction_boom_3": 0.61,
	&"after_construction_boom_4": 0.66,
	&"after_construction_boom_5": 0.61,
	&"after_construction_reform_2": 0.63,
	&"after_construction_reform_3": 0.62,
	&"after_construction_reform_4": 0.62,
	&"after_construction_reform_5": 0.64,
	&"after_employment_boom_1": 0.57,
	&"after_employment_boom_2": 0.64,
	&"after_employment_boom_3": 0.60,
	&"after_employment_boom_4": 0.60,
	&"after_employment_boom_5": 0.59,
	&"after_employment_reform_1": 0.63,
	&"after_employment_reform_2": 0.60,
	&"after_employment_reform_3": 0.62,
	&"after_employment_reform_5": 0.68,
	&"after_fiscal_boom_1": 0.48,
	&"after_fiscal_boom_2": 0.59,
	&"after_fiscal_boom_3": 0.61,
	&"after_fiscal_boom_4": 0.64,
	&"after_fiscal_boom_5": 0.66,
	&"after_fiscal_reform_1": 0.57,
	&"after_fiscal_reform_2": 0.62,
	&"after_fiscal_reform_3": 0.65,
	&"after_fiscal_reform_5": 0.59,
	&"arcadia_ev_archive": 0.60,
	&"arcadia_ev_central_bank_debate": 0.66,
	&"arcadia_ev_charter": 0.67,
	&"arcadia_ev_depositor_anger": 0.66,
	&"arcadia_ev_depositor_relief": 0.66,
	&"arcadia_ev_fair": 0.58,
	&"arcadia_ev_last_edition": 0.61,
	&"arcadia_ev_margin_boom": 0.56,
	&"arcadia_ev_press_readers": 0.66,
	&"arcadia_ev_press_shipping": 0.58,
	&"arcadia_ev_press_streets": 0.37,
	&"arcadia_ev_reform_vote": 0.63,
	&"arcadia_ev_review_boom": 0.63,
	&"arcadia_ev_route_construction_audit": 0.62,
	&"arcadia_ev_route_employment_wages": 0.68,
	&"arcadia_ev_route_employment_walkout": 0.64,
	&"arcadia_ev_route_fiscal_bonds": 0.62,
	&"arcadia_ev_route_fiscal_deadlock": 0.64,
	&"arcadia_ev_route_fiscal_stamps": 0.62,
	&"arcadia_ev_three_receipts": 0.62,
	&"bay_ev_duplicate": 0.63,
	&"bay_ev_meal_tickets": 0.58,
	&"bay_ev_partners": 0.62,
	&"bay_ev_shipyard": 0.56,
}


static func texture(path: String) -> Texture2D:
	if _textures.has(path):
		return _textures[path]
	if ResourceLoader.exists(path):
		var imported := ResourceLoader.load(path) as Texture2D
		if imported != null:
			_textures[path] = imported
			return imported
	if not FileAccess.file_exists(path):
		return null
	var image := Image.load_from_file(path)
	if image == null or image.is_empty():
		return null
	var result := ImageTexture.create_from_image(image)
	_textures[path] = result
	return result


static func card_picture(id: StringName, height: float = 86) -> TextureRect:
	var picture := TextureRect.new()
	picture.name = "Illustration"
	picture.texture = texture("res://assets/cards/%s.webp" % id)
	picture.custom_minimum_size = Vector2(0, height)
	picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture


static func event_picture(id: StringName, height: float = 160) -> TextureRect:
	var illustration := texture("res://assets/events/%s.webp" % id)
	if illustration == null:
		return null
	var picture := TextureRect.new()
	picture.name = "EventIllustration"
	picture.texture = illustration
	picture.custom_minimum_size = Vector2(0, height)
	picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if EVENT_FOCUS_Y.has(id):
		var crop := AtlasTexture.new()
		crop.atlas = illustration
		picture.texture = crop
		picture.resized.connect(_frame_banner.bind(picture, crop, EVENT_FOCUS_Y[id]))
	return picture


static func _frame_banner(picture: TextureRect, crop: AtlasTexture, focus: float) -> void:
	var source := crop.atlas.get_size()
	if picture.size.x <= 0 or picture.size.y <= 0:
		return
	var height := minf(source.y, source.x * picture.size.y / picture.size.x)
	var top := clampf(source.y * focus - height * 0.5, 0, source.y - height)
	crop.region = Rect2(0, top, source.x, height)


static func modifier_icon(key: String) -> Texture2D:
	var names := {
		"gdp_auto": "growth", "growth": "growth", "gdp": "growth", "inflation_target": "target",
		"natural_unemployment": "employment", "unemployment": "employment", "interest_rate": "interest",
		"annual_income": "income", "budget_retention": "reserve", "confidence": "confidence",
		"inflation": "target", "infl_anchor": "anchor", "u_revert": "recovery",
		"common": "reward", "rare": "reward", "legendary": "reward",
		"first_card_political_free": "free", "first_investment_discount": "fund", "third_card_draw": "draw",
		"second_card_free": "free", "all_types_refund": "rotation", "investment_draw": "review",
		"aid_card_repeat": "repeat", "repeat_next_card": "repeat", "next_turn_replay": "repeat",
		"retain_card": "retain", "start_turn_review": "review", "save_political": "political",
		"deficit_spending": "deficit", "political_capital_gain": "political", "turn_draw_bonus": "draw",
		"growth_confidence_bonus": "growth", "market_overheating": "review", "negative_growth_confidence": "confidence",
		"next_investment_discount": "fund",
		"second_investment_discount": "fund", "first_growth_extension": "anchor", "completion_budget": "income", "completion_supply": "anchor", "employment_training": "employment", "fiscal_reserve": "fund",
		"first_job_confidence": "employment", "confidence_growth_start": "growth", "first_confidence_employment": "confidence",
		"third_card_budget": "income", "first_political_policy_discount": "political", "second_policy_discount": "fund",
		"repeat_next_investment": "repeat", "next_investment_political_discount": "political",
		"first_card_discount": "fund", "last_card_next_turn": "repeat",
	}
	return texture("res://assets/icons/modifiers/%s.svg" % names.get(key, "modifier"))
