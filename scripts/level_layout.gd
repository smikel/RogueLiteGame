extends RefCounted
## Room-local geometry only. Track the enclosure, lights and combat in the arena.

const ROOM_ART := preload("res://scripts/room_art.gd")
const INK := Color("#232139")
const STONE := Color("#433b59")
const EDGE := Color("#655473")
const COPPER := Color("#96604f")
const EMBER := Color("#fa9766")
const TEAL := Color("#63d0c7")
const WARM_FLOOR := Color("#634454")
const COOL_FLOOR := Color("#263b50")
const COOL_EDGE := Color("#4a6a7f")
const PALE_TEAL := Color("#a5dfd8")
const REWARD_ANCHOR := Vector3(0.0, 0.0, -4.85)
const FINISH_ANCHOR := Vector3(0.0, 0.0, -6.38)

## Reward and finish anchors are stored as layout-local positions on the
## returned node. Their floor seals remain inert until the arena enables them.
static func build(parent: Node3D, room_index: int, spur_flank: float = 1.0, spur_blades: bool = false) -> Node3D:
	var layout := Node3D.new()
	layout.name = "LevelLayout"
	parent.add_child(layout)
	var stone := _material(STONE)
	var ink := _material(INK)
	var edge := _material(EDGE)
	var copper := _material(COPPER)
	var ember := _material(EMBER, 0.24)
	var teal := _material(TEAL, 0.24)
	match room_index:
		1:
			layout.set_meta("title", "Ember Threshold")
			layout.set_meta("reward_anchor", REWARD_ANCHOR)
			var warm := _material(WARM_FLOOR)
			_entry(layout, 1.76, ink, copper, ember)
			_shrine(layout, REWARD_ANCHOR, "RewardShrine", warm, copper, ember)
			# A low split in the approach, not a shield against the ranged tell.
			var plinth := _obstacle(layout, "EmberPlinth", Vector2(0.15, -0.65),
				Vector3(1.90, 0.38, 1.10), false)
			_mesh(plinth, Vector3(0.0, -0.025, 0.0), Vector3(1.90, 0.33, 1.10), ink)
			_mesh(plinth, Vector3(0.0, 0.145, 0.0), Vector3(1.82, 0.09, 1.04), edge)
			_mesh(plinth, Vector3(0.0, 0.190, 0.0), Vector3(1.02, 0.01, 0.09), ember)
			# Warm inlaid arms split at the plinth and converge at the reward seal.
			for side in [-1.0, 1.0]:
				var sign_x := float(side)
				var x := 2.30 * sign_x
				_floor(layout, Vector2(x, 0.1), Vector2(0.13, 3.55), warm)
				_chevron(layout, Vector2(x, 0.95), copper)
				_chevron(layout, Vector2(x, -1.25), copper)
				_corner(layout, Vector2(x, -3.1), Vector2(-sign_x, 1.0), warm)
		2:
			layout.set_meta("title", "Twin Relays")
			layout.set_meta("finish_anchor", FINISH_ANCHOR)
			var cool := _material(COOL_FLOOR)
			var cool_edge := _material(COOL_EDGE)
			var pulse := _material(PALE_TEAL, 0.16)
			_entry(layout, 2.46, cool, cool_edge, teal)
			_shrine(layout, FINISH_ANCHOR, "FinishSeal", cool, cool_edge, pulse)
			# Staggered off the spawn lines. Run between them or loop behind
			# either wing to make the bolt caster move before you re-engage.
			_relay(layout, "WestRelay", Vector2(-4.90, 0.10),
				Vector3(2.15, 1.18, 1.15), [ink, cool, cool_edge, teal])
			_relay(layout, "EastRelay", Vector2(5.25, 1.20),
				Vector3(2.20, 1.18, 1.25), [ink, stone, edge, ember])
			# Both flanks loop back past the cover; the direct central route
			# deliberately stays plain, exposed and free of props.
			for side in [-1.0, 1.0]:
				var x := 7.6 * float(side)
				for end in [-1.0, 1.0]:
					var z := 4.30 * float(end)
					_corner(layout, Vector2(x, z), Vector2(-float(side), -float(end)), cool_edge)
				_floor(layout, Vector2(x, 0.0), Vector2(0.10, 5.80), cool)
				_rail(layout, Vector2(x, 0.0), cool_edge)
		3:
			_boss_chamber(layout, ink)
		4:
			layout.set_meta("title", "Iron Spur")
			layout.set_meta("finish_anchor", FINISH_ANCHOR)
			var iron := _material(Color("#4b433a"))
			var gold := _material(Color("#e2b658"), 0.23)
			_entry(layout, 2.46, iron, copper, gold)
			_shrine(layout, FINISH_ANCHOR, "FinishSeal", iron, copper, gold)
			# One offset cover bar creates a sheltered approach and an open duelling lane.
			_relay(layout, "IronScreen", Vector2(-3.0 * spur_flank, -1.20),
				Vector3(2.25 if spur_blades else 3.75, 1.35, 0.78), [ink, iron, copper, gold])
			if spur_blades:
				# A squat obstacle narrows the second lane without sealing it.
				_relay(layout, "IronButtress", Vector2(2.65 * spur_flank, -3.2),
					Vector3(1.05, 0.80, 1.25), [ink, iron, copper, gold])
			for offset in [-0.65, 0.65]:
				_floor(layout, Vector2(2.0 * spur_flank + offset, -1.9), Vector2(0.16, 4.35), copper)
	ROOM_ART.install(layout, room_index, spur_flank)
	return layout


