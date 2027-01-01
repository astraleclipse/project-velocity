extends Node3D
## Project Velocity — M2b aircraft restyle: the angular faceted stealth fighter.
##
## Replaces the graybox box-mesh aircraft with a hand-built low-poly model
## matching the style references: pointed nose spike, chined faceted hull,
## sharp swept delta wings, twin canted fins, twin engine pods with bright
## exhaust glow. Light silver-gray airframe with dark charcoal accent panels.
##
## The whole model is baked at runtime into two flat-shaded ArrayMeshes:
##   - the airframe (vertex-coloured: silver hull / charcoal accents)
##   - the exhaust glow (unshaded, so it stays at full brightness)
## Every face carries its own vertices and normals, which is what gives the
## faceted low-poly look. Face winding is auto-corrected against an explicit
## outward-normal hint, so the geometry can be authored as loose point lists.

# ---------------------------------------------------------------------------
# Palette (from the style references)
# ---------------------------------------------------------------------------

const SILVER := Color(0.78, 0.81, 0.86)        ## main airframe plating
const SILVER_SHADE := Color(0.60, 0.64, 0.70) ## shaded plating variant
const CHARCOAL := Color(0.15, 0.16, 0.19)      ## accent panels
const GLOW_CORE := Color(1.0, 0.72, 0.30)      ## engine exhaust core
const GLOW_HALO := Color(1.0, 0.45, 0.12, 0.35) ## soft halo around the exhaust

# ---------------------------------------------------------------------------
# Geometry authoring helpers
# ---------------------------------------------------------------------------

var _st: SurfaceTool
var _st_glow: SurfaceTool


func _ready() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_hull()
	_build_wings()
	_build_fins()
	_build_pods()
	_st_glow = SurfaceTool.new()
	_st_glow.begin(Mesh.PRIMITIVE_TRIANGLES)
	_build_glow()
	_install_meshes()


## Adds one flat-shaded polygon. `outward` is only a winding hint: the vertex
## order is flipped when needed so the face's computed normal matches it.
func _face(pts: Array, col: Color, outward: Vector3) -> void:
	var n: Vector3 = (pts[1] - pts[0]).cross(pts[2] - pts[0])
	if n.length_squared() < 1e-8:
		return
	if n.normalized().dot(outward) < 0.0:
		pts = pts.duplicate()
		pts.reverse()
	# Fan triangulation with per-triangle flat normals, so slightly non-planar
	# polygons (e.g. the dihedral wing skin) still shade facet-correctly.
	for i in range(1, pts.size() - 1):
		var tn: Vector3 = (pts[i] - pts[0]).cross(pts[i + 1] - pts[0]).normalized()
		_tri(pts[0], pts[i], pts[i + 1], col, tn)


func _tri(a: Vector3, b: Vector3, c: Vector3, col: Color, n: Vector3) -> void:
	for v in [a, b, c]:
		_st.set_color(col)
		_st.set_normal(n)
		_st.add_vertex(v)


