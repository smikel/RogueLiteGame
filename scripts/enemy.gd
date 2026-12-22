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
const ROUTE_CLEARANCE := 0.48
const BREAKER_WINDUP := 1.06
const BREAKER_SWING_TIME := 0.49
const BREAKER_CONTACT_AT := 0.17
const BREAKER_RANGE := 2.05
const BREAKER_COMMIT_RANGE := 2.44
const BREAKER_ARC_DOT := 0.70
const FORGE_SWEEP_CONTACT := 0.14
const FORGE_SWEEP_TIME := 0.43
const FORGE_OVERHEAD_CONTACT := 0.19
const FORGE_OVERHEAD_TIME := 0.51

enum State { HUNT, TELL, RECOVER, STAGGER, SWING }

var ranged := false
var variant: String = "sweeper"
var player: CharacterBody3D
var dead := false
var hp := 60
var max_hp := 60
var attack_kind: StringName = &"sweep"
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
var _route_refresh := 0.0
var _route_point := Vector2.ZERO
var _route_goal := Vector2.ZERO
var _route_direct := true
var _breaker := false
var _forge := false
var _forge_melee_turn := 0
var _forge_landed := false
var _forge_overhead_tell: MeshInstance3D
var _forge_fan_tell: MeshInstance3D
var _forge_bolt_tell: MeshInstance3D
var _forge_sweep_trace: MeshInstance3D
var _forge_overhead_trace: MeshInstance3D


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
	_breaker = not ranged and variant == "breaker"
	_forge = not ranged and variant == "forge_warden"
	phase = fmod(float(get_instance_id() % 997) * 2.39996, TAU)
	cooldown = (0.70 if _breaker or _forge else 0.40) + 0.67 * absf(sin(phase))
	hp = 105 if _forge else (43 if ranged else (68 if _breaker else 56))
	max_hp = hp
	windup = 0.93 if ranged else (BREAKER_WINDUP if _breaker else 0.68)
	hot = Color("#f5c584") if _forge else (Color("#ffbd55") if ranged else (Color("#d49cff") if _breaker else Color("#ff784f")))
	accent.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	accent.albedo_color = hot
	var plate := StandardMaterial3D.new()
	plate.albedo_color = Color("#44324f") if _forge else (Color("#745b93") if ranged else (Color("#504962") if _breaker else Color("#7c464d")))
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
		if _breaker:
			var pauldron := _box(torso, Vector3(side * 0.42, 1.17, -0.035), Vector3(0.43, 0.24, 0.43), plate)
			pauldron.rotation.z = -float(side) * 0.30
			_box(torso, Vector3(side * 0.48, 1.17, 0.23), Vector3(0.21, 0.055, 0.06), accent)
	if _forge:
		_build_forge_armor(plate, dark)
	torso.add_child(arm)
	arm.position = Vector3(0.38, 1.04, 0.05)
	if _forge:
		_box(arm, Vector3(0, 0, 0.51), Vector3(0.12, 0.12, 1.14), dark)
		_box(arm, Vector3(0, 0, 0.92), Vector3(0.48, 0.15, 0.13), plate)
		_box(arm, Vector3(0, 0, 1.32), Vector3(0.22, 0.11, 0.81), accent)
		var hook := _box(arm, Vector3(-0.15, 0, 1.58), Vector3(0.13, 0.11, 0.48), accent)
		hook.rotation.y = 0.46
		_forge_sweep_trace = _make_slash()
		_forge_overhead_trace = _make_overhead_trace()
		slash = _forge_sweep_trace
	elif ranged:
		_box(arm, Vector3(0, -0.02, 0.28), Vector3(0.22, 0.24, 0.72), dark)
		_box(arm, Vector3(0, 0.0, 0.63), Vector3(0.16, 0.13, 0.12), accent)
	elif _breaker:
		arm.position = Vector3(0.34, 1.05, 0.06)
		arm.rotation.x = -0.29
		_box(arm, Vector3(0, -0.015, 0.47), Vector3(0.11, 0.12, 0.96), dark)
		_box(arm, Vector3(0, 0.01, 0.91), Vector3(0.56, 0.29, 0.36), plate)
		_box(arm, Vector3(0, 0.012, 1.085), Vector3(0.51, 0.095, 0.025), accent)
		for side in [-1, 1]:
			_box(arm, Vector3(side * 0.28, 0.01, 0.91), Vector3(0.034, 0.20, 0.30), accent)
		slash = _make_overhead_trace()
	else:
		_box(arm, Vector3(0, -0.06, 0.18), Vector3(0.19, 0.16, 0.37), dark)
		_box(arm, Vector3(0, 0.0, 0.38), Vector3(0.32, 0.13, 0.11), plate)
		_box(arm, Vector3(0, 0.0, 0.88), Vector3(0.095, 0.16, 0.98), accent)
		_box(arm, Vector3(0, 0.015, 0.91), Vector3(0.104, 0.037, 0.85), dark)
		slash = _make_slash()
	_configure_glow(_tell_material)
	if _forge:
		_build_forge_tells()
	elif ranged:
		tell = _box(rig, Vector3(0, 0.055, 0.8), Vector3(0.10, 0.055, 1.05), _tell_material)
	elif _breaker:
		tell = _box(rig, Vector3(0, 0.06, 1.33), Vector3(0.21, 0.024, 2.6), _tell_material)
		for side in [-1.0, 1.0]:
			var tip := _box(tell, Vector3(float(side) * 0.19, 0.002, 1.18),
				Vector3(0.12, 0.024, 0.52), _tell_material)
			tip.rotation.y = -float(side) * 0.70
	else:
		tell = _box(rig, Vector3(0, 0.06, 0.95), Vector3(0.15, 0.023, 1.9), _tell_material)
		_box(tell, Vector3(0, 0, 0.91), Vector3(0.58, 0.024, 0.095), _tell_material)
	tell.visible = false
	preload("res://art/enemies/forge_costumes.gd").dress(torso, "ranged" if ranged else variant)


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
			var clear_sight := _cover_clear(player.global_position)
			var retreat := ranged and clear_sight and distance < 4.2
			var approach := not clear_sight or distance > (7.6 if ranged else 1.7)
			if retreat:
				motion = _steer_to(global_position - toward * 2.0, delta) * 1.90
			elif approach:
				var speed := (2.94 if not clear_sight else 2.48) if ranged else (3.55 if _breaker else 4.1)
				motion = _steer_to(player.global_position, delta) * speed
			_face(toward if clear_sight else motion.normalized())
			_pose_hunt(delta, motion.length())
			var commit_range := 10.0 if ranged else (BREAKER_COMMIT_RANGE if _breaker else COMMIT_RANGE)
			var forge_attack_available := _forge and (distance <= 2.55 or (distance >= 5.0 and distance <= 9.2))
			if clear_sight and cooldown <= 0.0 and (distance <= commit_range or forge_attack_available):
				if _forge:
					_select_forge_move(distance)
				state = State.TELL
				timer = windup
				if toward != Vector3.ZERO:
					aim = toward
				tell.visible = true
				motion = Vector3.ZERO
		State.TELL:
			# The raised hammer locks even earlier than a normal sweep.
			var ranged_attack := _projectile_attack()
			var lock_fraction := 0.35 if ranged_attack else (0.75 if _overhead_attack() else 0.67)
			if timer > windup * lock_fraction and toward != Vector3.ZERO:
				aim = toward
			_face(aim)
			var t := 1.0 - clampf(timer / windup, 0.0, 1.0)
			_pose_tell(t)
			if timer <= 0.0:
				tell.visible = false
				if ranged_attack:
					state = State.RECOVER
					timer = 0.74 if _forge else 0.54
					if _cover_clear(player.global_position) and _cover_clear(global_position + aim * distance):
						_shoot()
					else:
						# The target ducked behind cover after the windup started.
						timer = 0.18
				else:
					state = State.SWING
					timer = _swing_duration()
					_contact_resolved = false
					_recover_for = (0.98 if _overhead_attack() else 0.68) if _forge else (1.03 if _breaker else 0.56)
		State.SWING:
			var swing_time := _swing_duration()
			var contact_at := _contact_time()
			var elapsed := swing_time - maxf(0.0, timer)
			if elapsed <= contact_at + 0.015:
				# Commit to the announced bearing; the body plants just after contact.
				var drive := elapsed / (contact_at + 0.015)
				motion = aim * (lerpf(3.1, 6.6 if _forge else 7.2, drive) if _overhead_attack() else lerpf(4.7, 7.2, drive))
			if _overhead_attack():
				_pose_breaker_swing(elapsed)
			else:
				_pose_swing(elapsed)
			resolve_contact = not _contact_resolved and elapsed >= contact_at
			finish_swing = timer <= 0.0
		State.RECOVER, State.STAGGER:
			_pose_settle(delta)
			if timer <= 0.0:
				state = State.HUNT
				cooldown = (0.15 if _forge else (0.84 if ranged else (0.59 if _breaker else 0.45)) + absf(sin(phase)) * 0.46)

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
	var reach := (2.35 if _overhead_attack() else 2.31) if _forge else (BREAKER_RANGE if _breaker else MELEE_RANGE)
	var min_dot := (0.78 if _overhead_attack() else 0.36) if _forge else (BREAKER_ARC_DOT if _breaker else ARC_DOT)
	var damage := (38 if _overhead_attack() else 28) if _forge else (20 if _breaker else 13)
	if (offset.length_squared() <= reach * reach and offset.normalized().dot(aim) >= min_dot
		and _cover_clear(player.global_position)):
		if _forge:
			result = str(player.call("receive_attack", damage, global_position, false, 40.0 if _overhead_attack() else 26.0))
		else:
			result = str(player.call("receive_attack", damage, global_position, false))
	match result:
		"hit":
			_forge_landed = _forge
			_recover_for = (0.84 if _overhead_attack() else 0.59) if _forge else (0.79 if _breaker else 0.43)
			impact.emit("MELEE HIT", 1.0 if _overhead_attack() else 0.84)
		"blocked":
			_recover_for = (0.89 if _overhead_attack() else 0.61) if _forge else (0.87 if _breaker else 0.46)
			arm.rotation.x -= 0.30
			recoil -= aim * (2.3 if _overhead_attack() else 1.45)
			impact.emit("MELEE BLOCK", 0.76 if _overhead_attack() else 0.56)
		"parried":
			poise = 0
			recoil -= aim * 3.35
			arm.rotation.x = -0.85
			arm.rotation.y = 1.1
			_stagger(1.25 if _forge else (1.29 if _breaker else 1.08))
			impact.emit("MELEE PARRY", 1.0)
		_:
			impact.emit("MELEE MISS", 0.28 if _overhead_attack() else 0.18)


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
	var tint := hot
	if _forge and attack_kind == &"overhead":
		tint = Color("#d59eff")
	elif _forge and attack_kind == &"bolt":
		tint = Color("#fcf3ce")
	_tell_material.albedo_color = Color(tint, lerpf(0.34, 0.9, t))
	accent.albedo_color = tint.lerp(Color.WHITE, t * t)
	if _projectile_attack():
		arm.rotation.x = -0.09 if ranged else lerpf(-0.61, -0.10, t)
		arm.rotation.y = 0.0
		return
	if _overhead_attack():
		var lift := smoothstep(0.02, 0.65, t)
		arm.rotation = Vector3(lerpf(-0.29, -2.38, lift), lerpf(0.12, 0.04, lift), -0.12 * lift)
		torso.rotation = Vector3(-0.20 * lift, 0.08 * lift, -0.10 * lift)
		torso.position = Vector3(0.0, -0.09 * lift, -0.11 * lift)
		_legs[0].position.z = 0.17 * lift
		_legs[1].position.z = -0.24 * lift
		tell.scale.x = 0.8 + 0.2 * t
		return
	var gather := smoothstep(0.0, 0.82, t)
	arm.rotation = Vector3(-0.25 - 0.66 * gather, 0.32 + 1.33 * gather, 0.30 * gather)
	torso.rotation = Vector3(-0.06 - 0.17 * gather, 0.35 * gather, -0.10 * gather)
	torso.position = Vector3(0.03 * gather, -0.055 * gather, -0.19 * gather)
	_legs[0].position.z = 0.12 * gather
	_legs[1].position.z = -0.21 * gather


