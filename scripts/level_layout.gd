extends RefCounted
## Room-local geometry only. Track the enclosure, lights and combat in the arena.

const INK := Color("#232139")
const STONE := Color("#433b59")
const EDGE := Color("#655473")
const COPPER := Color("#96604f")
const EMBER := Color("#fa9766")
const TEAL := Color("#63d0c7")

static func build(parent: Node3D, room_index: int) -> void:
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
			# A low split in the approach, not a shield against the ranged tell.
			var plinth := _obstacle(layout, "EmberPlinth", Vector2(0.15, -0.65),
				Vector3(1.90, 0.38, 1.10), false)
			_mesh(plinth, Vector3(0.0, -0.025, 0.0), Vector3(1.90, 0.33, 1.10), ink)
			_mesh(plinth, Vector3(0.0, 0.145, 0.0), Vector3(1.82, 0.09, 1.04), edge)
			_mesh(plinth, Vector3(0.0, 0.190, 0.0), Vector3(1.02, 0.01, 0.09), ember)
			for side in [-1.0, 1.0]:
				var x := 2.30 * float(side)
				_chevron(layout, Vector2(x, 0.10), ember)
				_chevron(layout, Vector2(x, -1.25), copper)
		2:
			layout.set_meta("title", "Twin Relays")
			# Staggered off the spawn lines. Run between them or loop behind
			# either wing to make the bolt caster move before you re-engage.
			_relay(layout, "WestRelay", Vector2(-4.90, 0.10),
				Vector3(2.15, 1.18, 1.15), [ink, stone, edge, teal])
			_relay(layout, "EastRelay", Vector2(5.25, 1.20),
				Vector3(2.20, 1.18, 1.25), [ink, stone, edge, ember])
			_rail(layout, Vector2(-7.45, 0.10), teal)
			_rail(layout, Vector2(7.80, 1.20), ember)
			_chevron(layout, Vector2(-1.4, -1.20), teal)
			_chevron(layout, Vector2(1.4, -1.20), ember)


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
	# Inset cap and continuous base: visually solid with no misleading gaps.
	_mesh(body, Vector3(0.0, -0.53, 0.0), Vector3(size.x, 0.12, size.z), materials[0])
	_mesh(body, Vector3(0.0, -0.015, 0.0),
		Vector3(size.x - 0.04, 0.93, size.z - 0.04), materials[1])
	_mesh(body, Vector3(0.0, 0.52, 0.0),
		Vector3(size.x, 0.14, size.z), materials[2])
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
		var arm := _mesh(parent, Vector3(xz.x + 0.12 * sign_x, 0.008, xz.y),
			Vector3(0.055, 0.012, 0.33), mat)
		arm.rotation.y = sign_x * 0.78


static func _rail(parent: Node3D, xz: Vector2, mat: StandardMaterial3D) -> void:
	for i in range(-1, 2):
		_mesh(parent, Vector3(xz.x, 0.008, xz.y + float(i) * 0.9),
			Vector3(0.07, 0.012, 0.46), mat)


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
