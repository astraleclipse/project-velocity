extends Node3D
## Project Velocity — cinematic chase camera (M1 stub).
##
## M1 scope: rigid follow rig behind the player. M2 replaces this with spring
## damping, speed-based FOV and shake.

@export var follow_distance := 14.0
@export var follow_height := 4.0
@export var follow_smooth := 8.0


func _process(delta: float) -> void:
	var jet := get_parent() as Node3D
	if jet == null:
		return

	# Ideal chase position: behind and slightly above the jet, in its frame.
	var desired := jet.global_position \
		+ jet.global_transform.basis.z * follow_distance \
		+ jet.global_transform.basis.y * follow_height

	global_position = global_position.lerp(desired, 1.0 - exp(-follow_smooth * delta))
	look_at(jet.global_position, Vector3.UP)