func _pose_swing(elapsed: float) -> void:
	var step := smoothstep(0.0, _contact_time(), elapsed)
	var follow := smoothstep(_contact_time(), _swing_duration(), elapsed)
	var arm_yaw := lerpf(1.65, -0.12, step) - 1.34 * follow
	arm.rotation = Vector3(lerpf(-0.91, 0.17, step) + follow * 0.30, arm_yaw, lerpf(0.31, -0.32, step))
	torso.rotation = Vector3(lerpf(-0.23, 0.29, step) + 0.09 * follow, lerpf(0.35, -0.30, step), -0.12 * follow)
	torso.position = Vector3(-0.055 * follow, -0.06, lerpf(-0.18, 0.20, step))
	_legs[0].position.z = lerpf(0.12, -0.18, step)
	_legs[1].position.z = lerpf(-0.21, 0.33, step) - 0.18 * follow
	slash.visible = elapsed >= 0.074
	slash.rotation.y = arm_yaw + 0.42
	slash.position.y = 1.07 - 0.62 * follow
	_slash_material.albedo_color = Color("#ffe187" if _forge else "#ffaf7b", lerpf(0.76, 0.0, follow))


func _pose_breaker_swing(elapsed: float) -> void:
	var contact_at := _contact_time()
	var drive := smoothstep(0.035, contact_at, elapsed)
	var drag := smoothstep(contact_at, _swing_duration(), elapsed)
	arm.rotation = Vector3(lerpf(-2.38, 0.74, drive) + 0.15 * drag, 0.04 - 0.10 * drag, -0.12)
	torso.rotation = Vector3(lerpf(-0.20, 0.42, drive) + 0.07 * drag, 0.08 - 0.09 * drive, -0.10)
	torso.position = Vector3(-0.02 * drag, -0.09 - 0.13 * drive, lerpf(-0.11, 0.22, drive))
	_legs[0].position.z = lerpf(0.17, -0.23, drive)
	_legs[1].position.z = lerpf(-0.24, 0.37, drive) - 0.19 * drag
	slash.visible = elapsed >= 0.092 and elapsed <= contact_at + 0.12
	slash.position = Vector3(0.36, 1.04 - 0.20 * drag, 0.11)
	slash.rotation.x = clampf(arm.rotation.x - 0.59, -1.10, 0.25)
	_slash_material.albedo_color = Color("#e6bcff", 0.85 * (1.0 - drag))


