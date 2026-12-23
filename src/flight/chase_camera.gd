extends Camera3D
## Project Velocity — cinematic chase camera (M2).
##
## Spring-damped follow rig: the camera chases an ideal pose behind/above the
## player jet with spring physics (so it lags and settles cinematically through
## maneuvers), widens its FOV with airspeed, pulls in closer under boost for a
## sense of speed, and shakes when the jet takes damage.

# --- Follow rig ----------------------------------------------------------------
@export var follow_distance := 14.0
@export var follow_height := 4.0
@export var spring_stiffness := 42.0      # 1/s^2, pull toward the ideal pose
@export var spring_damping := 11.0        # 1/s, velocity damping (near-critical)

# --- FOV --------------------------------------------------------------------------------
@export var base_fov := 70.0
@export var fov_speed_gain := 0.14        # extra degrees per unit of speed over cruise
@export var max_fov := 96.0
@export var boost_pull := 0.72             # follow-distance multiplier while boosting

# --- Shake ------------------------------------------------------------------------------
@export var shake_decay := 2.5             # 1/s, shake amplitude falloff
@export var shake_strength := 0.35         # world-units of positional jitter at amplitude 1

var _spring_pos := Vector3.ZERO
var _spring_vel := Vector3.ZERO
var _shake_amplitude := 0.0

@onready var _jet = get_parent()


func _ready() -> void:
	_spring_pos = global_position


## Call when the jet takes a hit; `amount` 0..1+ scales the jitter.
func shake(amount: float) -> void:
	_shake_amplitude = maxf(_shake_amplitude, amount)


func _process(delta: float) -> void:
	if _jet == null:
		return

	var speed := 60.0
	if _jet.has_method("get_speed"):
		speed = _jet.get_speed()

	# Ideal chase pose: behind and above the jet, in its local frame.
	var distance := follow_distance
	if _jet.has_method("is_boosting") and _jet.is_boosting():
		distance *= boost_pull
	# Explicit types: _jet is untyped (player script attaches to an untyped
	# parent), so its property reads come back as Variant and can't be inferred.
	var desired: Vector3 = _jet.global_position \
		+ _jet.global_transform.basis.z * distance \
		+ _jet.global_transform.basis.y * follow_height

	# Spring-damped chase (semi-implicit Euler, near-critically damped).
	var accel: Vector3 = (desired - _spring_pos) * spring_stiffness - _spring_vel * spring_damping
	_spring_vel += accel * delta
	_spring_pos += _spring_vel * delta

	# Positional shake jitter, decaying.
	var jitter := Vector3.ZERO
	if _shake_amplitude > 0.0:
		jitter = Vector3(
			randf_range(-1.0, 1.0),
			randf_range(-1.0, 1.0),
			randf_range(-1.0, 1.0)) * _shake_amplitude * shake_strength
		_shake_amplitude = maxf(0.0, _shake_amplitude - shake_decay * delta)

	global_position = _spring_pos + jitter
	# Look slightly ahead of the nose for a cinematic lead, not straight at it.
	look_at(_jet.global_position - _jet.global_transform.basis.z * 6.0, Vector3.UP)

	# Speed-based FOV: widens as the jet accelerates past cruise.
	var target_fov := clampf(base_fov + (speed - 60.0) * fov_speed_gain, base_fov, max_fov)
	fov = lerpf(fov, target_fov, 1.0 - exp(-6.0 * delta))