func _tri_glow(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	# Glow quads are camera-facing-ish billboards; normals don't matter with
	# the unshaded material, but keep them sane anyway.
	var n := (b - a).cross(c - a)
	n = n.normalized() if n.length_squared() > 1e-8 else Vector3.FORWARD
	for v in [a, b, c]:
		_st_glow.set_color(col)
		_st_glow.set_normal(n)
		_st_glow.add_vertex(v)


func _quad_glow(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri_glow(a, b, c, col)
	_tri_glow(a, c, d, col)


## Radial outward hint for a hull face centred on `centroid`: the hull is
## roughly a loft around the x=0/y=0 axis, so pointing away from that axis
## is a good enough winding hint everywhere on the hull.
func _hull_hint(centroid: Vector3) -> Vector3:
	var radial := Vector3(centroid.x, centroid.y, 0.0)
	return radial.normalized() if radial.length_squared() > 1e-6 else Vector3.FORWARD


# ---------------------------------------------------------------------------
# Hull: a faceted loft of octagonal cross-sections, nose spike to tail
# ---------------------------------------------------------------------------

func _ring(z: float, rx: float, ry: float) -> Array:
	var pts: Array = []
	for k in range(8):
		var a := TAU * float(k) / 8.0
		pts.append(Vector3(rx * cos(a), ry * sin(a), z))
	return pts


func _build_hull() -> void:
	# Cross-sections: (z, half-width, half-height). The octagonal sections are
	# flattened diamonds, which reads as the chined stealth profile.
	var nose := Vector3(0.0, 0.0, -4.7) # pointed nose spike
	var rings: Array = [
		_ring(-3.5, 0.30, 0.17),
		_ring(-1.7, 0.66, 0.30),
		_ring(0.3, 0.98, 0.38),
		_ring(2.3, 0.80, 0.34),
		_ring(3.6, 0.56, 0.26),
	]
	# Nose spike: triangle fan from the tip onto the first ring.
	var r0: Array = rings[0]
	for k in range(8):
		var a: Vector3 = r0[k]
		var b: Vector3 = r0[(k + 1) % 8]
		var mid := (a + b + nose) / 3.0
		var col := CHARCOAL if k in [1, 2, 3] else SILVER # dark nose crown
		_face([a, b, nose], col, _hull_hint(mid))
	# Body bands between successive rings.
	for i in range(rings.size() - 1):
		var ra: Array = rings[i]
		var rb: Array = rings[i + 1]
		for k in range(8):
			var k2 := (k + 1) % 8
			var quad := [ra[k], ra[k2], rb[k2], rb[k]]
			var centroid := Vector3.ZERO
			for p in quad:
				centroid += p
			centroid /= quad.size()
			# Charcoal dorsal strip + tail band, silver elsewhere.
			var col := SILVER
			if _hull_hint(centroid).y > 0.55:
				col = CHARCOAL
			elif i == rings.size() - 2 and k in [2, 3, 4, 5]:
				col = SILVER_SHADE # shaded lower tail plates
			_face(quad, col, _hull_hint(centroid))


# ---------------------------------------------------------------------------
# Wings: sharp swept delta with a kinked leading edge, thin wedge section
# ---------------------------------------------------------------------------

func _build_wings() -> void:
	for side in [1.0, -1.0]:
		var s: float = side
		# Planform points (right wing; mirrored for the left).
		var root_le := Vector3(0.55 * s, 0.02, -1.35)
		var mid_le := Vector3(2.30 * s, 0.10, 0.55)
		var tip_le := Vector3(4.35 * s, 0.22, 1.75)
		var tip_te := Vector3(4.35 * s, 0.22, 2.35)
		var mid_te := Vector3(2.10 * s, 0.10, 2.30)
		var root_te := Vector3(0.55 * s, 0.02, 2.75)
		var plan := [root_le, mid_le, tip_le, tip_te, mid_te, root_te]
		var thick := 0.11
		var top: Array = []
		var bot: Array = []
		for p in plan:
			top.append(p + Vector3(0.0, thick * 0.5, 0.0))
			bot.append(p - Vector3(0.0, thick * 0.5, 0.0))
		# Top skin: silver-gray. Bottom skin: charcoal (visible in rolls).
		_face(top, SILVER, Vector3(0.0, 1.0, 0.0))
		_face(bot, CHARCOAL, Vector3(0.0, -1.0, 0.0))
		# Rim: thin edge strip around the planform, silver-gray.
		for i in range(plan.size()):
			var j := (i + 1) % plan.size()
			var outward: Vector3 = (top[i] - bot[i]).cross(top[j] - top[i]).normalized()
			_face([top[i], top[j], bot[j], bot[i]], SILVER_SHADE, outward)


# ---------------------------------------------------------------------------
# Fins: twin canted vertical stabilisers at the rear
# ---------------------------------------------------------------------------

func _build_fins() -> void:
	for side in [1.0, -1.0]:
		var s: float = side
		# A canted trapezoid plate: root on the hull shoulder, tip outboard-up.
		var root_f := Vector3(0.55 * s, 0.28, 1.90)
		var root_a := Vector3(0.55 * s, 0.28, 3.30)
		var tip_f := Vector3(1.55 * s, 1.30, 2.55)
		var tip_a := Vector3(1.55 * s, 1.30, 3.05)
		var plate := [root_f, root_a, tip_a, tip_f]
		var n: Vector3 = (plate[1] - plate[0]).cross(plate[2] - plate[0]).normalized()
		# Cant the plate outward: rotate around the z axis a little.
		var tilt := deg_to_rad(18.0) * s
		var m := Basis(Vector3.FORWARD, tilt)
		var canted: Array = []
		for p in plate:
			canted.append(m * p)
		_face(canted, SILVER, n)
		# Thin second skin so the fin reads as a plate, not a paper sheet.
		var off := Vector3(0.09 * s, 0.0, 0.0)
		var back: Array = []
		for p in canted:
			back.append(p + off)
		_face(back, SILVER_SHADE, -n)
		for i in range(canted.size()):
			var j := (i + 1) % canted.size()
			var edge_n: Vector3 = (canted[j] - canted[i]).cross(back[i] - canted[i]).normalized()
			_face([canted[i], canted[j], back[j], back[i]], CHARCOAL, edge_n)


# ---------------------------------------------------------------------------
# Engine pods: angular charcoal pods flanking the tail, exhaust glow behind
# ---------------------------------------------------------------------------

func _build_pods() -> void:
	for side in [1.0, -1.0]:
		var s: float = side
		var x := 0.92 * s
		# Hexagonal pod cross-section, lofted from z=0.9 to z=3.7.
		var front := _pod_ring(x, 0.95, 0.30)
		var back := _pod_ring(x, 3.70, 0.30)
		for k in range(6):
			var k2 := (k + 1) % 6
			var quad := [front[k], front[k2], back[k2], back[k]]
			var centroid := Vector3.ZERO
			for p in quad:
				centroid += p
			centroid /= quad.size()
			var col := CHARCOAL
			if absf(centroid.x - x) < 0.05 and centroid.y > 0.0:
				col = SILVER_SHADE # lit top spine of the pod
			_face(quad, col, Vector3(centroid.x - x, centroid.y, 0.0))
		# Pod front cap (intake face) and rear cap.
		_face(front.duplicate(), CHARCOAL, Vector3(0.0, 0.0, -1.0))
		_face(back.duplicate(), CHARCOAL, Vector3(0.0, 0.0, 1.0))


func _pod_ring(x: float, z: float, r: float) -> Array:
	var pts: Array = []
	for k in range(6):
		var a := TAU * float(k) / 6.0 + TAU / 12.0
		pts.append(Vector3(x + r * 0.55 * cos(a), r * sin(a), z))
	return pts


# ---------------------------------------------------------------------------
# Exhaust glow: bright billboard quads behind each pod
# ---------------------------------------------------------------------------

func _build_glow() -> void:
	for side in [1.0, -1.0]:
		var x: float = 0.92 * side
		var z := 3.78
		# Halo first (drawn under the core by depth order), then the core.
		_quad_glow(
			Vector3(x - 0.34, -0.26, z), Vector3(x + 0.34, -0.26, z),
			Vector3(x + 0.34, 0.26, z), Vector3(x - 0.34, 0.26, z),
			GLOW_HALO)
		_quad_glow(
			Vector3(x - 0.17, -0.13, z + 0.02), Vector3(x + 0.17, -0.13, z + 0.02),
			Vector3(x + 0.17, 0.13, z + 0.02), Vector3(x - 0.17, 0.13, z + 0.02),
			GLOW_CORE)


# ---------------------------------------------------------------------------
# Mesh assembly
# ---------------------------------------------------------------------------

func _install_meshes() -> void:
	# SurfaceTool#commit produces the fully assembled flat-shaded ArrayMesh.
	var hull := _st.commit()
	var glow_mesh := _st_glow.commit()
	var mat_hull := StandardMaterial3D.new()
	mat_hull.vertex_color_use_as_albedo = true
	mat_hull.metallic = 0.25
	mat_hull.roughness = 0.5
	var mat_glow := StandardMaterial3D.new()
	mat_glow.vertex_color_use_as_albedo = true
	mat_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi_hull := MeshInstance3D.new()
	mi_hull.name = "JetHull"
	mi_hull.mesh = hull
	mi_hull.material_override = mat_hull
	add_child(mi_hull)
	var mi_glow := MeshInstance3D.new()
	mi_glow.name = "JetGlow"
	mi_glow.mesh = glow_mesh
	mi_glow.material_override = mat_glow
	mi_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi_glow)