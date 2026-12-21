extends SceneTree
## Project Velocity — automated coordinate/rotation convention probe.
##
## Pins down Godot 4.8's forward-axis and rotation-sign conventions empirically
## so gameplay code never relies on guesswork. Run headless:
##
##   godot_console --headless --path . --script res://tools/test_conventions.gd
##
## Exits with a non-zero code if any probe fails.

func _init() -> void:
	var failures := 0

	# Probe 1 — forward axis convention.
	# A basis looking toward world -Z should have its local forward (-basis.z)
	# pointing along world -Z (Godot's documented forward axis).
	var node := Node3D.new()
	node.basis = Basis.looking_at(Vector3(0.0, 0.0, -10.0), Vector3.UP)
	var forward := -node.transform.basis.z
	if forward.dot(Vector3(0.0, 0.0, -1.0)) > 0.99:
		print("PASS  probe1: forward axis is -Z")
	else:
		print("FAIL  probe1: forward axis is not -Z (basis.z=%s)" % [node.transform.basis.z])
		failures += 1
	node.free()

	# Probe 2 — rotation sign around RIGHT.
	# A positive angle around the local RIGHT axis should lift the nose.
	var jet := Node3D.new()
	jet.rotate_object_local(Vector3.RIGHT, 0.5)
	var nose := -jet.transform.basis.z
	if nose.y > 0.0:
		print("PASS  probe2: positive rotation around RIGHT lifts the nose")
	else:
		print("FAIL  probe2: positive rotation around RIGHT dips the nose")
		failures += 1
	jet.free()

	print("RESULT  %d probe(s) failed" % failures)
	quit(1 if failures > 0 else 0)