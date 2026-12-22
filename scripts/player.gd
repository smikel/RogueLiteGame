extends CharacterBody3D
## A small deterministic action controller. All timestamps are physics seconds.
signal died
signal feedback(text: String)
signal impact(cue: String, strength: float)

const PARRY_WINDOW := 0.13
const PARRY_WHIFF_RECOVERY := 0.26
const ATTACK_BUFFER := 0.13
const DODGE_BUFFER := 0.18
const RUN_SPEED := 8.1
const GUARD_SPEED := 3.35
const DODGE_BURST_SPEED := 15.6
const DODGE_EXIT_SPEED := 7.4
const DODGE_STAMINA := 12.0
const LIGHT_STAMINA := 7.0
const HEAVY_STAMINA := 14.0
const BLOCK_STAMINA := 8.0
const PUSH_MAGIC := 22.0
const PULL_MAGIC := 18.0
const PROP_PUSH_REACH := 3.9
const PROP_PULL_REACH := 6.0
const PROP_PULL_IMPULSE := 6.4
const PROP_ALIGNMENT := 0.82
const PROP_MIN_GAP := 0.42
const BLADE_REST := Vector3(0.42, 1.00, -0.07)
const FREE_ARM_REST := Vector3(-0.44, 1.06, -0.03)
const BLADE_BRACE := Vector3(0.36, 1.16, -0.24)

var max_hp: int = 100
var hp: int = 100
var dead: bool = false
var facing: Vector3 = Vector3.FORWARD
var boon_effects: Dictionary = {}
var attack_multiplier: float = 1.0
var resources := preload("res://scripts/resolve.gd").new()

var _figure := Node3D.new()
var _body := Node3D.new()
var _off_arm := Node3D.new()
var _arm := Node3D.new()
var _blade: MeshInstance3D
var _feet: Array[MeshInstance3D] = []
var _thighs: Array[MeshInstance3D] = []
var _shins: Array[MeshInstance3D] = []
var _knees: Array[MeshInstance3D] = []
var _blade_mat: StandardMaterial3D
var _blade_guard_blend: float = 0.0
var _dry_timer: float = 0.0
var _force_target: Node3D
var _visor: MeshInstance3D
var _ribbon := MeshInstance3D.new()
var _mode: String = "free"
var _age: float = 0.0
var _duration: float = 0.0
var _impact_at: float = 0.0
var _struck: bool = false
var _guard_time: float = 0.0
var _guard_held: bool = false
var _guard_latched: bool = false
var _guard_recovery: float = 0.0
var _roll_dir := Vector3.FORWARD
var _queued: String = ""
var _buffer_left: float = 0.0
var _push_cd: float = 0.0
var _roll_cd: float = 0.0
var _combo: int = 0
var _chain_left: float = 0.0
var _flash: float = 0.0
var _pose_event: String = ""
var _pose_left: float = 0.0
var _gait_phase: float = 0.0
var _gait_blend: float = 0.0