func _pose_settle(delta: float) -> void:
	var relax := minf(1.0, (9.0 if state == State.STAGGER else 6.0) * delta)
	var rest := Vector3(-0.29, 0.0, 0.0) if _breaker else Vector3.ZERO
	arm.rotation = arm.rotation.lerp(rest, relax)
	torso.rotation = torso.rotation.lerp(Vector3.ZERO, relax)
	torso.position = torso.position.lerp(Vector3.ZERO, relax)
	for leg in _legs:
		leg.position.z = lerpf(leg.position.z, 0.0, relax)
	accent.albedo_color = Color("#a4eaff") if state == State.STAGGER else hot


func receive_strike(damage: int, posture: int, direction: Vector3, impulse: float, blade_attack: StringName = &"") -> bool:
	if dead:
		return false
	# The braced Warden does not get shoved out of its own swing by blind sword swings.
	# Sidestep or parry and retaliate in recovery for normal damage and posture.
	var sword_strike := blade_attack != &""
	var braced := _forge and sword_strike and (state in [State.TELL, State.SWING] or (_forge_landed and state == State.RECOVER))
	hp -= maxi(0, ceili(damage * 0.20) if braced else damage)
	if braced and hp > 0:
		return true
	# Regular blade pressure should not manufacture another prolonged
	# stagger every two swings. Parry and high-impact powers still do.
	poise += maxi(0, floori(posture * 0.40) if _forge and sword_strike else posture)
	var flat := Vector3(direction.x, 0.0, direction.z).normalized()
	recoil = (recoil + flat * clampf(impulse, 0.0, 12.0)).limit_length(12.0)
	if hp <= 0:
		dead = true
		remove_from_group("enemies")
		set_physics_process(false)
		died.emit()
		queue_free()
	elif poise >= (54 if _forge else (30 if ranged else (46 if _breaker else 38))):
		poise = 0
		_stagger(0.72)
	return braced


