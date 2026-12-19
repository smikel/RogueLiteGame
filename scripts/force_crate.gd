extends CharacterBody3D
## Grounded arena prop. Momentum, not contact with a stationary crate, causes damage.
signal impact(cue: String, strength: float)
const MIN_HIT_SPEED := 3.0
var _caster: Node3D
var _hit_ids: Dictionary = {}
var _lit: float = 0.0
var _rune: Node3D

func _ready() -> void:
	add_to_group("force_props")
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 1
	collision_mask = 3
	var collision := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.88,0.82,0.88)
	collision.shape = box
	collision.position.y = 0.41
	add_child(collision)
	_block(Vector3(0,0.39,0),Vector3(0.86,0.76,0.86),Color("#3e3049"),false)
	for side in [-1.0,1.0]:
		_block(Vector3(0.40*side,0.44,0),Vector3(0.14,0.83,0.89),Color("#88705e"),false)
		_block(Vector3(0,0.44,0.40*side),Vector3(0.87,0.18,0.11),Color("#8f6e57"),false)
	var ring := _block(Vector3(0,0.785,0),Vector3(0.44,0.04,0.44),Color("#4ab7ba"),true)
	ring.rotation.y = PI / 4.0
	_rune = _block(Vector3(0,0.816,0),Vector3(0.25,0.025,0.25),Color("#b4ffe3"),true)
	_rune.rotation.y = PI / 4.0
	var mark := Label3D.new()
	mark.position.y = 1.04
	mark.text = "FORCE"
	mark.font_size = 28
	mark.pixel_size = 0.0042
	mark.modulate = Color("#b9e8d5")
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(mark)

func apply_force(direction: Vector3, strength: float, source: Node3D) -> void:
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.005 or strength <= 0.0 or source == self:
		return
	if is_instance_valid(_caster) and _caster is CollisionObject3D and _caster != source:
		remove_collision_exception_with(_caster)
	_caster = source
	if is_instance_valid(source) and source is CollisionObject3D:
		add_collision_exception_with(source)
	_hit_ids.clear()
	_lit = 0.35
	velocity = flat.normalized() * clampf(strength, 0.0, 14.0)

func _physics_process(delta: float) -> void:
	_lit = maxf(0.0, _lit - delta)
	if is_instance_valid(_rune):
		_rune.scale = Vector3.ONE * (1.0 + _lit)
	if velocity.length_squared() < 0.0225:
		velocity = Vector3.ZERO
		if is_instance_valid(_caster) and _caster is CollisionObject3D:
			remove_collision_exception_with(_caster)
		_caster = null
		return
	if is_instance_valid(_caster):
		var toward := _caster.global_position - global_position
		toward.y = 0.0
		# A pull settles at the caster's feet, not through their collision body.
		if toward.length_squared() < 1.0 and velocity.dot(toward) > 0.0:
			velocity = Vector3.ZERO
			return
	var speed := velocity.length()
	var collision := move_and_collide(velocity * delta)
	if collision:
		var target := collision.get_collider() as Node3D
		if is_instance_valid(target) and target.is_in_group("enemies") and not bool(target.get("dead")) and speed >= MIN_HIT_SPEED:
			var identifier := target.get_instance_id()
			if not _hit_ids.has(identifier):
				_hit_ids[identifier] = true
				target.call("receive_strike", clampi(roundi(speed * 1.6), 5, 21), 24, velocity.normalized(), 4.2)
				impact.emit("HEAVY CONTACT", 0.68)
		velocity = velocity.slide(collision.get_normal()) * 0.45
	else:
		velocity = velocity.move_toward(Vector3.ZERO, 6.0 * delta)

func _block(at: Vector3, size: Vector3, color: Color, unlit: bool) -> MeshInstance3D:
	var block := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	if unlit:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	block.mesh = mesh
	block.position = at
	add_child(block)
	return block
