extends Node
## Project Velocity — merged input layer (keyboard / mouse / gamepad).
##
## Everything the game needs is exposed here as float/bool properties, refreshed
## once per frame via `_process`. Flight and menu code reads from this singleton;
## no other script touches raw Input directly.
##
## Gamepad axes (Godot 4 named constants, which map to the XInput layout):
##   LEFT stick  -> JOY_AXIS_LEFT_X (0), JOY_AXIS_LEFT_Y (1)
##   RIGHT stick -> JOY_AXIS_RIGHT_X (2), JOY_AXIS_RIGHT_Y (3)
##   Triggers     -> JOY_AXIS_TRIGGER_LEFT (4), JOY_AXIS_TRIGGER_RIGHT (5)
## TODO(M2): confirm axis indices + trigger range on real hardware during playtest.

const DEADZONE := 0.12

var pitch := 0.0          # +1 = nose up (stick forward)
var roll := 0.0           # -1 = roll left, +1 = roll right
var boost := 0.0          # 0..1
var brake := 0.0          # 0..1
var guns := false
var missile := false
var target_cycle := false
var overdrive := false


func _process(_delta: float) -> void:
	var lx := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	var ly := Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)
	var tl := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
	var tr := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT)
	var using_pad := absf(lx) > DEADZONE or absf(ly) > DEADZONE \
		or tl > DEADZONE or tr > DEADZONE

	# Pitch: W/S or arrows vs stick forward. Screen-relative stick mapping
	# (stick forward = climb) matching the predecessor After Burner remake.
	var kb_pitch := Input.get_axis("flight_pitch_down", "flight_pitch_up")
	var pad_pitch := -ly  # stick forward is negative Y
	pitch = pad_pitch if using_pad else kb_pitch

	# Roll: A/D vs stick X.
	var kb_roll := Input.get_axis("flight_roll_left", "flight_roll_right")
	roll = lx if using_pad else kb_roll

	boost = _axis_or_key(tr, Input.is_action_pressed("flight_boost"))
	brake = _axis_or_key(tl, Input.is_action_pressed("flight_brake"))

	guns = Input.is_action_pressed("fire_guns") or Input.is_action_just_pressed("fire_guns_mouse")
	missile = Input.is_action_just_pressed("fire_missiles")
	target_cycle = Input.is_action_just_pressed("cycle_target")
	overdrive = Input.is_action_just_pressed("overdrive")


func _axis_or_key(axis: float, key: bool) -> float:
	return axis if absf(axis) > DEADZONE else (1.0 if key else 0.0)