static func _boss_chamber(layout: Node3D, ink: StandardMaterial3D) -> void:
	layout.set_meta("title", "Crown Chamber")
	layout.set_meta("finish_anchor", FINISH_ANCHOR)
	var slate := _material(Color("#2c3440"))
	var scribe := _material(Color("#76737c"))
	var bronze := _material(Color("#a38d70"))
	var beacon := _material(Color("#e7ceb1"), 0.22)
	_entry(layout, 3.06, ink, bronze, scribe)

	# A flat, unlit duelling floor keeps attack cues visually dominant.
	# The crown line leaves a broad uninterrupted lane to either side.
	var dais := MeshInstance3D.new()
	dais.name = "OctagonalDuelFloor"
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 8
	mesh.rings = 0
	mesh.top_radius = 6.1
	mesh.bottom_radius = 6.1
	mesh.height = 0.010
	dais.mesh = mesh
	dais.position.y = 0.010
	dais.scale.x = 1.25
	dais.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dais.material_override = slate
	layout.add_child(dais)
	for i in range(8):
		var angle := float(i) * TAU / 8.0
		var after := float(i + 1) * TAU / 8.0
		var a := Vector2(sin(angle) * 7.58, cos(angle) * 6.04)
		var b := Vector2(sin(after) * 7.58, cos(after) * 6.04)
		_engrave(layout, a.lerp(b, 0.055), a.lerp(b, 0.945), scribe)
		_floor(layout, a, Vector2(0.17, 0.17), bronze, 0.024).rotation.y = PI / 4.0

	# Split crown uprights frame the boss; all their geometry lives past
	# the north wall and cannot steal movement or camera space.
	for side in [-1.0, 1.0]:
		var x := float(side) * 5.65
		_mesh(layout, Vector3(x, 0.45, -8.59), Vector3(1.45, 0.9, 1.18), ink)
		_mesh(layout, Vector3(x, 1.53, -8.59), Vector3(0.95, 2.00, 0.88), slate)
		_mesh(layout, Vector3(x, 2.55, -8.59), Vector3(1.25, 0.18, 1.08), scribe)
		_mesh(layout, Vector3(x - float(side) * 0.28, 2.93, -8.59),
			Vector3(0.39, 0.64, 0.74), bronze)
		_mesh(layout, Vector3(x, 1.56, -8.14), Vector3(0.18, 1.30, 0.040), beacon)
	_shrine(layout, FINISH_ANCHOR, "FinishSeal", slate, bronze, beacon)


