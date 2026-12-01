class_name TurnStateMachine
extends RefCounted

enum Phase { TURN_START, DRAW, MAIN, TURN_END }

var phase: int = Phase.TURN_START


func enter(to: int) -> void:
	phase = to
