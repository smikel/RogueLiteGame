extends CharacterBody3D
## A committed melee arc: gather, plant, step through, then recover before turning.
signal died
signal impact(cue: String, strength: float)

const BOLT := preload("res://scripts/bolt.gd")
const SWING_TIME := 0.33
const CONTACT_AT := 0.125
const MELEE_RANGE := 2.16
const COMMIT_RANGE := 2.28
const ARC_DOT := 0.57

enum State { HUNT, TELL, RECOVER, STAGGER, SWING }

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
var torso := Node3D.new()
var arm := Node3D.new()
var accent := StandardMaterial3D.new()
var tell: MeshInstance3D
var slash: MeshInstance3D
var hot := Color("#ff7959")

var _legs: Array[MeshInstance3D] = []
var _tell_material := StandardMaterial3D.new()
var _slash_material := StandardMaterial3D.new()
var _step_clock := 0.0
var _contact_resolved := false
var _recover_for := 0.56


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
	cooldown = 0.40 + 0.67 * absf(sin(phase))
	hp = 43 if ranged else 56
	windup = 0.93 if ranged else 0.68
	hot = Color("#ffbd55") if ranged else Color("#ff784f")
	accent.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	accent.albedo_color = hot
	var plate := StandardMaterial3D.new()
	plate.albedo_color = Color("#745b93") if ranged else Color("#7c464d")
	plate.roughness = 0.76
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("#283346")
	add_child(rig)
	rig.add_child(torso)
	_box(torso, Vector3(0, 0.92, 0), Vector3(0.63, 0.58, 0.42), plate)
	_box(torso, Vector3(0, 1.42, 0.02), Vector3(0.43, 0.36, 0.37), dark)
	_box(torso, Vector3(0, 1.46, 0.22), Vector3(0.32, 0.08, 0.07), accent)
	for side in [-1, 1]:
		_legs.append(_box(rig, Vector3(side * 0.18, 0.32, 0), Vector3(0.22, 0.60, 0.26), dark))
		_box(torso, Vector3(side * 0.36, 1.08, 0), Vector3(0.23, 0.22, 0.31), plate)
	torso.add_child(arm)
	arm.position = Vector3(0.38, 1.04, 0.05)
	if ranged:
		_box(arm, Vector3(0, -0.02, 0.28), Vector3(0.22, 0.24, 0.72), dark)
		_box(arm, Vector3(0, 0.0, 0.63), Vector3(0.16, 0.13, 0.12), accent)
	else:
		_box(arm, Vector3(0, -0.06, 0.18), Vector3(0.19, 0.16, 0.37), dark)
		_box(arm, Vector3(0, 0.0, 0.38), Vector3(0.32, 0.13, 0.11), plate)
		_box(arm, Vector3(0, 0.0, 0.88), Vector3(0.095, 0.16, 0.98), accent)
		_box(arm, Vector3(0, 0.015, 0.91), Vector3(0.104, 0.037, 0.85), dark)
		slash = _make_slash()
	_configure_glow(_tell_material)
	if ranged:
		tell = _box(rig, Vector3(0, 0.055, 0.8), Vector3(0.10, 0.055, 1.05), _tell_material)
	else:
		tell = _box(rig, Vector3(0, 0.06, 0.95), Vector3(0.15, 0.023, 1.9), _tell_material)
		_box(tell, Vector3(0, 0, 0.91), Vector3(0.58, 0.024, 0.095), _tell_material)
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
	var resolve_contact := false
	var finish_swing := false
	match state:
		State.HUNT:
			_face(toward)
			var retreat := ranged and distance < 4.2
			var approach := distance > (7.6 if ranged else 1.7)
			if retreat:
				motion = -toward * 1.90
			elif approach:
				motion = toward * (2.48 if ranged else 4.1)
			_pose_hunt(delta, motion.length())
			if cooldown <= 0.0 and distance <= (10.0 if ranged else COMMIT_RANGE):
				state = State.TELL
				timer = windup
				if toward != Vector3.ZERO:
					aim = toward
				tell.visible = true
				motion = Vector3.ZERO
		State.TELL:
			# Freeze the melee line in the final 440ms; a sidestep can defeat it.
			if timer > windup * (0.35 if ranged else 0.67) and toward != Vector3.ZERO:
				aim = toward
			_face(aim)
			var t := 1.0 - clampf(timer / windup, 0.0, 1.0)
			_pose_tell(t)
			if timer <= 0.0:
				tell.visible = false
				if ranged:
					state = State.RECOVER
					timer = 0.54
					_shoot()
				else:
					state = State.SWING
					timer = SWING_TIME
					_contact_resolved = false
					_recover_for = 0.56
		State.SWING:
			var elapsed := SWING_TIME - maxf(0.0, timer)
			if elapsed <= CONTACT_AT + 0.015:
				# Commit to the announced bearing; the body plants just after contact.
				motion = aim * lerpf(4.7, 7.2, elapsed / (CONTACT_AT + 0.015))
			_pose_swing(elapsed)
			resolve_contact = not _contact_resolved and elapsed >= CONTACT_AT
			finish_swing = timer <= 0.0
		State.RECOVER, State.STAGGER:
			_pose_settle(delta)
			if timer <= 0.0:
				state = State.HUNT
				cooldown = (0.84 if ranged else 0.45) + absf(sin(phase)) * 0.46

	recoil = recoil.move_toward(Vector3.ZERO, 13.0 * delta)
	velocity = motion + recoil
	move_and_slide()
	if resolve_contact:
		_resolve_swing()
	if finish_swing and state == State.SWING:
		state = State.RECOVER
		timer = _recover_for
		slash.hide()