func _stagger(time: float) -> void:
	state = State.STAGGER
	timer = time
	tell.hide()
	if is_instance_valid(slash):
		slash.hide()
	accent.albedo_color = Color("#a4eaff")


func _projectile_attack() -> bool:
	return ranged or (_forge and attack_kind == &"bolt")


func _overhead_attack() -> bool:
	return _breaker or (_forge and attack_kind == &"overhead")


func _swing_duration() -> float:
	if _forge:
		return FORGE_OVERHEAD_TIME if _overhead_attack() else FORGE_SWEEP_TIME
	return BREAKER_SWING_TIME if _breaker else SWING_TIME


func _contact_time() -> float:
	if _forge:
		return FORGE_OVERHEAD_CONTACT if _overhead_attack() else FORGE_SWEEP_CONTACT
	return BREAKER_CONTACT_AT if _breaker else CONTACT_AT


func _select_forge_move(distance: float) -> void:
	_forge_landed = false
	if distance >= 5.0:
		attack_kind = &"bolt"
		windup = 0.64
		tell = _forge_bolt_tell
		return
	_forge_melee_turn += 1
	if _forge_melee_turn % 2 == 1:
		attack_kind = &"sweep"
		windup = 0.47
		tell = _forge_fan_tell
		slash = _forge_sweep_trace
	else:
		attack_kind = &"overhead"
		windup = 0.82
		tell = _forge_overhead_tell
		slash = _forge_overhead_trace


