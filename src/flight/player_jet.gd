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
const AUTO_LEVEL_RATE := 1.1         ## how fast centred sticks level the jet

# ---------------------------------------------------------------------------
# Simulation state (mutated by _integrate)
# ---------------------------------------------------------------------------

var _speed := CRUISE_SPEED          ## current airspeed (units/sec)
var _heading: Basis = Basis.IDENTITY    ## yaw/pitch attitude, no roll
var _roll_deg: float = 0.0              ## visual roll about the nose axis
var _roll_t: float = -1.0               ## barrel roll progress (-1 = idle)
var _roll_from: float = 0.0             ## barrel roll starting roll
var _roll_dir := 1.0                    ## barrel roll spin direction (+1 right tap, -1 left)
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


func get_pitch_deg() -> float:
	## Nose attitude relative to the horizon, in degrees (+ = nose up).
	## Pitch lives inside the heading basis, so read it off the nose vector.
	return rad_to_deg(asin(clampf(get_nose().y, -1.0, 1.0)))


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
	# Feedback M2b: with both sticks centred the jet drifts back to
	# wings-level horizon flight, so an inverted or nose-high attitude
	# self-corrects toward the horizon.
	if absf(pitch) < 0.15 and absf(roll) < 0.15 and _roll_t < 0.0:
		_auto_level_attitude(delta)


## Roll state machine: stick-driven bank toward the commanded angle, plus
## rising-edge double-tap detection for the scripted 360 deg barrel roll.
## The tap that triggers the roll decides its spin direction: stick-right
## rolls one way, stick-left rolls the opposite way (feedback M2b).
func _step_roll(delta: float, roll: float) -> void:
	var held := absf(roll) > 0.0
	if held and not _roll_held_prev:
		var now := Time.get_ticks_msec()
		if now - _last_roll_press_msec <= DOUBLE_TAP_WINDOW and _roll_t < 0.0:
			_roll_t = 0.0
			_roll_from = _roll_deg
			_roll_dir = signf(roll)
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
			_roll_deg = _roll_from + eased * 360.0 * _roll_dir
	else:
		# Stick-driven bank: stick right (roll > 0) is a NEGATIVE rotation
		# about the local z axis, hence the minus sign. Exponential approach,
		# snapped into the commanded bank when close so that a full stick
		# reliably lands exactly on MAX_BANK. A centred stick eases toward
		# the nearest level attitude (a multiple of 360 deg), which is the
		# shortest angular path by construction.
		var target := -roll * MAX_BANK
		if absf(roll) < 0.05:
			target = roundf(_roll_deg / 360.0) * 360.0
		var blend := 1.0 - exp(-BANK_RATE * delta)
		_roll_deg = lerpf(_roll_deg, target, blend)
		if absf(target - _roll_deg) <= 1.0:
			_roll_deg = target

	# Keep the stored roll bounded to (-180, 180]: 360 deg of roll is the
	# same attitude as 0, and a bounded value keeps get_bank() and the HUD
	# attitude indicator honest about how level the jet actually is.
	_roll_deg = fposmod(_roll_deg + 180.0, 360.0) - 180.0


## Feedback M2b: gentle attitude trim for centred sticks. Rolls the wings
## level about the nose axis (atan2 gives the true signed roll, so a fully
## inverted jet takes the shortest way home) and trims the nose back toward
## the horizon, both exponentially at AUTO_LEVEL_RATE.
func _auto_level_attitude(delta: float) -> void:
	var blend := 1.0 - exp(-AUTO_LEVEL_RATE * delta)
	var basis := _heading.rotated(_heading.z, deg_to_rad(_roll_deg))
	var nose := -basis.z
	var up_p := Vector3.UP - nose * Vector3.UP.dot(nose)
	var right_p := basis.x - nose * basis.x.dot(nose)
	if up_p.length_squared() < 0.001 or right_p.length_squared() < 0.001:
		return # nose straight up/down: roll reference is undefined
	up_p = up_p.normalized()
	var level_right := nose.cross(up_p).normalized()
	var roll_world := atan2(right_p.dot(up_p), right_p.dot(level_right))
	_roll_deg -= rad_to_deg(roll_world) * blend
	var elev := asin(clampf(nose.y, -1.0, 1.0))
	if absf(elev) > 0.005:
		var right_h := Vector3(right_p.x, 0.0, right_p.z)
		if right_h.length_squared() > 0.001:
			# Positive rotation about the right axis lifts the nose, so the
			# trim is the negative of the current elevation.
			_heading = _heading.rotated(right_h.normalized(), -elev * blend)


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