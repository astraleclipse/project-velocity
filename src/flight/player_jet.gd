extends Node3D
## M2 arcade flight model for the player aircraft.
##
## The flight state lives entirely in plain variables so the model is fully
## headless-testable: `_integrate()` mutates the state only, then writes the
## node's `transform` (origin + basis) as the render bridge. The heading and
## the visual roll are kept split:
##
##   _heading   - yaw/pitch attitude WITHOUT roll
##   _roll_deg  - roll about the nose axis (stick-right is NEGATIVE)
##   _basis      = _heading.rotated(_heading.z, deg_to_rad(_roll_deg))
##
## Pinned sign conventions (see tools/probe_roll.gd):
##   - positive rotation about local +X lifts the nose
##   - rotation about -Z banks the right wing down, i.e. stick-right roll is
##     a NEGATIVE angle about the local +Z axis
##   - positive yaw about +Y turns left, so a coordinated right turn is a
##     NEGATIVE angle about the up axis
##
## Feel targets (from IMPLEMENTATION_PLAN.md):
##   - speed 60-150 units/sec (boost), brake floor ~22
##   - pitch rate ~1.1 rad/s at cruise
##   - banking visibly couples roll into turn (bank-to-turn)
##   - double-tap roll triggers a scripted 360 barrel roll around the nose

# ---------------------------------------------------------------------------
# Feel constants
# ---------------------------------------------------------------------------

const CRUISE_SPEED := 60.0           ## baseline arcade cruise speed
const BOOST_SPEED := 150.0           ## top speed at full throttle
const BRAKE_SPEED := 22.0            ## floor under hard braking
const ACCEL := 28.0                 ## speed convergence rate
const BRAKE_ACCEL := 40.0           ## braking convergence rate

const MAX_BANK := 75.0              ## degrees of roll at full stick
const BANK_RATE := 3.2              ## how fast roll reaches stick
const BANK_TURN_RATE := 0.6          ## rad/s of coordinated yaw at full bank
const PITCH_RATE := 1.1             ## rad/s at cruise
const MIN_CONTROL_SPEED := 26.0      ## control authority floor
const CONTROL_SPEED_SCALE := 2.2     ## how fast authority falls

const BARREL_ROLL_TIME := 0.55      ## seconds for one barrel roll
const DOUBLE_TAP_WINDOW := 280      ## ms between taps to roll
const STALL_SPEED := 30.0           ## below this a hard pull stalls
const STALL_TIME := 0.9             ## recovery window

# ---------------------------------------------------------------------------
# Simulation state (mutated by _integrate)
# ---------------------------------------------------------------------------

var _speed := CRUISE_SPEED          ## current airspeed (units/sec)
var _heading: Basis = Basis.IDENTITY    ## yaw/pitch attitude, no roll
var _roll_deg: float = 0.0              ## visual roll about the nose axis
var _roll_t: float = -1.0               ## barrel roll progress (-1 = idle)
var _roll_from: float = 0.0             ## barrel roll starting roll
var _roll_held_prev := false             ## rising-edge detector state
var _last_roll_press_msec := -100000    ## last rising-edge press time
var _stall_t: float = 0.0               ## remaining stall time (0 = flying)
var _position: Vector3 = Vector3.ZERO   ## simulated aircraft position
var _basis: Basis = Basis.IDENTITY       ## heading + roll, written to the node

# ---------------------------------------------------------------------------
# Public API (the unit tests and the chase camera drive these)
# ---------------------------------------------------------------------------

func get_speed() -> float:
	return _speed


func get_bank() -> float:
	## +75 for a full RIGHT roll: the model stores stick-right as a negative
	## rotation about the basis z-axis, so the accessor flips the sign.
	return -_roll_deg


func is_barrel_rolling() -> bool:
	return _roll_t >= 0.0


func is_stalled() -> bool:
	return _stall_t > 0.0


func is_boosting() -> bool:
	return _speed > CRUISE_SPEED * 1.25


func get_nose() -> Vector3:
	return -_basis.z


func get_right() -> Vector3:
	return _basis.x


# ---------------------------------------------------------------------------
# Simulation
# ---------------------------------------------------------------------------

## Advance the flight model one fixed step. All inputs are normalised:
## pitch/roll in [-1, 1], boost/brake in [0, 1]. The unit tests call this
## directly; in-game `_physics_process()` feeds it from the Controls autoload.
func _integrate(delta: float, pitch: float, roll: float, boost: float, brake: float) -> void:
	_step_speed(delta, boost, brake)
	_step_attitude(delta, pitch, roll)
	_position += get_nose() * _speed * delta
	_write_transform()