func _build_forge_armor(plate: Material, dark: Material) -> void:
	_box(torso, Vector3(0, 0.98, -0.045), Vector3(0.84, 0.59, 0.49), plate)
	_box(torso, Vector3(0, 1.06, 0.215), Vector3(0.53, 0.13, 0.034), accent)
	_box(torso, Vector3(0, 1.37, -0.16), Vector3(0.83, 0.25, 0.33), dark)
	_box(torso, Vector3(0, 1.65, -0.08), Vector3(0.18, 0.23, 0.34), accent)
	for side in [-1.0, 1.0]:
		var shoulder := _box(torso, Vector3(float(side) * 0.51, 1.23, -0.05),
			Vector3(0.49, 0.3, 0.56), plate)
		shoulder.rotation.z = -float(side) * 0.31
		_box(torso, Vector3(float(side) * 0.46, 1.28, 0.255), Vector3(0.23, 0.065, 0.07), accent)


func _build_forge_tells() -> void:
	_forge_fan_tell = MeshInstance3D.new()
	var fan := ImmediateMesh.new()
	_tell_material.vertex_color_use_as_albedo = true
	fan.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _tell_material)
	for index in range(21):
		var angle := lerpf(-1.19, 1.19, float(index) / 20.0)
		var ray := Vector3(sin(angle), 0.0, cos(angle))
		fan.surface_set_color(Color(1, 1, 1, 0.0))
		fan.surface_add_vertex(ray * 0.30)
		fan.surface_set_color(Color(1, 1, 1, 0.68))
		fan.surface_add_vertex(ray * 2.58)
	fan.surface_end()
	_forge_fan_tell.mesh = fan
	_forge_fan_tell.position.y = 0.061
	_forge_fan_tell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(_forge_fan_tell)
	_forge_overhead_tell = _box(rig, Vector3(0, 0.060, 1.41), Vector3(0.26, 0.023, 2.76), _tell_material)
	_box(_forge_overhead_tell, Vector3(0, 0.006, 1.33), Vector3(0.70, 0.02, 0.09), _tell_material)
	_forge_bolt_tell = _box(rig, Vector3(0, 0.063, 3.46), Vector3(0.083, 0.026, 6.82), _tell_material)
	for at in [1.3, 2.35]:
		_box(_forge_bolt_tell, Vector3(0, 0.003, float(at)), Vector3(0.32, 0.018, 0.11), _tell_material)
	_forge_fan_tell.hide()
	_forge_overhead_tell.hide()
	_forge_bolt_tell.hide()
	tell = _forge_fan_tell


