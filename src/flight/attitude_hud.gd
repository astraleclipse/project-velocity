extends Control
## Project Velocity — M2b feedback: horizon/attitude indicator.
##
## A classic round attitude indicator drawn procedurally in _draw():
##   - the horizon line + pitch ladder rotate with the aircraft's bank,
##   - the bank scale ticks are fixed to the instrument case,
##   - a rotating pointer (and the fixed wing reference) read the bank,
##   - the horizon sinks/rises with nose-up/nose-down pitch.
##
## All attitude values come from the player's flight model:
## get_bank() (+ = right roll) and get_pitch_deg() (+ = nose up).

const SKY := Color(0.28, 0.50, 0.85, 0.92)
const GROUND := Color(0.45, 0.34, 0.22, 0.92)
const HORIZON := Color(0.95, 0.97, 1.00, 0.90)
const TICK := Color(1.00, 1.00, 1.00, 0.80)
const WING := Color(1.00, 0.62, 0.15)
const POINTER := Color(1.00, 0.72, 0.20, 0.95)
const BACKDROP := Color(0.03, 0.05, 0.09, 0.60)
const RIM := Color(1.00, 1.00, 1.00, 0.28)

@export_node_path("Node3D") var jet_path: NodePath = NodePath("../../Player")

var _jet: Node3D


func _ready() -> void:
	_jet = get_node_or_null(jet_path)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 12.0
	if r <= 0.0:
		return
	var bank := 0.0
	var pitch := 0.0
	if is_instance_valid(_jet):
		bank = _jet.get_bank()
		pitch = _jet.get_pitch_deg()
	# Horizon offset in the rotated frame: nose-up pushes the horizon down.
	var py := clampf(pitch * (r * 0.0105), -(r - 2.0), r - 2.0)

	draw_circle(c, r + 4.0, BACKDROP)
	# Rotated frame: everything drawn here is aligned with the horizon.
	draw_set_transform(c, deg_to_rad(bank), Vector2.ONE)
	_draw_horizon_local(r, py)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_overlay_fixed(c, r, bank)


## Horizon line, sky/ground halves and the pitch ladder, drawn in the
## bank-rotated frame (horizon line sits at local y = py).
func _draw_horizon_local(r: float, py: float) -> void:
	var h := sqrt(maxf(0.0, r * r - py * py))
	var alpha := atan2(py, h) if h > 0.0 else 0.0
	var ground := PackedVector2Array([Vector2(h, py)])
	var sky := PackedVector2Array([Vector2(-h, py)])
	var n := 48
	for i in range(n + 1):
		var t := lerpf(alpha, PI - alpha, float(i) / float(n))
		ground.append(Vector2(cos(t), sin(t)) * r)
	for i in range(n + 1):
		var t := lerpf(PI - alpha, TAU + alpha, float(i) / float(n))
		sky.append(Vector2(cos(t), sin(t)) * r)
	draw_colored_polygon(ground, GROUND)
	draw_colored_polygon(sky, SKY)
	draw_line(Vector2(-r, py), Vector2(r, py), HORIZON, 2.0)
	# Pitch ladder ticks, parallel to the horizon, labelled with their angle.
	var font := ThemeDB.fallback_font
	var k := r * 0.0105
	for p_deg in [-30.0, -20.0, -10.0, 10.0, 20.0, 30.0]:
		var y: float = py - p_deg * k
		if absf(y) > r * 0.92:
			continue
		var w := r * (0.13 if absf(p_deg) == 10.0 else (0.21 if absf(p_deg) == 20.0 else 0.29))
		draw_line(Vector2(-w, y), Vector2(w, y), TICK, 1.5)
		draw_string(font, Vector2(w + 5.0, y + 5.0), str(int(absf(p_deg))),
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13.0, Color(1.0, 1.0, 1.0, 0.60))


## Fixed-to-the-case overlay: bank scale ticks, the rotating bank pointer,
## the rim, and the level aircraft wing reference.
func _draw_overlay_fixed(c: Vector2, r: float, bank: float) -> void:
	for b in [10.0, 20.0, 30.0, 45.0, 60.0]:
		for s in [1.0, -1.0]:
			var a: float = -PI * 0.5 + deg_to_rad(b) * s
			var dir := Vector2(cos(a), sin(a))
			draw_line(c + dir * (r - 9.0), c + dir * (r - 1.0), TICK, 2.0)
	var pa := -PI * 0.5 + deg_to_rad(bank)
	var pdir := Vector2(cos(pa), sin(pa))
	draw_colored_polygon(PackedVector2Array([
			c + pdir * (r - 2.0),
			c + pdir.rotated(-0.16) * (r - 11.0),
			c + pdir.rotated(0.16) * (r - 11.0)]),
			POINTER)
	var ring := PackedVector2Array()
	for i in range(65):
		var t := TAU * float(i) / 64.0
		ring.append(c + Vector2(cos(t), sin(t)) * r)
	draw_polyline(ring, RIM, 1.5)
	draw_line(c + Vector2(-r * 0.46, 0.0), c + Vector2(-r * 0.14, 0.0), WING, 3.0)
	draw_line(c + Vector2(r * 0.14, 0.0), c + Vector2(r * 0.46, 0.0), WING, 3.0)