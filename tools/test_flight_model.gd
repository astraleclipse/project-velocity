extends SceneTree
## Project Velocity — headless unit test for the M2 arcade flight model.
##
## Drives PlayerJet._integrate() directly — no window, no input device, no
## autoloads — and asserts the documented behaviour of the speed curves,
## bank-to-turn coupling, barrel roll, stall and forward motion.
##
## The jet instances come from a dynamically loaded script, so they are held
## in untyped variables and every call is resolved dynamically at runtime.
##
## Run headless:
##   godot_console --headless --path . --script res://tools/test_flight_model.gd
##
## Exits with a non-zero code if any test fails.

const DT := 1.0 / 60.0

var _failures := 0


func _init() -> void:
	var jet_script: GDScript = load("res://src/flight/player_jet.gd")
	if jet_script == null:
		print("FAIL  could not load res://src/flight/player_jet.gd")
		quit(1)
		return

	_test_cruise(jet_script)
	_test_boost(jet_script)
	_test_brake(jet_script)
	_test_bank_to_turn(jet_script)
	_test_pitch(jet_script)
	_test_barrel_roll(jet_script)
	_test_barrel_roll_direction(jet_script)
	_test_auto_level(jet_script)
	_test_stall(jet_script)
	_test_forward_motion(jet_script)

	print("RESULT  %d test(s) failed" % _failures)
	quit(1 if _failures > 0 else 0)


func _pass(msg: String) -> void:
	print("PASS  " + msg)


func _fail(msg: String) -> void:
	_failures += 1
	print("FAIL  " + msg)


func _make_jet(script: GDScript):
	return script.new()


## Neutral input holds cruise speed.
func _test_cruise(script: GDScript) -> void:
	var jet = _make_jet(script)
	for i in 120:
		jet._integrate(DT, 0.0, 0.0, 0.0, 0.0)
	if absf(jet.get_speed() - 60.0) < 0.01:
		_pass("cruise: speed holds at 60 with neutral input")
	else:
		_fail("cruise: expected ~60, got %.3f" % jet.get_speed())
	jet.free()


## Full boost converges on BOOST_SPEED.
func _test_boost(script: GDScript) -> void:
	var jet = _make_jet(script)
	for i in 600:
		jet._integrate(DT, 0.0, 0.0, 1.0, 0.0)
	if absf(jet.get_speed() - 150.0) < 0.5:
		_pass("boost: full boost converges on 150")
	else:
		_fail("boost: expected ~150, got %.3f" % jet.get_speed())
	jet.free()


## Full brake converges on BRAKE_SPEED.
func _test_brake(script: GDScript) -> void:
	var jet = _make_jet(script)
	for i in 600:
		jet._integrate(DT, 0.0, 0.0, 0.0, 1.0)
	if absf(jet.get_speed() - 22.0) < 0.5:
		_pass("brake: full brake converges on 22")
	else:
		_fail("brake: expected ~22, got %.3f" % jet.get_speed())
	jet.free()


## Full roll input banks the jet to MAX_BANK and the banked turn swings the
## nose right (+X), per the pinned conventions.
func _test_bank_to_turn(script: GDScript) -> void:
	var jet = _make_jet(script)
	for i in 90:
		jet._integrate(DT, 0.0, 1.0, 0.0, 0.0)
	var bank = jet.get_bank()
	var nose = -jet.transform.basis.z
	if absf(bank - 75.0) < 0.5 and nose.x > 0.5:
		_pass("bank-to-turn: full roll banks 75 deg and turns the nose right")
	else:
		_fail("bank-to-turn: bank=%.2f nose=%s" % [bank, nose])
	jet.free()


## Positive pitch input lifts the nose (convention: +RIGHT lifts nose).
func _test_pitch(script: GDScript) -> void:
	var jet = _make_jet(script)
	for i in 30:
		jet._integrate(DT, 1.0, 0.0, 0.0, 0.0)
	var nose = -jet.transform.basis.z
	if nose.y > 0.4:
		_pass("pitch: positive pitch input lifts the nose")
	else:
		_fail("pitch: expected nose.y > 0.4, got %s" % nose)
	jet.free()


## A double-tap of roll triggers a scripted 360 deg barrel roll that leaves the
## jet pointing (almost) where it started: the roll is around the nose axis, so
## the nose direction is preserved and the wings end essentially level.
func _test_barrel_roll(script: GDScript) -> void:
	var jet = _make_jet(script)
	var forward0 = -jet.transform.basis.z
	var right0 = jet.transform.basis.x

	# Two same-direction taps inside the window => barrel roll.
	jet._integrate(DT, 0.0, 1.0, 0.0, 0.0)  # tap 1
	jet._integrate(DT, 0.0, 0.0, 0.0, 0.0)  # release
	jet._integrate(DT, 0.0, 1.0, 0.0, 0.0)  # tap 2 -> triggers

	var frames := 0
	while jet.is_barrel_rolling() and frames < 200:
		jet._integrate(DT, 0.0, 0.0, 0.0, 0.0)
		frames += 1

	if jet.is_barrel_rolling():
		_fail("barrel roll: never completed")
		jet.free()
		return

	var forward = -jet.transform.basis.z
	var right = jet.transform.basis.x
	# Nose preserved by a roll about the nose axis; small deviations come from
	# the banked-turn yaw while the residual bank from the tap frames bleeds off.
	if forward.dot(forward0) > 0.995 and right.normalized().dot(right0.normalized()) > 0.96:
		_pass("barrel roll: double-tap completes a full 360 deg and lands level")
	else:
		_fail("barrel roll: nose dot=%.4f right dot=%.4f" % [forward.dot(forward0), right.normalized().dot(right0.normalized())])
	jet.free()