func _face(dir: Vector3) -> void:
	if dir.length_squared() > 0.00001:
		rig.rotation.y = atan2(dir.x, dir.z)



func _cover_clear(destination: Vector3) -> bool:
	if get_tree().get_first_node_in_group("arena_cover") == null:
		return true
	var origin := global_position + Vector3.UP * 0.95
	var target := destination + Vector3.UP * 0.95
	if origin.distance_squared_to(target) < 0.005:
		return true
	var ignored: Array[RID] = [get_rid(), player.get_rid()]
	var ray := PhysicsRayQueryParameters3D.create(origin, target, 1, ignored)
	ray.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return true
	var collider := hit.get("collider") as Node
	return not is_instance_valid(collider) or not collider.is_in_group("arena_cover")


func _steer_to(destination: Vector3, delta: float) -> Vector3:
	var point := _on_floor(global_position)
	var goal := _on_floor(destination)
	_route_refresh -= delta
	if _route_refresh <= 0.0 or _route_goal.distance_squared_to(goal) > 0.95 or (
		not _route_direct and point.distance_squared_to(_route_point) < 0.0081
	):
		_route_refresh = 0.20 + absf(sin(phase)) * 0.08
		_route_goal = goal
		var boxes := _obstacle_footprints()
		_route_point = _next_waypoint(point, goal, boxes)
		_route_direct = _route_point.distance_squared_to(goal) < 0.00001
	var step := (goal if _route_direct else _route_point) - point
	step = step.normalized()
	return Vector3(step.x, 0.0, step.y)


func _on_floor(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)


func _obstacle_footprints() -> Array[Rect2]:
	var boxes: Array[Rect2] = []
	for obstacle in get_tree().get_nodes_in_group("arena_obstacle"):
		for part in obstacle.get_children():
			var shape_node := part as CollisionShape3D
			if shape_node == null or shape_node.disabled or not shape_node.shape is BoxShape3D:
				continue
			var half := (shape_node.shape as BoxShape3D).size * 0.5
			var basis := shape_node.global_basis
			var half_x := half.dot(Vector3(absf(basis.x.x), absf(basis.y.x), absf(basis.z.x)))
			var half_z := half.dot(Vector3(absf(basis.x.z), absf(basis.y.z), absf(basis.z.z)))
			var extent := Vector2(half_x, half_z) + Vector2.ONE * ROUTE_CLEARANCE
			var at := _on_floor(shape_node.global_position)
			boxes.append(Rect2(at - extent, extent * 2.0))
	return boxes


