extends RefCounted
## Costume plates only. Each profile is baked to a single shared, vertex-coloured mesh.
## Local +Z faces the player. Keep the visor, blade arm and ground tells unobstructed.

static var _cache: Dictionary = {}
static var _ink: StandardMaterial3D

static func dress(torso: Node3D, profile: String) -> void:
	if not _cache.has(profile):
		_cache[profile] = _bake(profile)
	var costume := MeshInstance3D.new()
	costume.name = "ForgedCostume"
	costume.mesh = _cache[profile]
	torso.add_child(costume)

static func _bake(profile: String) -> ArrayMesh:
	if not _ink:
		_ink = StandardMaterial3D.new()
		_ink.vertex_color_use_as_albedo = true
		_ink.roughness = 0.83
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_material(_ink)
	match profile:
		"ranged":
			# Kite courier: two swept-back vanes, ivory cowl and a navy split coat.
			for sign_x in [-1, 1]:
				_plate(s, [Vector2(.19,1.03),Vector2(.49,1.15),Vector2(.73,1.82),Vector2(.31,1.58)], -.25,-.10, "529a9c",sign_x)
				_plate(s, [Vector2(.24,1.12),Vector2(.39,1.32),Vector2(.62,1.66),Vector2(.40,1.49)], -.10,-.08,"ecd69a",sign_x)
				_plate(s,[Vector2(.03,.86),Vector2(.32,.94),Vector2(.44,.40),Vector2(.19,.51)],-.11,.24,"38516c",sign_x)
			_plate(s,[Vector2(-.27,1.47),Vector2(-.21,1.63),Vector2(.10,1.77),Vector2(.25,1.56),Vector2(.17,1.48)],-.20,.235,"e0ceaa")
		"breaker":
			# Anvil silhouette: blunt double pauldrons, broad gorget and block apron.
			for sign_x in [-1,1]:
				_plate(s,[Vector2(.30,1.13),Vector2(.30,1.43),Vector2(.59,1.46),Vector2(.70,1.29),Vector2(.56,1.10)],-.21,.22,"817eaa",sign_x)
				_plate(s,[Vector2(.33,1.35),Vector2(.55,1.39),Vector2(.61,1.32),Vector2(.35,1.28)],.22,.24,"bcb8ca",sign_x)
			_plate(s,[Vector2(-.32,.94),Vector2(.32,.94),Vector2(.23,.49),Vector2(-.22,.49)],-.07,.265,"5d5878")
			_plate(s,[Vector2(-.23,1.42),Vector2(.23,1.42),Vector2(.17,1.25),Vector2(-.13,1.22)],.07,.24,"b1a4a5")
		"forge_warden":
			# Broken solar crown, hanging cuirass and scalloped ceremonial war mantle.
			for sign_x in [-1,1]:
				_plate(s,[Vector2(.07,1.59),Vector2(.14,1.79),Vector2(.45,1.99),Vector2(.35,1.70),Vector2(.21,1.52)],-.18,.12,"dfa961",sign_x)
				_plate(s,[Vector2(.32,1.28),Vector2(.42,1.45),Vector2(.72,1.52),Vector2(.83,1.38),Vector2(.66,1.16)],-.25,.22,"a45d51",sign_x)
				_plate(s,[Vector2(.24,1.26),Vector2(.66,1.32),Vector2(.69,.67),Vector2(.51,.76),Vector2(.32,.91)],-.36,-.21,"783e59",sign_x)
				_plate(s,[Vector2(.035,.91),Vector2(.34,.99),Vector2(.29,.53),Vector2(.10,.36)],-.10,.29,"c18154",sign_x)
			_plate(s,[Vector2(-.09,1.63),Vector2(0,1.94),Vector2(.09,1.63),Vector2(0,1.54)],-.10,.17,"f1cc84")
		_:
			# Sweep duelist: one long shoulder pennant and a swept-back crest, never a shield.
			_plate(s,[Vector2(-.49,1.02),Vector2(-.57,1.29),Vector2(-.34,1.40),Vector2(-.17,1.21),Vector2(-.25,1.05)],-.16,.22,"c7745b")
			_plate(s,[Vector2(-.46,1.18),Vector2(-.22,1.13),Vector2(-.34,.70),Vector2(-.57,.49)],-.20,-.10,"914458")
			_plate(s,[Vector2(-.16,1.54),Vector2(-.31,1.84),Vector2(-.07,1.74),Vector2(.15,1.56)],-.20,.14,"e0a168")
			_plate(s,[Vector2(-.30,1.12),Vector2(.22,.98),Vector2(.26,.84),Vector2(-.20,.97)],.21,.25,"ddba8c")
	return s.commit()

## Build a closed bevelled prism, orienting each triangle to its outward normal.
static func _plate(s: SurfaceTool, polygon: Array, back: float, front: float, hex: String, mirror_x := 1) -> void:
	var center := Vector2.ZERO
	var points: Array[Vector2] = []
	for raw: Vector2 in polygon:
		var p := Vector2(raw.x * mirror_x,raw.y)
		points.append(p)
		center += p
	center /= points.size()
	var color := Color(hex).srgb_to_linear()
	var shoulder := lerpf(back, front, .60)
	for i in points.size():
		var a := points[i]
		var b := points[(i+1)%points.size()]
		var ai := a.lerp(center,.13)
		var bi := b.lerp(center,.13)
		var af := Vector3(ai.x,ai.y,front)
		var bf := Vector3(bi.x,bi.y,front)
		var ar := Vector3(a.x,a.y,shoulder)
		var br := Vector3(b.x,b.y,shoulder)
		var ab := Vector3(a.x,a.y,back)
		var bb := Vector3(b.x,b.y,back)
		var outside := Vector3((a.x+b.x)/2-center.x,(a.y+b.y)/2-center.y,0)
		_tri(s, Vector3(center.x,center.y,front),af,bf,Vector3.BACK,color)
		_tri(s, af,ar,br,outside+Vector3.BACK,color.lightened(.08))
		_tri(s, af,br,bf,outside+Vector3.BACK,color.lightened(.08))
		_tri(s, ar,ab,bb,outside,color.darkened(.22))
		_tri(s, ar,bb,br,outside,color.darkened(.22))
		_tri(s, Vector3(center.x,center.y,back),bb,ab,Vector3.FORWARD,color.darkened(.15))

static func _tri(s: SurfaceTool, a: Vector3,b: Vector3,c: Vector3,outward: Vector3,color: Color) -> void:
	var n := (c-a).cross(b-a).normalized()
	if n.dot(outward)<0:
		var swap := c
		c = b
		b = swap
		n = -n
	for vertex in [a,b,c]:
		s.set_color(color)
		s.set_normal(n)
		s.add_vertex(vertex)
