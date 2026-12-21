extends Node3D
## Project Velocity — player aircraft controller (M1 stub).
##
## M1 scope: prove the input -> controls -> movement -> camera pipeline.
## Full arcade flight model (speed curves, bank-turn coupling, barrel rolls)
## lands in M2; this stub intentionally uses simple kinematics.

@onready var _controls: Node = get_node("/root/Controls")

const CRUISE_SPEED := 60.0
const PITCH_RATE := rad_to_deg(60.0)  # deg/s
const ROLL_RATE := rad_to_deg(180.0)  # deg/s


func _process(delta: float) -> void:
	var pitch_in: float = _controls.get("pitch")
	var roll_in: float = _controls.get("roll")
	var speed: float = CRUISE_SPEED * (1.0 + _controls.get("boost") * 1.5) * (1.0 - _controls.get("brake") * 0.6)

	# Conventions verified by tools/test_conventions.gd:
	#  - forward axis is local -Z
	#  - positive rotation around local RIGHT lifts the nose
	rotate_object_local(Vector3.RIGHT, pitch_in * PITCH_RATE * delta)
	rotate_object_local(Vector3.UP, -roll_in * ROLL_RATE * delta)

	global_position += -global_transform.basis.z * speed * delta