func _mat(color: Color, glow := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.68
	if glow:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 1.3
	return m

func _piece(parent: Node3D, mesh: Mesh, at: Vector3, scale_to: Vector3, mat: Material) -> MeshInstance3D:
	var p := MeshInstance3D.new()
	p.mesh = mesh
	p.material_override = mat
	parent.add_child(p)
	p.position = at
	p.scale = scale_to
	return p

func _prism(sides: int, top: float, bottom: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = sides
	mesh.rings = 0
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = 1.0
	return mesh

func _ready() -> void:
	add_to_group("player")
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var hitbox := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.55
	capsule.radius = 0.39
	hitbox.shape = capsule
	add_child(hitbox)
	hitbox.position.y = 0.78
	add_child(_figure)
	_figure.name = "ProceduralRig"
	_figure.add_child(_body)
	_body.name = "Torso"
	var dark := _mat(Color("#152539"))
	var cloth := _mat(Color("#28616d"))
	var brass := _mat(Color("#e8a74d"))
	var light := _mat(Color("#6bffef"), true)
	var box := BoxMesh.new()
	var leg := _prism(6,0.45,0.61)
	for side in [-1.0, 1.0]:
		var tag := "Left" if float(side) < 0.0 else "Right"
		var foot := _piece(_figure, box, Vector3(float(side)*0.23,0.11,0.02), Vector3(0.25,0.20,0.42),dark)
		foot.name = tag + "Boot"
		foot.rotation.y = -float(side) * 0.17
		_piece(foot,box,Vector3(0.0,0.32,-0.24),Vector3(0.92,0.32,0.49),brass)
		_feet.append(foot)
		_thighs.append(_piece(_figure, leg, Vector3.ZERO, Vector3.ONE, cloth))
		_thighs[-1].name = tag + "Thigh"
		_shins.append(_piece(_figure, leg, Vector3.ZERO, Vector3.ONE, dark))
		_shins[-1].name = tag + "Shin"
		_knees.append(_piece(_figure, box, Vector3.ZERO, Vector3(0.18,0.18,0.18), brass))
		_knees[-1].name = tag + "Knee"
	_piece(_body,_prism(7,0.39,0.51),Vector3(0,0.82,0),Vector3(1,0.35,0.85),cloth)
	_piece(_body,_prism(6,0.49,0.32),Vector3(0,1.03,0),Vector3(1,0.44,0.75),dark)
	_piece(_body,_prism(7,0.30,0.53),Vector3(0,1.21,0.02),Vector3(1.12,0.22,0.88),brass)
	_piece(_body,_prism(8,0.21,0.31),Vector3(0,1.47,-0.015),Vector3(1,0.39,1),cloth)
	_visor = _piece(_body,box,Vector3(0,1.50,-0.25),Vector3(0.37,0.075,0.08),light)
	_body.add_child(_arm)
	_arm.position = BLADE_REST
	_arm.name = "BladeArm"
	_piece(_arm,leg,Vector3(0.03,0.07,0.01),Vector3(0.25,0.25,0.20),cloth)
	_piece(_arm,box,Vector3(0,0,-0.15),Vector3(0.18,0.18,0.29),dark)
	_piece(_arm,box,Vector3(0,0,-0.27),Vector3(0.17,0.15,0.14),brass)
	_body.add_child(_off_arm)
	_off_arm.name = "FreeArm"
	_off_arm.position = FREE_ARM_REST
	_piece(_off_arm,leg,Vector3(0,-0.12,0.0),Vector3(0.24,0.30,0.22),cloth)
	_piece(_off_arm,box,Vector3(0,-0.24,-0.13),Vector3(0.18,0.15,0.27),dark)
	_piece(_off_arm,box,Vector3(0,-0.24,-0.24),Vector3(0.18,0.18,0.12),brass)
	_blade_mat = _mat(Color("#6bffef"), true)
	_blade = _piece(_arm,_prism(4,0.02,0.11),Vector3(0,0,-0.89),Vector3(1,1.11,0.66),_blade_mat)
	_blade.name = "EnergyBlade"
	_blade.rotation.x = -PI/2.0
	_figure.add_child(_ribbon)
	_ribbon.position.y = 0.80
	_ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ribbon.hide()
	_visual(0.0, 0.0, false)

# All combat directions are in the walking plane. Prefer the chase camera's
# yaw API; a plain Camera3D still works in test scenes and the editor.
func _camera_forward(camera: Camera3D) -> Vector3:
	if not is_instance_valid(camera):
		return Vector3.FORWARD
	if camera.has_method("forward"):
		var heading: Vector3 = camera.call("forward")
		if heading.length_squared() > 0.001:
			return heading.normalized()
	var flat := -camera.global_basis.z
	flat.y = 0.0
	return flat.normalized() if flat.length_squared() > 0.001 else Vector3.FORWARD


func _move_direction(camera: Camera3D, move: Vector2, ahead: Vector3) -> Vector3:
	if is_instance_valid(camera) and camera.has_method("movement_direction"):
		var movement: Vector3 = camera.call("movement_direction", move)
		return movement
	return ahead.cross(Vector3.UP) * move.x - ahead * move.y


func _track_look(ahead: Vector3, dt: float) -> void:
	var current := atan2(-facing.x, -facing.z)
	var desired := atan2(-ahead.x, -ahead.z)
	facing = Vector3.FORWARD.rotated(Vector3.UP, rotate_toward(current, desired, dt * 24.0))


func _tick_guard(dt: float) -> void:
	_guard_recovery = maxf(0.0, _guard_recovery - dt)
	if _guard_time > 0:
		_guard_time = maxf(0.0, _guard_time - dt)
		if _guard_time == 0.0:
			# Normal held guard stays up; releasing and clicking again
			# cannot make a fresh attempt until the missed tap recovers.
			_guard_recovery = PARRY_WHIFF_RECOVERY
	var down := Input.is_action_pressed("guard")
	var fresh := Input.is_action_just_pressed("guard") or (down and not _guard_held)
	_guard_held = down
	if not down:
		_guard_latched = false
	if _mode != "free":
		return
	if fresh and _guard_time <= 0.0 and _guard_recovery <= 0.0:
		_guard_time = PARRY_WINDOW + float(boon_effects.get("parry_window_bonus", 0.0))
		_guard_latched = down
	elif down and _guard_recovery <= 0.0:
		# Holding a press made during recovery never opens a second parry.
		_guard_latched = true


func _guard_active() -> bool:
	return _mode == "free" and (_guard_time > 0.0 or (_guard_held and _guard_latched))


func _physics_process(dt: float) -> void:
	if dead:
		return
	var move := Input.get_vector("move_left","move_right","move_up","move_down")
	var camera := get_viewport().get_camera_3d()
	var ahead := _camera_forward(camera)
	var move_dir := _move_direction(camera, move, ahead)
	resources.tick(dt, _mode == "free" and not Input.is_action_pressed("guard"))
	_dry_timer = maxf(0.0, _dry_timer - dt)
	_tick_guard(dt)
	_buffer_left = maxf(0.0, _buffer_left - dt)
	_push_cd = maxf(0.0, _push_cd - dt)
	_roll_cd = maxf(0.0, _roll_cd - dt)
	_chain_left = maxf(0.0, _chain_left - dt)
	_flash = maxf(0.0, _flash - dt)
	if _buffer_left == 0:
		_queued = ""
	for action in ["dodge", "push", "pull", "heavy", "light"]:
		if InputMap.has_action(action) and Input.is_action_just_pressed(action):
			var window := DODGE_BUFFER if action == "dodge" else ATTACK_BUFFER
			if _mode == "free" or _duration - _age <= window:
				# A late click cannot displace a queued defensive roll.
				if _queued != "dodge" or action == "dodge":
					_queued = action
					_buffer_left = window
			break
	if _mode == "free":
		_track_look(ahead, dt)
		if _queued != "" and (_guard_time <= 0.0 or _queued == "dodge"):
			# Use the player's camera aim when committing, never choose an
			# enemy automatically. Subsequent camera turns cannot sweep a hit.
			facing = ahead
			_start(_queued, move_dir)
	if _mode != "free":
		_age += dt
		if _mode != "dodge" and not _struck and _age >= _impact_at:
			_struck = true
			_strike()
		if _age >= _duration:
			_mode = "free"
			_ribbon.hide()
			_age = 0
	if _mode == "dodge":
		# Immediate displacement earns the escape; decelerating before the
		# vulnerable tail keeps the return to movement from feeling sticky.
		var coast := smoothstep(0.12, _duration, _age)
		velocity = _roll_dir * lerpf(DODGE_BURST_SPEED, DODGE_EXIT_SPEED, coast)
	elif _mode != "free":
		# The attack still owns its timeline and facing. Regain footwork
		# progressively after the contact frame, not a full stop until recovery.
		var footwork := smoothstep(_impact_at, _duration, _age)
		var windup_speed := 1.85 if _mode == "heavy" else 2.65
		var recovered_speed := 5.95 if _mode == "heavy" else 7.10
		velocity = move_dir * lerpf(windup_speed, recovered_speed, footwork)
		if _age < _impact_at and _mode not in ["push", "pull"]:
			velocity += facing * (2.1 if _mode == "heavy" else 2.4)
	else:
		velocity = move_dir * (GUARD_SPEED if _guard_active() else RUN_SPEED)
	move_and_slide()
	_visual(dt, get_real_velocity().length(), _guard_active())


func _start(action: String, move_dir: Vector3) -> void:
	# Consume denied inputs too. Regeneration should not unexpectedly execute
	# an earlier button press after its action was refused.
	_queued = ""
	_buffer_left = 0.0
	if (action == "dodge" and _roll_cd > 0) or (action == "push" and _push_cd > 0):
		return
	_force_target = null
	if action == "pull":
		_force_target = _nearest_force_prop(PROP_PULL_REACH)
		if _force_target == null:
			_explain_denial("AIM AT A CRATE")
			return
	var paid := true
	match action:
		"dodge":
			paid = resources.spend_stamina(DODGE_STAMINA)
		"light":
			# Opening jab is cheap and quick. Chaining into the finisher is a commitment.
			var next_combo := (_combo % 3) + 1 if _chain_left > 0.0 else 1
			paid = resources.spend_stamina([LIGHT_STAMINA, 13.0, 21.0][next_combo - 1])
		"heavy":
			paid = resources.spend_stamina(HEAVY_STAMINA)
		"push":
			paid = resources.spend_magic(PUSH_MAGIC)
		"pull":
			paid = resources.spend_magic(PULL_MAGIC)
	if not paid:
		_force_target = null
		_explain_denial("NOT ENOUGH MAGIC" if action in ["push", "pull"] else "NOT ENOUGH STAMINA")
		return
	_age = 0
	_struck = false
	_mode = action
	if _guard_time > 0.0:
		_guard_time = 0.0
		_guard_recovery = PARRY_WHIFF_RECOVERY
	_guard_latched = false
	if action != "light":
		_chain_left = 0.0
	match action:
		"dodge":
			_roll_dir = move_dir.normalized() if move_dir.length_squared() > 0.04 else facing
			_duration = 0.31
			_roll_cd = 0.48 * float(boon_effects.get("dodge_cooldown_factor", 1.0))
		"push":
			_duration = 0.44
			_impact_at = 0.14
			_push_cd = 2.1 * float(boon_effects.get("push_cooldown_factor", 1.0))
			_arc(3.9, 0.55, 1.05, Color("#b790ff"))
		"pull":
			_duration = 0.45
			_impact_at = 0.16
			var distance := global_position.distance_to(_force_target.global_position)
			_arc(clampf(distance, 0.8, PROP_PULL_REACH), 0.26, 0.27, Color("#af9aff"))
		"heavy":
			_duration = 0.67
			_impact_at = 0.29
			_arc(2.5,0.20,1.14,Color("#ffcc78"))
		"light":
			_combo = (_combo % 3) + 1 if _chain_left > 0 else 1
			_duration = 0.68 if _combo == 3 else (0.42 if _combo == 1 else 0.40)
			_impact_at = 0.17 if _combo == 3 else 0.12
			_chain_left = _duration + 0.38
			_arc(2.2, 0.12, 1.15, Color("#72f3de"))

func _explain_denial(cue: String) -> void:
	if _dry_timer <= 0.0:
		_dry_timer = 0.38
		feedback.emit(cue)


func _force_prop_offset(prop: Node3D) -> Vector3:
	var offset := prop.global_position - global_position
	offset.y = 0.0
	return offset


func _can_move_prop(prop: Node3D, limit: float) -> bool:
	if not is_instance_valid(prop) or prop == self or prop.is_queued_for_deletion():
		return false
	if not prop.is_in_group("force_props") or not prop.has_method("apply_force"):
		return false
	var offset := _force_prop_offset(prop)
	var distance := offset.length()
	return distance >= PROP_MIN_GAP and distance <= limit and (offset / distance).dot(facing) >= PROP_ALIGNMENT and _clear_strike_path(prop)


func _nearest_force_prop(limit: float) -> Node3D:
	var selected: Node3D
	var nearest := INF
	for node in get_tree().get_nodes_in_group("force_props"):
		var prop := node as Node3D
		if not _can_move_prop(prop, limit):
			continue
		var distance := _force_prop_offset(prop).length_squared()
		if distance < nearest:
			nearest = distance
			selected = prop
	return selected


func _pull_prop() -> void:
	var prop := _force_target
	_force_target = null
	if not _can_move_prop(prop, PROP_PULL_REACH):
		feedback.emit("PULL LOST TARGET")
		return
	var toward_player := -_force_prop_offset(prop).normalized()
	prop.call("apply_force", toward_player, PROP_PULL_IMPULSE, self)
	feedback.emit("CRATE PULLED")
	impact.emit("PULL CONTACT", 0.34)


func _strike() -> void:
	if _mode == "pull":
		_pull_prop()
		return
	var reach: float = 2.2
	var power: int = 14 if _combo == 3 else 10
	var strain: int = 12 if _combo == 3 else 7
	var shove: float = 1.1
	var arc: float = 1.15
	if _mode == "push":
		reach = PROP_PUSH_REACH
		power = 4
		strain = 17
		shove = 8.8 * float(boon_effects.get("push_impulse_factor", 1.0))
		arc = 1.05
	elif _mode == "heavy":
		reach = 2.5
		power = 23
		strain = 29
		shove = 3.6
		arc = 1.14
	var contacted := false
	var caught_by_brace := false
	if _mode == "push":
		var prop := _nearest_force_prop(PROP_PUSH_REACH)
		if prop != null:
			prop.call("apply_force", _force_prop_offset(prop).normalized(), shove, self)
			feedback.emit("CRATE PUSHED")
			contacted = true
	for entity in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(entity) or not entity is Node3D or not entity.has_method("receive_strike") or entity.get("dead") == true:
			continue
		var delta_pos := (entity as Node3D).global_position-global_position
		delta_pos.y = 0.0
		var dst := delta_pos.length()
		var direction := delta_pos / dst if dst > 0.001 else facing
		if dst <= reach and direction.dot(facing) >= cos(arc) and _clear_strike_path(entity):
			var kind := StringName(_mode) if _mode in ["light", "heavy"] else &""
			var braced: bool = entity.call("receive_strike", roundi(power * attack_multiplier), strain, direction, shove, kind)
			caught_by_brace = caught_by_brace or braced
			contacted = contacted or not braced
	if caught_by_brace:
		feedback.emit("WARDEN BRACED")
		if not contacted:
			impact.emit("BLOCKED", 0.35)
	if contacted:
		match _mode:
			"heavy":
				impact.emit("HEAVY CONTACT", 0.72)
			"push":
				impact.emit("PUSH CONTACT", 0.50)
			_:
				impact.emit("BLADE CONTACT", 0.52 if _combo == 3 else 0.36)

func _clear_strike_path(target: Node3D) -> bool:
	var from := global_position + Vector3.UP * 0.92
	var to := Vector3(target.global_position.x, from.y, target.global_position.z)
	if from.distance_squared_to(to) < 0.0001:
		return true
	var excludes: Array[RID] = [get_rid()]
	if target is CollisionObject3D:
		excludes.append((target as CollisionObject3D).get_rid())
	# Track world geometry (1) and explicit relay cover (4); the group
	# determines whether it stops a strike, not an unrelated collision body.
	var query := PhysicsRayQueryParameters3D.create(from, to, 5, excludes)
	query.hit_from_inside = true
	var state := get_world_3d().direct_space_state
	for _step in 8:
		var hit := state.intersect_ray(query)
		if hit.is_empty():
			return true
		var obstacle := hit["collider"] as Node
		if is_instance_valid(obstacle) and obstacle.is_in_group("arena_cover"):
			return false
		excludes.append(hit["rid"])
		query.exclude = excludes
	return true

func reflected_bolt_damage(base_damage: int) -> int:
	return roundi(base_damage * float(boon_effects.get("reflected_damage_factor", 1.0)))

func reflected_chain_damage() -> int:
	return int(boon_effects.get("reflected_chain_damage", 0))

func receive_attack(damage: int, source: Vector3, reflectable: bool = false, block_cost: float = BLOCK_STAMINA) -> String:
	if dead or (_mode == "dodge" and _age < 0.22 + float(boon_effects.get("dodge_evade_bonus", 0.0))):
		return "evaded"
	var direction := source-global_position
	direction.y = 0
	var frontal := direction.length_squared() < 0.0001 or facing.dot(direction.normalized()) >= 0.35
	var guard_broken := false
	if frontal and _guard_active():
		if _guard_time > 0.0:
			_guard_time = 0
			_flash = 0.20
			_pose_event = "parry"
			_pose_left = 0.22
			resources.restore(4.0, 8.0)
			feedback.emit("BOLT RETURNED" if reflectable else "PARRY")
			return "parried"
		if resources.spend_stamina(block_cost):
			feedback.emit("GUARDED")
			_flash = 0.12
			_pose_event = "block"
			_pose_left = 0.24
			return "blocked"
		_guard_latched = false
		_guard_recovery = maxf(_guard_recovery, PARRY_WHIFF_RECOVERY)
		guard_broken = true
	# A clean hit wins a trade against a sword still winding up. Do not cancel
	# movement, rolls or recovery after a landed strike; never damage twice.
	if damage > 0 and _mode in ["light", "heavy"] and not _struck:
		_struck = true
		_duration = _age + 0.19
		_chain_left = 0.0
		_queued = ""
		_buffer_left = 0.0
		_ribbon.hide()
	hp = maxi(0, hp - maxi(0, damage))
	_flash = 0.18
	_pose_event = "guard_break" if guard_broken else "hit"
	_pose_left = 0.26 if guard_broken else 0.17
	feedback.emit(("GUARD BROKEN  −%d" if guard_broken else "HIT  −%d") % damage)
	if hp == 0:
		dead = true
		_ribbon.hide()
		_figure.rotate_object_local(Vector3.FORWARD, 1.35)
		_figure.position.y = 0.17
		velocity = Vector3.ZERO
		died.emit()
	return "hit"

func _arc(radius: float, width: float, spread: float, color: Color) -> void:
	var mesh := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(color,0.52)
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,material)
	for i in range(19):
		var phase := float(i)/18.0
		var theta := lerpf(-spread,spread,phase)
		var radial := Vector3(sin(theta),0,-cos(theta))
		var taper := sin(phase*PI)*0.85+0.15
		mesh.surface_add_vertex(radial * (radius-width*taper))
		mesh.surface_add_vertex(radial * radius)
	mesh.surface_end()
	_ribbon.mesh = mesh
	_ribbon.hide()

# Everything below drives meshes only. The actor, collision capsule, action
# clock, hit directions and i-frames never use any pose offsets.
func _rig_link(mesh: MeshInstance3D, from: Vector3, to: Vector3, width: float) -> void:
	var bone := to - from
	mesh.position = (from + to) * 0.5
	mesh.quaternion = Quaternion(Vector3.UP, bone.normalized()) if bone.length_squared() > 0.0001 else Quaternion.IDENTITY
	mesh.scale = Vector3(width, bone.length(), width)


func _pose_legs(dt: float, velocity_local: Vector3, hip_drop: float, braced: float, tuck: float) -> void:
	var speed := velocity_local.length()
	var target := minf(speed / RUN_SPEED, 1.0) if _mode != "dodge" else 0.0
	_gait_blend = move_toward(_gait_blend, target, dt * (9.0 if speed > 0.05 else 13.0))
	var stride_m := lerpf(0.70, 1.92, _gait_blend)
	var heading := velocity_local.normalized()
	if speed > 0.05 and _mode != "dodge":
		_gait_phase = fposmod(_gait_phase + speed * dt / stride_m, 1.0)
	if _gait_blend < 0.001:
		_gait_phase = 0.0
	var plant_fraction := 0.58
	var half_stride := stride_m * plant_fraction * 0.5
	for i in _feet.size():
		var side := float(i * 2 - 1)
		var phase := fposmod(_gait_phase + float(i) * 0.5, 1.0)
		var grounded := phase < plant_fraction
		var flight := clampf((phase - plant_fraction) / (1.0 - plant_fraction), 0.0, 1.0)
		# Stance foot goes straight backwards relative to travel, cancelling
		# translation for that part of the cycle. Swing returns it in an arc.
		var step := remap(phase, 0.0, plant_fraction, half_stride, -half_stride) if grounded else lerpf(-half_stride, half_stride, smoothstep(0.0, 1.0, flight))
		var lift := 0.0 if grounded else sin(PI * flight) * 0.22
		var foot := Vector3(side * (0.23 + braced * 0.10), 0.11, 0.02 - side * braced * 0.16)
		foot += heading * step * _gait_blend + Vector3.UP * lift * _gait_blend
		foot = foot.lerp(Vector3(side * 0.29, 0.48, 0.19), tuck)
		_feet[i].position = foot
		_feet[i].rotation = Vector3(tuck * 0.57 + lift * 1.75 * _gait_blend * cos(PI * flight), -side * 0.17, 0)
		var ankle := foot + Vector3(0.0, 0.075, 0.075)
		var hip := Vector3(side * 0.20, 0.84 - hip_drop, 0.03)
		var axis := (ankle - hip).normalized()
		var bend_dir := (Vector3.FORWARD - axis * Vector3.FORWARD.dot(axis)).normalized()
		var bend := sqrt(maxf(0.012, 0.39 * 0.39 - (ankle - hip).length_squared() * 0.25))
		var knee := (hip + ankle) * 0.5 + bend_dir * minf(0.30, bend + tuck * 0.10)
		_knees[i].position = knee
		_rig_link(_thighs[i], hip, knee, 0.27)
		_rig_link(_shins[i], knee, ankle, 0.21)


func _visual(dt: float, _speed: float, guarding: bool) -> void:
	var yaw := atan2(-facing.x,-facing.z)
	var yaw_basis := Basis(Vector3.UP, yaw)
	var walk := get_real_velocity().rotated(Vector3.UP, -yaw)
	walk.y = 0.0
	_figure.transform = Transform3D(yaw_basis, Vector3.ZERO)
	_pose_left = maxf(0.0, _pose_left - dt)
	var braced := 0.0
	var hip_drop := 0.035 * absf(cos(_gait_phase * TAU)) * _gait_blend
	var tuck := 0.0
	var torso_pitch := clampf(walk.z / RUN_SPEED, -1.0, 1.0) * 0.12
	var torso_lean := clampf(walk.x / RUN_SPEED, -1.0, 1.0) * -0.13
	var windup_twist := 0.0
	var drive := 0.0
	_arm.position = BLADE_REST
	_off_arm.position = FREE_ARM_REST
	_arm.rotation = Vector3(-0.08,-0.20,0.03)
	_off_arm.rotation = Vector3(0.16, 0.15, -0.12)
	_blade_guard_blend = move_toward(_blade_guard_blend, 1.0 if guarding else 0.0, dt * (21.0 if guarding else 12.0))
	# Contact glints are strictly sword-local. Blocking never creates a shield.
	_blade_mat.emission = Color("#6bffef")
	_blade_mat.emission_energy_multiplier = 1.30
	_visor.scale.x = 0.48 if _flash > 0 else 0.37
	match _mode:
		"dodge":
			var phase := clampf(_age / _duration, 0.0, 1.0)
			tuck = smoothstep(0.03, 0.29, phase) * (1.0 - smoothstep(0.62, 0.96, phase))
			hip_drop = 0.14 * tuck
			var theta := TAU * smoothstep(0.10, 0.94, phase)
			var local_axis := Vector3.UP.cross(_roll_dir.rotated(Vector3.UP, -yaw)).normalized()
			var spin := Basis(local_axis, theta)
			var pivot := Vector3.UP * 0.73
			var centre := Vector3.UP * (0.73 - 0.19 * tuck)
			_figure.transform = Transform3D(yaw_basis * spin, yaw_basis * (centre - spin * pivot))
			walk = Vector3.ZERO
			torso_pitch = 0.34 * tuck
			torso_lean = 0.0
			_arm.rotation = Vector3(0.57 * tuck, -1.18 * tuck, 0.35 * tuck)
			_off_arm.rotation = Vector3(0.53 * tuck, 0.72 * tuck, -0.24 * tuck)
		"heavy", "light", "push", "pull":
			var heavy := _mode == "heavy"
			var push := _mode == "push"
			var pull := _mode == "pull"
			var swing_dir := -1.0 if (_mode == "light" and _combo == 2) else 1.0
			var load_end := _impact_at * (0.70 if heavy else 0.55)
			var release_end := minf(_duration - 0.06, _impact_at + (_impact_at - load_end))
			var load := smoothstep(0.0, load_end, _age)
			var release := smoothstep(load_end, release_end, _age)
			var ease_out := 1.0 - smoothstep(release_end, _duration, _age)
			var transfer := load * ease_out
			windup_twist = lerpf(-0.34, 0.32, release) * transfer * swing_dir
			drive = (release * 0.16 - (1.0 - release) * 0.05) * transfer
			braced = transfer * (1.0 if heavy else 0.58)
			hip_drop += transfer * (0.13 if heavy else 0.065)
			torso_pitch += lerpf(0.22,-0.28,release) * transfer
			if heavy:
				_arm.rotation = Vector3(lerpf(1.55,-0.72,release)*transfer, 0.30*(1.0-release)*transfer, 0.54*transfer)
				_off_arm.rotation = Vector3(0.79*transfer, -0.45*transfer, -0.35*transfer)
			elif push:
				_arm.rotation = Vector3(-0.16, 0.67*transfer, 0.25*transfer)
				_off_arm.rotation = Vector3(0.28, lerpf(0.84,-0.18,release)*transfer, -0.44*transfer)
			elif pull:
				_arm.rotation = Vector3(-0.17, 0.78*transfer, 0.20*transfer)
				_off_arm.position += Vector3(-0.02,0.05,lerpf(-0.28,0.17,release))*transfer
				_off_arm.rotation = Vector3(lerpf(0.16,0.85,release)*transfer, -0.44*transfer, -0.14*transfer)
			else:
				_arm.rotation.y = lerpf(-0.20,lerpf(1.43,-1.43,release)*swing_dir,transfer)
				_arm.rotation.z = 0.27 * transfer
				_off_arm.rotation.y = 0.35 * transfer * swing_dir
			_ribbon.visible = _age >= _impact_at and _age <= _impact_at + 0.14
			var ring := clampf((_age - _impact_at) / 0.14, 0.0, 1.0)
			_ribbon.scale = Vector3.ONE * (lerpf(1.0, 0.74, ring) if pull else lerpf(0.82, 1.0, clampf((_age - _impact_at + 0.04) * 8.0, 0.0, 1.0)))
		_:
			if _gait_blend > 0.03:
				_arm.rotation.x -= cos(_gait_phase * TAU) * 0.26 * _gait_blend
				_off_arm.rotation.x += cos(_gait_phase * TAU) * 0.57 * _gait_blend
			if _blade_guard_blend > 0.0 or (_pose_left > 0.0 and _pose_event in ["parry", "block"]):
				var brace := _blade_guard_blend
				if _pose_event in ["parry", "block"]:
					brace = maxf(brace, smoothstep(0.0, 0.11, _pose_left))
				braced = 0.85 * brace
				hip_drop += 0.11 * brace
				torso_pitch -= 0.12 * brace
				_pose_sword_defence(brace)
	var recoil := smoothstep(0.0, 0.16, _pose_left)
	if _mode != "dodge" and recoil > 0.0:
		match _pose_event:
			"parry":
				torso_pitch += 0.12 * recoil
				windup_twist -= 0.28 * recoil
				hip_drop += 0.04 * recoil
			"block":
				torso_pitch += 0.31 * recoil
				torso_lean += 0.11 * recoil
				hip_drop += 0.10 * recoil
			"guard_break", "hit":
				torso_pitch += 0.37 * recoil
				torso_lean += 0.19 * recoil
				hip_drop += 0.09 * recoil
				if _mode == "free" and _pose_event == "guard_break":
					_arm.rotate_object_local(Vector3.RIGHT, -0.67 * recoil)
	# Tilt the torso around its belt so shoulder weight doesn't lift the shoes.
	var waist := Vector3.UP * 0.77
	var posture := Basis.from_euler(Vector3(torso_pitch, windup_twist, torso_lean))
	_body.transform = Transform3D(posture, waist - posture * waist + Vector3(0, -hip_drop, -drive))
	_pose_legs(dt, walk, hip_drop, braced, tuck)

func _pose_sword_defence(brace: float) -> void:
	# Blade crosses the upper body; off palm comes in under the hilt.
	var blade_dir := Vector3(-0.86, 0.54, -0.23)
	var hands := BLADE_BRACE
	var support := 1.0
	var flash := 0.0
	if _pose_event == "parry" and _pose_left > 0.0:
		var phase := 1.0 - _pose_left / 0.22
		var flick := smoothstep(0.0, 0.19, phase) * (1.0 - smoothstep(0.30, 1.0, phase))
		# Brush the incoming attack across with a quick rising cut.
		blade_dir = blade_dir.lerp(Vector3(0.47, 0.91, -0.47), flick)
		hands += Vector3(0.12, 0.11, -0.15) * flick
		support *= 1.0 - 0.59 * flick
		flash = (1.0 - smoothstep(0.06, 0.46, phase)) * 2.8
	elif _pose_event == "block" and _pose_left > 0.0:
		var phase := 1.0 - _pose_left / 0.24
		var weight := 1.0 - smoothstep(0.04, 0.92, phase)
		# A held block absorbs the blow at the blade, hands and shoulders.
		blade_dir += Vector3(-0.14, -0.18, 0.47) * weight
		hands += Vector3(-0.04, -0.10, 0.13) * weight
		_blade_mat.emission = Color("#ffe09b")
		flash = (1.0 - smoothstep(0.00, 0.38, phase)) * 1.50
	_arm.position = BLADE_REST.lerp(hands, brace)
	var goal := Basis.looking_at(blade_dir.normalized(), Vector3.UP)
	_arm.quaternion = _arm.quaternion.slerp(goal.get_rotation_quaternion(), brace)
	_off_arm.position = FREE_ARM_REST.lerp(Vector3(-0.32, 1.13, -0.11), brace * support)
	_off_arm.rotation = _off_arm.rotation.lerp(Vector3(-0.46, -1.14, 0.79), brace * support)
	_blade_mat.emission_energy_multiplier = 1.30 + flash
