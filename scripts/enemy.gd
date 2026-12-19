extends CharacterBody3D
## Feet-origin, XZ arena duellists. Windups lock their aim before committing.
signal died
const BOLT := preload("res://scripts/bolt.gd")
enum State { HUNT, TELL, RECOVER, STAGGER }
var ranged := false
var player: CharacterBody3D
var dead := false
var hp := 60
var poise := 0
var state := State.HUNT
var timer := 0.0
var cooldown := 0.0
var windup := 0.65
var aim := Vector3.FORWARD
var recoil := Vector3.ZERO
var phase := 0.0
var rig := Node3D.new()
var arm := Node3D.new()
var accent := StandardMaterial3D.new()
var tell: MeshInstance3D
var hot := Color("#ff7959")

func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 2
	collision_mask = 3
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var hull := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.4
	hull.shape = capsule
	hull.position.y = 0.7
	add_child(hull)
	phase = fmod(float(get_instance_id() % 997) * 2.39996, TAU)
	cooldown = 0.35 + 0.70 * absf(sin(phase))
	hp = 43 if ranged else 56
	windup = 0.93 if ranged else 0.63
	hot = Color("#ffbd55") if ranged else Color("#ff784f")
	accent.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	accent.albedo_color = hot
	var plate := StandardMaterial3D.new()
	plate.albedo_color = Color("#745b93") if ranged else Color("#7c464d")
	plate.roughness = 0.76
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("#283346")
	add_child(rig)
	_box(rig, Vector3(0, 0.92, 0), Vector3(0.63, 0.58, 0.42), plate)
	_box(rig, Vector3(0, 1.42, 0.02), Vector3(0.43, 0.36, 0.37), dark)
	_box(rig, Vector3(0, 1.46, 0.22), Vector3(0.32, 0.08, 0.07), accent)
	for side in [-1, 1]:
		_box(rig, Vector3(side * 0.18, 0.32, 0), Vector3(0.22, 0.60, 0.26), dark)
		_box(rig, Vector3(side * 0.36, 1.08, 0), Vector3(0.23, 0.22, 0.31), plate)
	rig.add_child(arm)
	arm.position = Vector3(0.38, 1.04, 0.05)
	if ranged:
		_box(arm, Vector3(0, -0.02, 0.28), Vector3(0.22, 0.24, 0.72), dark)
		_box(arm, Vector3(0, 0.0, 0.63), Vector3(0.16, 0.13, 0.12), accent)
	else:
		_box(arm, Vector3(0, -0.10, 0.22), Vector3(0.19, 0.16, 0.42), dark)
		_box(arm, Vector3(0, 0.10, 0.69), Vector3(0.09, 0.13, 0.87), accent)
	tell = _box(rig, Vector3(0, 0.055, 0.8), Vector3(0.10, 0.055, 1.05), accent)
	tell.visible = false

func _physics_process(delta: float) -> void:
	if dead or not is_instance_valid(player) or player.get("dead") == true:
		return
	var offset := player.global_position - global_position
	offset.y = 0.0
	var distance := offset.length()
	var toward := offset.normalized()
	timer -= delta
	cooldown -= delta
	var motion := Vector3.ZERO
	match state:
		State.HUNT:
			_face(toward)
			var retreat := ranged and distance < 4.2
			var approach := distance > (7.6 if ranged else 1.48)
			if retreat:
				motion = -toward * 1.75
			elif approach:
				motion = toward * (2.35 if ranged else 2.75)
			if cooldown <= 0.0 and distance <= (10.0 if ranged else 1.80):
				state = State.TELL
				timer = windup
				aim = toward
				tell.visible = true
				motion = Vector3.ZERO
		State.TELL:
			# Ranged aim freezes during the last third; sideways dodges remain viable.
			if ranged and timer > windup * 0.35 and toward != Vector3.ZERO:
				aim = toward
			_face(aim)
			var t := 1.0 - clampf(timer / windup, 0.0, 1.0)
			arm.rotation.x = lerpf(-0.22, -0.80, t) if not ranged else -0.09
			arm.rotation.z = -t * 0.75 if not ranged else 0.0
			tell.scale.z = 0.45 + t
			accent.albedo_color = hot.lerp(Color.WHITE, t * t)
			if timer <= 0.0:
				state = State.RECOVER
				timer = 0.54
				tell.visible = false
				if ranged:
					_shoot()
				elif distance <= 2.22 and toward.dot(aim) >= 0.53:
					var result := str(player.call("receive_attack", 13, global_position, false))
					if result == "parried":
						_stagger(1.08)
		State.RECOVER, State.STAGGER:
			if timer <= 0.0:
				state = State.HUNT
				cooldown = (0.84 if ranged else 0.55) + absf(sin(phase)) * 0.48
	if state != State.TELL:
		arm.rotation = arm.rotation.lerp(Vector3.ZERO, minf(1.0, 12.0 * delta))
		accent.albedo_color = Color("#a4eaff") if state == State.STAGGER else hot
	recoil = recoil.move_toward(Vector3.ZERO, 13.0 * delta)
	velocity = motion + recoil
	move_and_slide()

func receive_strike(damage: int, posture: int, direction: Vector3, impulse: float) -> void:
	if dead:
		return
	hp -= maxi(0, damage)
	poise += maxi(0, posture)
	var flat := Vector3(direction.x, 0.0, direction.z).normalized()
	recoil = (recoil + flat * clampf(impulse, 0.0, 12.0)).limit_length(12.0)
	if hp <= 0:
		dead = true
		remove_from_group("enemies")
		set_physics_process(false)
		died.emit()
		queue_free()
	elif poise >= (30 if ranged else 38):
		poise = 0
		_stagger(0.72)

func _stagger(time: float) -> void:
	state = State.STAGGER
	timer = time
	tell.visible = false
	accent.albedo_color = Color("#a4eaff")

func _face(dir: Vector3) -> void:
	if dir.length_squared() > 0.00001:
		rig.rotation.y = atan2(dir.x, dir.z)

func _shoot() -> void:
	if aim.length_squared() <= 0.00001 or not is_instance_valid(player):
		return
	var shot := BOLT.new()
	shot.player = player
	shot.shooter = self
	shot.heading = aim.normalized()
	get_parent().add_child(shot)
	shot.global_position = global_position + Vector3.UP * 0.95 + aim * 0.53

func _box(parent: Node3D, pos: Vector3, size_vec: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size_vec
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	parent.add_child(node)
	return node