static func _engrave(parent: Node3D, a: Vector2, b: Vector2,
		mat: StandardMaterial3D) -> void:
	var delta := b - a
	var mark := _floor(parent, (a + b) * 0.5, Vector2(0.055, delta.length()), mat, 0.021)
	mark.rotation.y = atan2(delta.x, delta.y)


static func _obstacle(parent: Node3D, label: String, xz: Vector2, size: Vector3,
		cover: bool) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.position = Vector3(xz.x, size.y * 0.5, xz.y)
	body.collision_layer = 5 if cover else 1
	body.collision_mask = 0
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	body.add_child(collider)
	body.add_to_group("arena_obstacle")
	if cover:
		body.add_to_group("arena_cover")
	parent.add_child(body)
	return body


static func _relay(parent: Node3D, label: String, xz: Vector2, size: Vector3,
		materials: Array[StandardMaterial3D]) -> void:
	var body := _obstacle(parent, label, xz, size, true)
	# Bright breadth and dark feet read as solid cover from either side.
	# This waist-high silhouette matches the physical box: no false gaps.
	_floor(parent, xz, Vector2(size.x + 0.32, size.z + 0.32), materials[0])
	_floor(parent, xz + Vector2(0.0, size.z * 0.5 + 0.19),
		Vector2(size.x * 0.73, 0.070), materials[2], 0.024)
	_floor(parent, xz - Vector2(0.0, size.z * 0.5 + 0.19),
		Vector2(size.x * 0.73, 0.070), materials[2], 0.024)
	_mesh(body, Vector3(0.0, -0.53, 0.0), Vector3(size.x, 0.12, size.z), materials[0])
	_mesh(body, Vector3(0.0, -0.015, 0.0),
		Vector3(size.x - 0.04, 0.93, size.z - 0.04), materials[1])
	_mesh(body, Vector3(0.0, 0.52, 0.0),
		Vector3(size.x, 0.14, size.z), materials[2])
	_mesh(body, Vector3(0.0, 0.591, 0.0),
		Vector3(size.x * 0.72, 0.016, 0.081), materials[3])
	for face in [-1.0, 1.0]:
		var z := (size.z * 0.5) * float(face)
		_mesh(body, Vector3(0.0, 0.13, z), Vector3(1.34, 0.22, 0.032), materials[0])
		_mesh(body, Vector3(0.0, 0.13, z + 0.021 * float(face)),
			Vector3(1.09, 0.045, 0.016), materials[3])
		for end in [-1.0, 1.0]:
			_mesh(body, Vector3(float(end) * (size.x * 0.5 - 0.14), -0.025, z),
				Vector3(0.15, 0.95, 0.040), materials[2])


static func _chevron(parent: Node3D, xz: Vector2, mat: StandardMaterial3D) -> void:
	for side in [-1.0, 1.0]:
		var sign_x := float(side)
		var arm := _floor(parent, Vector2(xz.x + 0.12 * sign_x, xz.y),
			Vector2(0.055, 0.33), mat, 0.022)
		arm.rotation.y = sign_x * 0.78


static func _rail(parent: Node3D, xz: Vector2, mat: StandardMaterial3D) -> void:
	for i in range(-1, 2):
		_floor(parent, Vector2(xz.x, xz.y + float(i) * 0.9),
			Vector2(0.07, 0.46), mat, 0.022)


