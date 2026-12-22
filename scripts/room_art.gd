extends RefCounted
## Original silhouette kit for Parallax Forge. Each room is baked into two
## static mesh surfaces (lit facets + unlit enamel). No lights, textures,
## colliders, alpha sorting, animated nodes or per-frame work.
var shell := SurfaceTool.new()
var enamel := SurfaceTool.new()

static func install(parent: Node3D, room: int, flank: float) -> void:
	var builder = new()
	builder._bake(parent, room, flank)

func _bake(parent: Node3D, room: int, flank: float) -> void:
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	enamel.begin(Mesh.PRIMITIVE_TRIANGLES)
	_paving(room)
	match room:
		1: _kiln()
		2: _relay()
		3: _crown()
		4: _quarry(flank)
		_: return
	for st: SurfaceTool in [shell, enamel]:
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 0.94
		# The banners and their backing are drawn from either side.
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		if st == enamel:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		st.set_material(mat)
	var mesh := shell.commit()
	enamel.commit(mesh)
	var node := MeshInstance3D.new()
	node.name = "RoomSilhouette"
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)

# Clockwise as seen from the outer face (Godot uses clockwise front faces).
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	st.set_normal(n)
	st.set_color(col)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_tri(st, a, b, c, col)
	_tri(st, a, c, d, col)

# Capped polygonal segment; caps are triangle fans rather than billboards.
func _shaft(a: Vector3, b: Vector3, r0: float, r1: float, col: Color, n := 7, lit := true) -> void:
	var st := shell if lit else enamel
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.RIGHT if absf(axis.x) < 0.85 else Vector3.FORWARD).normalized()
	var v := axis.cross(u)
	for j in range(n):
		var theta := TAU * float(j) / n
		var next := TAU * float(j + 1) / n
		var p := u * cos(theta) + v * sin(theta)
		var q := u * cos(next) + v * sin(next)
		var tint := col.darkened([0.0, 0.055, 0.13][j % 3])
		_face(st, a+p*r0, b+p*r1, b+q*r1, a+q*r0, tint)
		_tri(st, a, a+p*r0, a+q*r0, col)
		_tri(st, b, b+q*r1, b+p*r1, col)

# An extruded planar silhouette in x/y. Points are ordered around convex
# outlines; unlike decal planes the bevel has volume as the player orbits.
func _plate(o: Vector3, points: PackedVector2Array, depth: float, col: Color, lit := true) -> void:
	var st := shell if lit else enamel
	var pts := PackedVector3Array()
	var middle := Vector3.ZERO
	for p in points:
		var v := o + Vector3(p.x, p.y, 0)
		pts.append(v)
		middle += v
	middle /= pts.size()
	var back := Vector3(0, 0, -depth)
	for i in range(pts.size()):
		var a := pts[i]
		var b := pts[(i+1) % pts.size()]
		_tri(st, middle, b, a, col)
		_face(st, a, b, b+back, a+back, col.darkened(0.27))
		_tri(st, middle+back, a+back, b+back, col.darkened(0.2))

func _ring(o: Vector3, rx: float, ry: float, width: float, col: Color, start: float, sweep: float, n: int, lit := true) -> void:
	for j in range(n):
		var a := start + sweep * float(j) / n
		var b := start + sweep * float(j + 1) / n
		var p := Vector2(cos(a), sin(a))
		var q := Vector2(cos(b), sin(b))
		var r := Vector2(rx, ry)
		var inner := r - Vector2.ONE * width
		_plate(o, PackedVector2Array([p*inner, p*r, q*r, q*inner]), width * 0.8, col, lit)

func _shard(o: Vector3, width: float, height: float, lean: float, col: Color) -> void:
	var knee := o + Vector3(lean * 0.27, height * 0.55, -0.1)
	_shaft(o, knee, width, width * 0.64, col, 5)
	_shaft(knee, o + Vector3(lean, height, -0.20), width * 0.64, 0.025, col.lightened(0.08), 5)