## Arcade speed curve: neutral input settles back to cruise, full boost climbs
## toward BOOST_SPEED, hard braking sinks toward BRAKE_SPEED. Convergence is
## exponential (move_toward), so the curves are smooth but never overshoot.
func _step_speed(delta: float, boost: float, brake: float) -> void:
	var throttle := clampf(boost - brake, -1.0, 1.0)
	var target := CRUISE_SPEED
	var rate := ACCEL
	if throttle >= 0.0:
		target = lerpf(CRUISE_SPEED, BOOST_SPEED, throttle)
	else:
		target = lerpf(CRUISE_SPEED, BRAKE_SPEED, -throttle)
		rate = BRAKE_ACCEL
	_speed = move_toward(_speed, target, rate * delta)


## Attitude integration: pitch about the local right axis, coordinated
## bank-to-turn yaw about the up axis, and the roll state machine.
func _step_attitude(delta: float, pitch: float, roll: float) -> void:
	if _stall_t > 0.0:
		_stall_t = maxf(0.0, _stall_t - delta)
		return # stalled: no control authority until the recovery timer expires
	if pitch > 0.5 and _speed < STALL_SPEED:
		_stall_t = STALL_TIME
		return # a hard pull at low airspeed costs us flyable speed
	var authority := clampf(_speed / MIN_CONTROL_SPEED, 0.0, 1.0)
	var agility := clampf(_speed / CRUISE_SPEED, 0.6, CONTROL_SPEED_SCALE)
	_step_roll(delta, roll)
	_heading = _heading.rotated(_heading.x, pitch * PITCH_RATE * authority * agility * delta)
	if _roll_t < 0.0:
		# Coordinated bank-to-turn: sin() of the stored roll (stick-right is
		# negative about the z axis) yields the signed yaw about the up axis.
		# Suspended while a scripted barrel roll plays - that manoeuvre is a
		# pure roll about the nose axis and must not drift the heading.
		_heading = _heading.rotated(_heading.y, sin(deg_to_rad(_roll_deg)) * BANK_TURN_RATE * delta)


## Roll state machine: stick-driven bank toward the commanded angle, plus
## rising-edge double-tap detection for the scripted 360 deg barrel roll.
func _step_roll(delta: float, roll: float) -> void:
	var held := roll > 0.0
	if held and not _roll_held_prev:
		var now := Time.get_ticks_msec()
		if now - _last_roll_press_msec <= DOUBLE_TAP_WINDOW and _roll_t < 0.0:
			_roll_t = 0.0
			_roll_from = _roll_deg
		_last_roll_press_msec = now
	_roll_held_prev = held

	if _roll_t >= 0.0:
		# Scripted barrel roll: a full 360 deg about the nose axis with a
		# cubic-out ease, landing the wings level. The nose never moves.
		_roll_t += delta / BARREL_ROLL_TIME
		if _roll_t >= 1.0:
			_roll_t = -1.0
			_roll_deg = 0.0
		else:
			var eased := 1.0 - pow(1.0 - _roll_t, 3.0)
			_roll_deg = _roll_from + eased * 360.0
	else:
		# Stick-driven bank: stick right (roll > 0) is a NEGATIVE rotation
		# about the local z axis, hence the minus sign. Exponential approach,
		# snapped into the commanded bank when close so that a full stick
		# reliably lands exactly on MAX_BANK.
		var target := -roll * MAX_BANK
		var blend := 1.0 - exp(-BANK_RATE * delta)
		_roll_deg = lerpf(_roll_deg, target, blend)
		if absf(target - _roll_deg) <= 1.0:
			_roll_deg = target


## Render bridge: recompose the attitude and push it into the node transform.
func _write_transform() -> void:
	_basis = _heading.rotated(_heading.z, deg_to_rad(_roll_deg))
	transform = Transform3D(_basis, _position)


func _ready() -> void:
	# Adopt the scene's spawn position so main.tscn can place the jet at a
	# useful altitude; without this, the first _write_transform() would snap
	# it back to the origin. Headless tests instantiate outside the tree,
	# where transform is identity, so they keep the ZERO default.
	_position = transform.origin


func _physics_process(delta: float) -> void:
	## In-game driver: pull merged input from the Controls autoload and advance
	## the simulation. The headless unit tests bypass this and call _integrate
	## directly with scripted inputs.
	var controls = get_node_or_null("/root/Controls")
	if controls == null:
		_integrate(delta, 0.0, 0.0, 0.0, 0.0)
		return
	_integrate(delta, controls.pitch, controls.roll, controls.boost, controls.brake)