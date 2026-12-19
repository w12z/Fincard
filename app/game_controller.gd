class_name GameController
extends Node

const RunArchive := preload("res://app/run_archive.gd")
signal save_failed(message: String)

const CARD_DIR := "res://data/cards"
const SCENARIO_DIR := "res://data/scenarios"
const EVENT_DIR := "res://data/events"
const CABINET_DIR := "res://data/cabinets"
const AID_DIR := "res://data/aids"
const INTERLUDE_DIR := "res://data/interludes"
const GROUP_DIR := "res://data/groups"
const STATUS_DIR := "res://data/statuses"
const RULES_PATH := "res://data/config/rules.json"
const REWARD_POOLS_PATH := "res://data/config/reward_pools.json"
const ECONOMY_PATH := "res://data/config/economy.json"
const LABELS_PATH := "res://data/config/labels.json"

@export var seed_value: int = 0

var simulation: Simulation
var cards: Dictionary = {}
var scenarios: Dictionary = {}
var events: Dictionary = {}
var cabinets: Dictionary = {}
var aids: Dictionary = {}
var interludes: Dictionary = {}
var groups: Dictionary = {}
var rules: Dictionary = {}
var labels: Dictionary = {}
var statuses: Dictionary = {}
var replayed_events: Array[Event] = []
var save_error: String:
	get:
		return _archive.error if _archive != null else ""
var _archive: RunArchive
var _economy_config: Dictionary


func _ready() -> void:
	cards = DataLoader.load_dir(CARD_DIR, func(d): return CardDef.from_dict(d))
	scenarios = DataLoader.load_dir(SCENARIO_DIR, func(d): return ScenarioDef.from_dict(d))
	events = DataLoader.load_dir(EVENT_DIR, func(d): return EconomyEventDef.from_dict(d))
	cabinets = DataLoader.load_dir(CABINET_DIR, func(d): return CabinetDef.from_dict(d))
	aids = DataLoader.load_dir(AID_DIR, func(d): return AidDef.from_dict(d))
	interludes = DataLoader.load_dir(INTERLUDE_DIR, func(d): return InterludeDef.from_dict(d))
	groups = DataLoader.load_dir(GROUP_DIR, func(d): return GroupDef.from_dict(d))
	statuses = DataLoader.load_dir(STATUS_DIR, func(d): return StatusDef.from_dict(d))
	rules = ConfigLoader.load_json(RULES_PATH)
	_economy_config = ConfigLoader.load_json(ECONOMY_PATH)
	labels = ConfigLoader.load_json(LABELS_PATH)
	# Event grants and deck rewards use the same name as the card face.
	for id in cards:
		labels["cards"][String(id)] = cards[id].display_name
	_populate_status_labels()
	simulation = _make_simulation(seed_value if seed_value != 0 else int(Time.get_unix_time_from_system() * 1000))
	_load_pools()


func _make_simulation(run_seed: int) -> Simulation:
	var sim := Simulation.new(run_seed)
	sim.card_db = cards
	sim.resolver.card_db = cards
	sim.scenario_db = scenarios
	sim.event_db = events
	sim.cabinet_db = cabinets
	sim.aid_db = aids
	sim.group_db = groups
	sim.status_db = statuses
	sim.resolver.status_db = statuses
	sim.rules = rules
	EconomyBuilder.build(sim.economy, _economy_config)
	return sim


func _populate_status_labels() -> void:
	var special_names: Dictionary = labels.get("special_modifiers", {})
	var status_descriptions: Dictionary = labels.get("status_descriptions", {})
	var status_labels: Dictionary = labels.get("statuses", {})
	var delayed := {}
	for id in statuses:
		var definition: StatusDef = statuses[id]
		var key := String(id)
		var description := definition.description.trim_suffix("。")
		special_names[key] = definition.display_name
		status_descriptions[key] = description
		status_labels[key] = "%s：%s" % [definition.display_name, description]
		if definition.detail != "":
			status_labels[key] += "。" + definition.detail
		if definition.start_next_turn:
			delayed[key] = true
	labels["special_modifiers"] = special_names
	labels["status_descriptions"] = status_descriptions
	labels["statuses"] = status_labels
	labels["delayed_statuses"] = delayed


func start_run(scenario_id: StringName) -> Array[Event]:
	if not scenarios.has(scenario_id):
		return []
	replayed_events.clear()
	simulation.state.seed_value = seed_value if seed_value != 0 else int(Time.get_unix_time_from_system() * 1000)
	simulation.rng = Rng.new(simulation.state.seed_value)
	var result := simulation.start_run(scenario_id)
	_save()
	return result


func dispatch(command: Command) -> Array[Event]:
	var running := simulation.state.run_status == GameState.RunStatus.RUNNING and simulation.state.scenario_id != &""
	var result := simulation.apply_command(command)
	if running:
		_save(command)
	return result


## Only the actual game opts in. Editor previews and test controllers stay isolated.
func enable_autosave(path: String = "user://run.save") -> void:
	_archive = RunArchive.new(path)


func has_save() -> bool:
	return _archive != null and _archive.exists()


func save_info() -> Dictionary:
	if not has_save():
		return {}
	var data := _archive.read(scenarios)
	if data.is_empty():
		return {}
	return {"scenario": StringName(data.scenario), "year": int(data.year), "turn": int(data.turn)}


func resume_run() -> bool:
	if not has_save():
		return false
	var data := _archive.read(scenarios)
	if data.is_empty():
		return false
	# Restore offline. Never replace the live game or overwrite the file on failure.
	var candidate := _make_simulation(int(data.seed))
	candidate.card_reward_pool = simulation.card_reward_pool
	candidate.cabinet_reward_pool = simulation.cabinet_reward_pool
	candidate.aid_reward_pool = simulation.aid_reward_pool
	var history: Array[Event] = []
	if not _archive.replay(candidate, data, history):
		return false
	simulation = candidate
	replayed_events = history
	return true


func _save(command: Command = null) -> void:
	if _archive == null:
		return
	var last_error := save_error
	_archive.store(simulation, command)
	if save_error != "" and save_error != last_error:
		save_failed.emit(save_error)


func _load_pools() -> void:
	var pools = ConfigLoader.load_json(REWARD_POOLS_PATH)
	if not pools is Dictionary:
		pools = {}
	simulation.card_reward_pool = _resolve_pool(pools, "cards", cards)
	simulation.cabinet_reward_pool = _resolve_pool(pools, "cabinets", cabinets)
	simulation.aid_reward_pool = _resolve_pool(pools, "aids", aids)


func _resolve_pool(pools: Dictionary, key: String, fallback: Dictionary) -> Array[StringName]:
	var result: Array[StringName] = []
	var configured = pools.get(key)
	if configured is Array and not configured.is_empty():
		for id in configured:
			_append_pool_id(result, StringName(id))
		return result
	for id in fallback.keys():
		_append_pool_id(result, StringName(id))
	return result


func _append_pool_id(pool: Array[StringName], id: StringName) -> void:
	if id == &"" or pool.has(id):
		return
	pool.append(id)
