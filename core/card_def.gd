class_name CardDef
extends RefCounted

const RARITIES: Array[StringName] = [&"common", &"rare", &"legendary", &"special"]
const REWARD_RARITIES: Array[StringName] = [&"common", &"rare", &"legendary"]

var id: StringName
var display_name: String
var description: String
var card_type: StringName
var rarity: StringName = &"common"
var art_id: StringName = &""
var cost: int
var political_cost: int
var once_per_run: bool
var reward_min_turn: int = 1
var recovery_route: StringName = &""
var effects: Array[Effect] = []


static func counts_toward(metric: String, type: StringName) -> bool:
	match metric:
		"cards_played_this_turn": return true
		"policies_played_this_turn": return type == &"policy"
		"investments_played_this_turn": return type == &"investment"
	return false


static func from_dict(data: Dictionary) -> CardDef:
	var card := CardDef.new()
	card.id = StringName(data.get("id", ""))
	card.display_name = data.get("display_name", "")
	card.description = data.get("description", "")
	card.card_type = StringName(data.get("card_type", "investment"))
	card.rarity = StringName(data.get("rarity", "common"))
	card.art_id = StringName(data.get("art_id", ""))
	card.cost = int(data.get("cost", 0))
	card.political_cost = int(data.get("political_cost", 0))
	card.once_per_run = card.card_type == &"reform" or bool(data.get("once_per_run", false))
	card.reward_min_turn = maxi(1, int(data.get("reward_min_turn", 1)))
	card.recovery_route = StringName(data.get("recovery_route", ""))
	for raw in data.get("effects", []):
		card.effects.append(Effect.from_dict(raw))
	return card