# Larger shapes on the outside lanes read in motion without covering the
# reticle, floor seals or collision cover. Below the existing floor marks.
func _paving(room: int) -> void:
	var palette := [Color("#49353e"), Color("#324451"), Color("#443e4b"), Color("#48423c")]
	var accent: Color = palette[clampi(room-1, 0, 3)]
	# Layer a pair of cut-stone terraces behind the skyline. Low contrast
	# separates the moving actors, architectural silhouette and distant land.
	for side: float in [-1.0, 1.0]:
		for i in range(5):
			var x := side*(5.0+i*4.4)
			var y := float([2,4,1,3,2][(i+room)%5])
			var ridge := PackedVector2Array([Vector2(-4.6,-1.0),Vector2(4.6,-1.0),Vector2(3.6,y*0.52),Vector2(0.7,y),Vector2(-2.6,y*0.76)])
			_plate(Vector3(x,-0.5,-24.0-i*0.24),ridge,1.4,accent.darkened(0.22))
		for i in range(5):
			var z := -6.65+i*2.8
			var inner := [6.65,7.0,7.9,7.4][clampi(room-1,0,3)] as float
			var bevel := 0.8 if room!=2 else 0.30
			var a := Vector3(side*inner,0.003,z+bevel)
			var b := Vector3(side*(inner+1.0),0.003,z+0.12)
			var c := Vector3(side*10.78,0.003,z+0.12)
			var d := Vector3(side*10.78,0.003,z+2.64)
			var e := Vector3(side*(inner+0.15),0.003,z+2.64)
			var tint := accent.darkened(0.06*(i%2))
			# Normal is up on both mirrored banks.
			if side>0:
				_tri(shell,a,b,c,tint); _face(shell,a,c,d,e,tint)
			else:
				_tri(shell,c,b,a,tint); _face(shell,e,d,c,a,tint)

func _kiln() -> void:
	var soot := Color("#533346")
	var clay := Color("#b65d4e")
	var sun := Color("#eb9566")
	# A cracked furnace mouth under a copper hood, fed by unequal chimneys.
	var hearth := Vector3(0, 2.05, -13.0)
	_plate(hearth, PackedVector2Array([Vector2(-3.4,-2.4),Vector2(3.4,-2.4),Vector2(3.4,0.2),Vector2(2.1,2.0),Vector2(-2.1,2.0),Vector2(-3.4,0.2)]), 2.2, soot)
	_ring(hearth+Vector3(0,0,0.12), 2.15, 1.65, 0.55, clay, 0, TAU, 10)
	_ring(hearth+Vector3(0,0,0.18), 1.54, 1.12, 0.16, sun, 0.13, TAU*0.90, 10, false)
	for i in range(3):
		var x := float(i-1) * 0.62
		_shaft(hearth+Vector3(x,-0.72,0.25), hearth+Vector3(x+0.12,0.70,0.25), 0.12, 0.12, soot, 4)
	for side: float in [-1.0, 1.0]:
		for i in range(3):
			var x := side*(5.0+2.1*i)
			var h := 7.5-i*1.3+(0.9 if side>0 else 0.0)
			var base := Vector3(x,-0.5,-12.3-0.6*(i%2))
			var top := base+Vector3(side*0.7,h,0)
			_shaft(base,top,1.10,0.77,clay if i==1 else soot,7)
			_shaft(top-Vector3.UP*0.45,top+Vector3.UP*0.06,0.93,0.93,clay,7)
			_shaft(top+Vector3.UP*0.065,top+Vector3.UP*0.09,0.64,0.64,sun,7,false)
		# Long pressed-metal braces connect the furnaces rather than floating.
		_shaft(Vector3(side*3.0,1.6,-12),Vector3(side*5.4,4.7,-12.5),0.25,0.32,clay,5)