## Double-tap roll with the given stick sign; returns the bank sampled early
## in the scripted roll, while the attitude is still inside (-180, 180) and
## the roll wrap-around has not flipped it. Stick-right (tap > 0) must spin
## one way, stick-left (tap < 0) the other (feedback M2b).
func _sample_barrel_bank(script: GDScript, tap: float) -> float:
	var jet = _make_jet(script)
	jet._integrate(DT, 0.0, tap, 0.0, 0.0)   # tap 1
	jet._integrate(DT, 0.0, 0.0, 0.0, 0.0)  # release
	jet._integrate(DT, 0.0, tap, 0.0, 0.0)  # tap 2 -> triggers
	var bank := 0.0
	var frames := 0
	while jet.is_barrel_rolling() and frames < 200:
		jet._integrate(DT, 0.0, 0.0, 0.0, 0.0)
		if bank == 0.0 and absf(jet.get_bank()) > 20.0:
			bank = jet.get_bank()
		frames += 1
	jet.free()
	return bank


## Feedback M2b: the triggering tap decides the spin direction. A stick-left
## double-tap rolls the opposite way to a stick-right double-tap.
func _test_barrel_roll_direction(script: GDScript) -> void:
	var bank_right := _sample_barrel_bank(script, 1.0)
	var bank_left := _sample_barrel_bank(script, -1.0)
	if bank_right < 0.0 and bank_left > 0.0:
		_pass("barrel roll: stick-left taps roll the opposite way to stick-right")
	else:
		_fail("barrel roll: right-tap bank=%.2f, left-tap bank=%.2f (expected -/+)" % [bank_right, bank_left])


## Feedback M2b: centred sticks trim the attitude back toward horizon
## flight - an inverted jet rolls back to wings level AND a nose-high
## attitude pitches back down to the horizon.
func _test_auto_level(script: GDScript) -> void:
	# Part 1: forced 180 deg roll self-levels with centred sticks.
	var jet = _make_jet(script)
	jet._roll_deg = 180.0
	for i in 600:
		jet._integrate(DT, 0.0, 0.0, 0.0, 0.0)
	if absf(jet.get_bank()) < 0.5:
		_pass("auto-level: centred sticks roll an inverted jet back to level")
	else:
		_fail("auto-level: bank=%.2f after 10s (expected ~0)" % jet.get_bank())
	jet.free()

	# Part 2: a nose-high attitude trims back down to the horizon.
	var jet2 = _make_jet(script)
	for i in 40:
		jet2._integrate(DT, 1.0, 0.0, 0.0, 0.0)  # pitch up ~40 deg
	for i in 600:
		jet2._integrate(DT, 0.0, 0.0, 0.0, 0.0)  # neutral trim
	var nose = jet2.get_nose()
	if absf(nose.y) < 0.01:
		_pass("auto-level: a nose-high attitude trims back to the horizon")
	else:
		_fail("auto-level: nose.y=%.4f after release (expected ~0)" % nose.y)
	jet2.free()


## Hard pull-up below STALL_SPEED stalls; neutral input recovers after STALL_TIME.
func _test_stall(script: GDScript) -> void:
	var jet = _make_jet(script)
	# Brake down below stall speed first.
	for i in 90:
		jet._integrate(DT, 0.0, 0.0, 0.0, 1.0)
	if jet.get_speed() >= 30.0:
		_fail("stall: precondition failed, speed=%.2f (expected < 30)" % jet.get_speed())
		jet.free()
		return

	jet._integrate(DT, 1.0, 0.0, 0.0, 0.0)
	if jet.is_stalled():
		_pass("stall: hard pull at low speed stalls the jet")
	else:
		_fail("stall: expected stall, speed=%.2f" % jet.get_speed())

	for i in 60:
		jet._integrate(DT, 0.0, 0.0, 0.0, 0.0)
	if not jet.is_stalled():
		_pass("stall: recovers after the stall timer expires")
	else:
		_fail("stall: never recovered")
	jet.free()


## One neutral frame moves the jet exactly speed*delta along its nose.
func _test_forward_motion(script: GDScript) -> void:
	var jet = _make_jet(script)
	var pos0 = jet.transform.origin
	var forward = -jet.transform.basis.z
	jet._integrate(DT, 0.0, 0.0, 0.0, 0.0)
	var moved = jet.transform.origin - pos0
	if absf(moved.length() - 1.0) < 0.001 and moved.normalized().dot(forward) > 0.999:
		_pass("motion: the jet flies along its nose at its current speed")
	else:
		_fail("motion: moved %s (expected ~1.0 along the nose)" % moved)
	jet.free()