func _next_waypoint(start: Vector2, destination: Vector2, boxes: Array[Rect2]) -> Vector2:
	var goal := destination
	for box in boxes:
		if box.has_point(start):
			return _exit_footprint(start, box)
		if box.has_point(goal):
			goal = _exit_footprint(goal, box)
	if _clear_segment(start, goal, boxes):
		return goal
	# For a few static props, a small visibility graph is cheaper than rebuilding a navmesh.
	var nodes: Array[Vector2] = [start, goal]
	for box in boxes:
		var apron := box.grow(0.16)
		nodes.append_array([apron.position, Vector2(apron.end.x, apron.position.y),
			apron.end, Vector2(apron.position.x, apron.end.y)])
	var distances := PackedFloat32Array()
	var settled := PackedByteArray()
	var previous := PackedInt32Array()
	distances.resize(nodes.size())
	distances.fill(INF)
	distances[0] = 0.0
	settled.resize(nodes.size())
	previous.resize(nodes.size())
	previous.fill(-1)
	for _index in nodes.size():
		var nearest := -1
		var best := INF
		for position in nodes.size():
			if settled[position] == 0 and distances[position] < best:
				nearest = position
				best = distances[position]
		if nearest < 0 or nearest == 1:
			break
		settled[nearest] = 1
		for candidate in range(1, nodes.size()):
			if settled[candidate] != 0:
				continue
			var cost := best + nodes[nearest].distance_to(nodes[candidate])
			if cost + 0.02 < distances[candidate] and _clear_segment(nodes[nearest], nodes[candidate], boxes):
				distances[candidate] = cost
				previous[candidate] = nearest
	if previous[1] < 0:
		return start
	var first := 1
	while previous[first] > 0:
		first = previous[first]
	return nodes[first]


func _exit_footprint(point: Vector2, rect: Rect2) -> Vector2:
	var options: Array[Vector2] = [
		Vector2(rect.position.x - 0.12, point.y), Vector2(rect.end.x + 0.12, point.y),
		Vector2(point.x, rect.position.y - 0.12), Vector2(point.x, rect.end.y + 0.12),
	]
	var nearest := options[0]
	for exit_point in options:
		if exit_point.distance_squared_to(point) < nearest.distance_squared_to(point):
			nearest = exit_point
	return nearest


func _clear_segment(start: Vector2, finish: Vector2, boxes: Array[Rect2]) -> bool:
	for box in boxes:
		if box.has_point(start) or box.has_point(finish):
			return false
		var top_right := Vector2(box.end.x, box.position.y)
		var bottom_left := Vector2(box.position.x, box.end.y)
		if (Geometry2D.segment_intersects_segment(start, finish, box.position, top_right) != null
			or Geometry2D.segment_intersects_segment(start, finish, top_right, box.end) != null
			or Geometry2D.segment_intersects_segment(start, finish, box.end, bottom_left) != null
			or Geometry2D.segment_intersects_segment(start, finish, bottom_left, box.position) != null):
			return false
	return true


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


func _make_overhead_trace() -> MeshInstance3D:
	# Vertical ribbon behind the falling head; no collision or weapon asset.
	var ribbon := MeshInstance3D.new()
	var mesh := ImmediateMesh.new()
	_configure_glow(_slash_material)
	_slash_material.vertex_color_use_as_albedo = true
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _slash_material)
	for sample in range(14):
		var t := float(sample) / 13.0
		var angle := lerpf(-1.41, 0.40, t)
		var ray := Vector3(0.0, -sin(angle), cos(angle))
		var alpha := sin(PI * t)
		mesh.surface_set_color(Color(0.70, 0.34, 0.95, alpha * 0.12))
		mesh.surface_add_vertex(ray * 0.86 - Vector3.RIGHT * 0.12)
		mesh.surface_set_color(Color(0.94, 0.84, 1.0, alpha))
		mesh.surface_add_vertex(ray * 1.48 + Vector3.RIGHT * 0.12)
	mesh.surface_end()
	ribbon.mesh = mesh
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ribbon.hide()
	rig.add_child(ribbon)
	return ribbon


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