func _relay() -> void:
	var deep := Color("#284851")
	var shell_col := Color("#61908e")
	var band := Color("#86c8bf")
	# Two listening dishes lean inward; their negative space is deliberately
	# open behind the caster, unlike a wall of bright screens.
	for side: float in [-1.0,1.0]:
		var o := Vector3(6.0*side,4.05,-11.35)
		_shaft(Vector3(7.2*side,-0.4,-12),o,0.95,0.47,deep,6)
		_ring(o,2.05,2.38,0.36,shell_col,-PI*0.78,PI*1.78,14)
		_ring(o+Vector3(0,0,0.06),1.58,1.84,0.09,band,-PI*0.62,PI*1.42,12,false)
		for j in range(3):
			var a := -PI/2 + j*TAU/3
			_shaft(o+Vector3(0,0,0.25),o+Vector3(cos(a)*1.63,sin(a)*1.88,0),0.09,0.13,shell_col,4)
		_shaft(o,o+Vector3(0.38*side,0.54,1.4),0.24,0.11,band,6)
		for i in range(3):
			var x := side*(9.7+i*0.82)
			_shard(Vector3(x,-0.45,-13+i*0.3),0.48,3.35+i*0.77,side*0.60,deep)

func _crown() -> void:
	var basalt := Color("#524355")
	var plum := Color("#865668")
	var brass := Color("#cc9b6b")
	var bone := Color("#e5bd87")
	var o := Vector3(0.0,4.45,-13.2)
	# Broken coronation dial. The seated dark disc and split halo frame the
	# boss without animated highlights competing with the blade.
	_shaft(o+Vector3(0,0,-0.65),o,2.3,2.3,basalt,16)
	_ring(o+Vector3(0,0,0.10),3.15,3.15,0.38,brass,-0.32,PI*0.96,12)
	_ring(o+Vector3(0,0,0.10),3.15,3.15,0.38,brass,PI*0.96,PI*0.80,10)
	for i in range(7):
		var a := PI*float(i+1)/8.0
		var v := Vector3(cos(a),sin(a),0)
		_shaft(o+v*3.21,o+v*(4.05+0.5*float(i%2)),0.19,0.025,bone,4)
	for side: float in [-1.0,1.0]:
		for i in range(3):
			var x := side*(5.3+i*2.2)
			_shard(Vector3(x,-0.3,-11.8-i*0.60),1.0,4.2+i*0.97,side*(0.55+i*0.26),basalt)
		var flag := Vector3(side*6.35,5.8,-10.85)
		_plate(flag,PackedVector2Array([Vector2(-0.72,-3),Vector2(0,-2.52),Vector2(0.72,-2.05),Vector2(0.72,0),Vector2(-0.72,0)]),0.11,plum)
		_ring(flag+Vector3(0,-0.82,0.035),0.36,0.36,0.085,bone,0,TAU,4,false)

func _quarry(flank: float) -> void:
	var rust := Color("#946c55")
	var ochre := Color("#ce9958")
	var iron := Color("#374554")
	# A counterweighted ore hoist over a hanging bucket. Independent of
	# the combat-lane variant; the skyline mirrors the optional seeded route.
	var foot := Vector3(-5.7*flank,-0.45,-11.7)
	var shoulder := foot+Vector3(0,5.1,0)
	var beak := shoulder+Vector3(7.3*flank,1.04,0)
	_shaft(foot,shoulder,1.2,0.67,iron,6)
	_shaft(shoulder-Vector3(1.7*flank,0.65,0),beak,0.29,0.21,ochre,4)
	var peak := shoulder+Vector3(-0.5*flank,2.6,0)
	_shaft(shoulder,peak,0.23,0.22,rust,4)
	_shaft(peak,beak,0.09,0.08,rust,4)
	var cable_end := beak-Vector3.UP*2.15
	_shaft(beak,cable_end,0.043,0.043,ochre,5)
	_shaft(cable_end-Vector3.UP*0.95,cable_end,0.68,1.0,rust,6)
	_shaft(cable_end,cable_end+Vector3.UP*0.13,1.02,1.02,ochre,6)
	for i in range(6):
		var x := (5.0+i*1.01)*flank
		_shard(Vector3(x,-0.5,-11.8-(i%2)*0.88),0.88,2.4+(i%3)*1.08,flank*(-0.35+i*0.18),rust if i%3==0 else iron)