static func _entry(parent: Node3D, offset: float, ink: StandardMaterial3D,
		accent: StandardMaterial3D, glow: StandardMaterial3D) -> void:
	var entry := Node3D.new()
	entry.name = "EntryThreshold"
	entry.position.z = 5.88
	parent.add_child(entry)
	# An inlaid sill signals the arrival side without blocking the camera boom.
	_floor(entry, Vector2.ZERO, Vector2(offset * 2.0 + 0.5, 0.58), ink)
	_floor(entry, Vector2(0.0, -0.27), Vector2(offset * 2.0 + 0.5, 0.065), accent, 0.024)
	_floor(entry, Vector2(0.0, 0.27), Vector2(offset * 2.0 + 0.5, 0.065), accent, 0.024)
	for side in [-1.0, 1.0]:
		var x := offset * float(side)
		for slat in range(3):
			_floor(entry, Vector2(x, -0.19 + float(slat) * 0.19),
				Vector2(0.35, 0.045), glow, 0.026)
		# Architectural hints outside the boundary, not pass-through scenery.
		_mesh(entry, Vector3(x, 0.88, 2.05), Vector3(0.46, 1.76, 0.52), ink)
		_mesh(entry, Vector3(x, 1.76, 2.05), Vector3(0.60, 0.12, 0.66), accent)
		_mesh(entry, Vector3(x, 1.21, 1.78), Vector3(0.17, 0.48, 0.033), glow)


static func _shrine(parent: Node3D, anchor: Vector3, label: String, stone: StandardMaterial3D,
		edge: StandardMaterial3D, glow: StandardMaterial3D) -> void:
	var shrine := Node3D.new()
	shrine.name = label
	shrine.position = anchor
	parent.add_child(shrine)
	# A flat landing seal lets players walk across even when the reward is locked.
	var plate := _floor(shrine, Vector2.ZERO, Vector2(1.54, 1.54), stone)
	plate.rotation.y = PI / 4.0
	var rims := Node3D.new()
	rims.rotation.y = PI / 4.0
	shrine.add_child(rims)
	for sign_axis in [-1.0, 1.0]:
		var offset := 0.65 * float(sign_axis)
		_floor(rims, Vector2(offset, 0), Vector2(0.040, 1.34), edge, 0.025)
		_floor(rims, Vector2(0, offset), Vector2(1.34, 0.040), edge, 0.027)
	var sigil := _floor(shrine, Vector2.ZERO, Vector2(0.37, 0.37), edge, 0.033)
	sigil.rotation.y = PI / 4.0
	var awake := Node3D.new()
	awake.name = "Awakened"
	awake.hide()
	shrine.add_child(awake)
	var core := _floor(awake, Vector2.ZERO, Vector2(0.33, 0.33), glow, 0.042)
	core.rotation.y = PI / 4.0
	for i in range(4):
		var angle := float(i) * PI / 2.0
		var spoke := _floor(awake, Vector2(sin(angle), cos(angle)) * 0.43,
			Vector2(0.090, 0.18), glow, 0.039)
		spoke.rotation.y = angle


static func _floor(parent: Node3D, xz: Vector2, size: Vector2, mat: StandardMaterial3D,
		height: float = 0.012) -> MeshInstance3D:
	var pad := _mesh(parent, Vector3(xz.x, height, xz.y), Vector3(size.x, 0.012, size.y), mat)
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return pad


static func _corner(parent: Node3D, xz: Vector2, toward: Vector2,
		mat: StandardMaterial3D) -> void:
	_floor(parent, xz + Vector2(toward.x * 0.33, 0), Vector2(0.70, 0.070), mat)
	_floor(parent, xz + Vector2(0, toward.y * 0.33), Vector2(0.070, 0.70), mat, 0.014)


static func _material(color: Color, glow: float = 0.0) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = 0.87
	if glow > 0.0:
		result.emission_enabled = true
		result.emission = color
		result.emission_energy_multiplier = glow
	return result


static func _mesh(parent: Node3D, pos: Vector3, size: Vector3,
		mat: StandardMaterial3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	parent.add_child(node)
	return node