func _resolve_swing() -> void:
	_contact_resolved = true
	var offset := player.global_position - global_position
	offset.y = 0.0
	var result := "miss"
	if offset.length_squared() <= MELEE_RANGE * MELEE_RANGE and offset.normalized().dot(aim) >= ARC_DOT:
		result = str(player.call("receive_attack", 13, global_position, false))
	match result:
		"hit":
			_recover_for = 0.43
			impact.emit("MELEE HIT", 0.84)
		"blocked":
			_recover_for = 0.46
			arm.rotation.x -= 0.30
			recoil -= aim * 1.45
			impact.emit("MELEE BLOCK", 0.56)
		"parried":
			poise = 0
			recoil -= aim * 3.35
			arm.rotation.x = -0.85
			arm.rotation.y = 1.1
			_stagger(1.08)
			impact.emit("MELEE PARRY", 1.0)
		_:
			impact.emit("MELEE MISS", 0.18)


func _pose_hunt(delta: float, speed: float) -> void:
	_pose_settle(delta)
	_step_clock += delta * speed * 3.8
	var step := sin(_step_clock) * minf(speed * 0.085, 0.29)
	_legs[0].position.z = step
	_legs[1].position.z = -step
	torso.position.y = absf(step) * 0.16
	torso.rotation.x = minf(speed * 0.027, 0.12)


func _pose_tell(t: float) -> void:
	tell.scale.z = 0.73 + 0.43 * t
	_tell_material.albedo_color = Color(hot, lerpf(0.34, 0.9, t))
	accent.albedo_color = hot.lerp(Color.WHITE, t * t)
	if ranged:
		arm.rotation.x = -0.09
		return
	var gather := smoothstep(0.0, 0.82, t)
	arm.rotation = Vector3(-0.25 - 0.66 * gather, 0.32 + 1.33 * gather, 0.30 * gather)
	torso.rotation = Vector3(-0.06 - 0.17 * gather, 0.35 * gather, -0.10 * gather)
	torso.position = Vector3(0.03 * gather, -0.055 * gather, -0.19 * gather)
	_legs[0].position.z = 0.12 * gather
	_legs[1].position.z = -0.21 * gather


func _pose_swing(elapsed: float) -> void:
	var step := smoothstep(0.0, CONTACT_AT, elapsed)
	var follow := smoothstep(CONTACT_AT, SWING_TIME, elapsed)
	var arm_yaw := lerpf(1.65, -0.12, step) - 1.34 * follow
	arm.rotation = Vector3(lerpf(-0.91, 0.17, step) + follow * 0.30, arm_yaw, lerpf(0.31, -0.32, step))
	torso.rotation = Vector3(lerpf(-0.23, 0.29, step) + 0.09 * follow, lerpf(0.35, -0.30, step), -0.12 * follow)
	torso.position = Vector3(-0.055 * follow, -0.06, lerpf(-0.18, 0.20, step))
	_legs[0].position.z = lerpf(0.12, -0.18, step)
	_legs[1].position.z = lerpf(-0.21, 0.33, step) - 0.18 * follow
	slash.visible = elapsed >= 0.074
	slash.rotation.y = arm_yaw + 0.42
	slash.position.y = 1.07 - 0.62 * follow
	_slash_material.albedo_color = Color("#ffaf7b", lerpf(0.76, 0.0, follow))


func _pose_settle(delta: float) -> void:
	var relax := minf(1.0, (9.0 if state == State.STAGGER else 6.0) * delta)
	arm.rotation = arm.rotation.lerp(Vector3.ZERO, relax)
	torso.rotation = torso.rotation.lerp(Vector3.ZERO, relax)
	torso.position = torso.position.lerp(Vector3.ZERO, relax)
	for leg in _legs:
		leg.position.z = lerpf(leg.position.z, 0.0, relax)
	accent.albedo_color = Color("#a4eaff") if state == State.STAGGER else hot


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
	tell.hide()
	if is_instance_valid(slash):
		slash.hide()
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


func _configure_glow(mat: StandardMaterial3D) -> void:
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED


func _make_slash() -> MeshInstance3D:
	var ribbon := MeshInstance3D.new()
	var mesh := ImmediateMesh.new()
	_configure_glow(_slash_material)
	_slash_material.vertex_color_use_as_albedo = true
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _slash_material)
	for sample in range(13):
		var t := float(sample) / 12.0
		var arc := lerpf(-0.54, 0.88, t)
		var ray := Vector3(sin(arc), 0.0, cos(arc))
		var alpha := sin(PI * t)
		mesh.surface_set_color(Color(1.0, 0.49, 0.37, alpha * 0.09))
		mesh.surface_add_vertex(ray * lerpf(1.21, 0.81, alpha))
		mesh.surface_set_color(Color(1.0, 0.93, 0.76, alpha))
		mesh.surface_add_vertex(ray * lerpf(1.45, 1.82, alpha) + Vector3.UP * t * 0.20)
	mesh.surface_end()
	ribbon.mesh = mesh
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ribbon.hide()
	rig.add_child(ribbon)
	return ribbon


func _box(parent: Node3D, pos: Vector3, size_vec: Vector3, mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size_vec
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	parent.add_child(node)
	return node
