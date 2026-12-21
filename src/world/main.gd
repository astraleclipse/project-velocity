extends Node3D
## Project Velocity — main scene entry point (M1 graybox).
##
## M1 scope: proves project structure, autoloads, input map, player stub and
## chase camera all load together. Real world scenes/missions arrive in M4+.

@onready var _player := $Player


func _unhandled_input(_event: InputEvent) -> void:
	if _event.is_action_pressed("pause"):
		get_tree().paused = not get_tree().paused