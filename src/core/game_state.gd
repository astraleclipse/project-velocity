extends Node
## Project Velocity — global game-state autoload / signal bus.
##
## M1 scope: signal definitions + a minimal score placeholder so other systems
## have something to wire into. Filled out in M3/M4/M5 (combat state, mission
## state, persistence, etc.).

signal score_changed(value: int)
signal combo_changed(multiplier: float)
signal target_locked(target: Node3D)
signal target_lost(target: Node3D)
signal overdrive_started
signal overdrive_ended

var score: int = 0:
	set(value):
		score = value
		score_changed.emit(score)

var combo_multiplier: float = 1.0:
	set(value):
		combo_multiplier = value
		combo_changed.emit(combo_multiplier)


func _ready() -> void:
	score = 0
	combo_multiplier = 1.0