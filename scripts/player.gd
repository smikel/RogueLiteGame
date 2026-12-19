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

var max_hp: int = 100
var hp: int = 100
var dead: bool = false
var facing: Vector3 = Vector3.FORWARD
var boon_effects: Dictionary = {}
var attack_multiplier: float = 1.0

var _body := Node3D.new()
var _arm := Node3D.new()
var _blade: MeshInstance3D
var _feet: Array[MeshInstance3D] = []
var _ward: MeshInstance3D
var _ward_mat: StandardMaterial3D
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
var _tilt: float = 0.0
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
	add_child(_body)
	var dark := _mat(Color("#152539"))
	var cloth := _mat(Color("#28616d"))
	var brass := _mat(Color("#e8a74d"))
	var light := _mat(Color("#6bffef"), true)
	var box := BoxMesh.new()
	for side in [-1.0, 1.0]:
		var foot := _piece(_body, box, Vector3(float(side)*0.21,0.18,0.02), Vector3(0.27,0.34,0.43),dark)
		foot.rotation.y = float(side)*-0.13
		_feet.append(foot)
	_piece(_body,_prism(7,0.37,0.52),Vector3(0,0.66,0),Vector3(1,0.57,0.85),cloth)
	_piece(_body,_prism(6,0.49,0.32),Vector3(0,1.03,0),Vector3(1,0.44,0.75),dark)
	_piece(_body,_prism(7,0.30,0.53),Vector3(0,1.21,0.02),Vector3(1.12,0.22,0.88),brass)
	_piece(_body,_prism(8,0.21,0.31),Vector3(0,1.47,-0.015),Vector3(1,0.39,1),cloth)
	_visor = _piece(_body,box,Vector3(0,1.50,-0.25),Vector3(0.37,0.075,0.08),light)
	_body.add_child(_arm)
	_arm.position = Vector3(0.36,0.93,-0.07)
	_piece(_arm,box,Vector3(0,0,-0.19),Vector3(0.11,0.12,0.36),brass)
	_blade = _piece(_arm,_prism(4,0.02,0.11),Vector3(0,0,-0.89),Vector3(1,1.11,0.66),light)
	_blade.rotation.x = -PI/2.0
	_ward_mat = _mat(Color("#78efff"), true)
	_ward = _piece(_body,_prism(6,0.43,0.35),Vector3(-0.2,0.88,-0.51),Vector3(1,0.09,1),_ward_mat)
	_ward.rotation.x = PI/2.0
	_ward.hide()
	_body.add_child(_ribbon)
	_ribbon.position.y = 0.78
	_ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ribbon.hide()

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
	_tick_guard(dt)
	_buffer_left = maxf(0.0, _buffer_left - dt)
	_push_cd = maxf(0.0, _push_cd - dt)
	_roll_cd = maxf(0.0, _roll_cd - dt)
	_chain_left = maxf(0.0, _chain_left - dt)
	_flash = maxf(0.0, _flash - dt)
	if _buffer_left == 0:
		_queued = ""
	for action in ["dodge", "push", "heavy", "light"]:
		if Input.is_action_just_pressed(action):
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
		if _age < _impact_at and _mode != "push":
			velocity += facing * (2.1 if _mode == "heavy" else 2.4)
	else:
		velocity = move_dir * (GUARD_SPEED if _guard_active() else RUN_SPEED)
	move_and_slide()
	_visual(dt, get_real_velocity().length(), _guard_active())


func _start(action: String, move_dir: Vector3) -> void:
	if (action == "dodge" and _roll_cd > 0) or (action == "push" and _push_cd > 0):
		return
	_queued = ""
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
		"heavy":
			_duration = 0.67
			_impact_at = 0.29
			_arc(2.5,0.20,1.14,Color("#ffcc78"))
		"light":
			_combo = (_combo % 3) + 1 if _chain_left > 0 else 1
			_duration = 0.54 if _combo == 3 else (0.42 if _combo == 1 else 0.40)
			_impact_at = 0.17 if _combo == 3 else 0.12
			_chain_left = _duration + 0.38
			_arc(2.2, 0.12, 1.15, Color("#72f3de"))

func _strike() -> void:
	var reach: float = 2.2
	var power: int = 14 if _combo == 3 else 10
	var strain: int = 12 if _combo == 3 else 7
	var shove: float = 1.1
	var arc: float = 1.15
	if _mode == "push":
		reach = 3.9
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
	for entity in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(entity) or not entity is Node3D or not entity.has_method("receive_strike") or entity.get("dead") == true:
			continue
		var delta_pos := (entity as Node3D).global_position-global_position
		delta_pos.y = 0.0
		var dst := delta_pos.length()
		var direction := delta_pos / dst if dst > 0.001 else facing
		if dst <= reach and direction.dot(facing) >= cos(arc):
			entity.call("receive_strike",roundi(power * attack_multiplier),strain,direction,shove)
			contacted = true
	if contacted:
		match _mode:
			"heavy":
				impact.emit("HEAVY CONTACT", 0.72)
			"push":
				impact.emit("PUSH CONTACT", 0.50)
			_:
				impact.emit("BLADE CONTACT", 0.52 if _combo == 3 else 0.36)

func reflected_bolt_damage(base_damage: int) -> int:
	return roundi(base_damage * float(boon_effects.get("reflected_damage_factor", 1.0)))

func receive_attack(damage: int, source: Vector3, reflectable: bool = false) -> String:
	if dead or (_mode == "dodge" and _age < 0.22 + float(boon_effects.get("dodge_evade_bonus", 0.0))):
		return "evaded"
	var direction := source-global_position
	direction.y = 0
	var frontal := direction.length_squared() < 0.0001 or facing.dot(direction.normalized()) >= 0.35
	if frontal and _guard_active():
		if _guard_time > 0.0:
			_guard_time = 0
			_flash = 0.20
			feedback.emit("BOLT RETURNED" if reflectable else "PARRY")
			return "parried"
		feedback.emit("GUARDED")
		_flash = 0.08
		return "blocked"
	hp = maxi(0, hp - maxi(0, damage))
	_flash = 0.18
	feedback.emit("HIT  −%d" % damage)
	if hp == 0:
		dead = true
		_ribbon.hide()
		_ward.hide()
		_body.rotation.z = -1.35
		_body.position.y = 0.17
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

func _visual(dt: float, speed: float, guarding: bool) -> void:
	_body.rotation.y = atan2(-facing.x,-facing.z)
	var gait_target := clampf(speed / RUN_SPEED, 0.0, 1.0) if _mode != "dodge" else 0.0
	_gait_blend = move_toward(_gait_blend, gait_target, 12.0 * dt)
	_gait_phase = fposmod(_gait_phase + dt * minf(speed, RUN_SPEED) * 2.25, TAU)
	var local_velocity := get_real_velocity().rotated(Vector3.UP, -_body.rotation.y)
	var stride_forward := clampf(local_velocity.z / RUN_SPEED, -1.0, 1.0)
	var stride_side := clampf(local_velocity.x / RUN_SPEED, -1.0, 1.0)
	for i in _feet.size():
		var foot := _feet[i]
		var step := _gait_phase + float(i) * PI
		var swing := cos(step) * 0.22 * _gait_blend
		var side := -1.0 if i == 0 else 1.0
		foot.position = Vector3(side * 0.21 + stride_side * swing,
			0.18 + maxf(0.0, sin(step)) * 0.09 * _gait_blend,
			0.02 + stride_forward * swing)
	_body.position.y = absf(sin(_gait_phase)) * 0.055 * _gait_blend
	_tilt = move_toward(_tilt,0.0,dt*5.0)
	_body.rotation.x = stride_forward * 0.10 if _mode == "free" else 0.0
	_arm.rotation = Vector3(0,-0.18,0)
	_ward.visible = guarding
	var quick_guard := _guard_time > 0.0
	_ward_mat.emission_energy_multiplier = 1.9 if quick_guard else 0.55
	_ward.scale.x = 1.38 if quick_guard or _flash > 0 else 0.84
	_visor.scale.x = 0.48 if _flash > 0 else 0.37
	match _mode:
		"dodge":
			var rot_axis := _roll_dir.rotated(Vector3.UP,-_body.rotation.y)
			var roll := TAU * _age / _duration
			_body.rotation.x = rot_axis.z*roll
			_tilt = -rot_axis.x*roll
			_body.position.y = 0.15 + sin(PI*_age/_duration)*0.34
		"push", "heavy", "light":
			var t := _age / _duration
			var swing_dir := -1.0 if _mode == "light" and _combo == 2 else 1.0
			# Cross the target at impact rather than start the follow-through
			# after damage has already appeared.
			var windup_end := _impact_at * 0.56
			var follow_end := _impact_at + (_impact_at - windup_end)
			if _age < windup_end:
				_arm.rotation.y = lerpf(-0.18,1.48 * swing_dir,smoothstep(0.0,windup_end,_age))
			else:
				var swing := smoothstep(windup_end,follow_end,_age)
				var recover := smoothstep(follow_end,_duration,_age)
				_arm.rotation.y = lerpf(lerpf(1.48,-1.48,swing)*swing_dir,-0.18,recover)
			_arm.rotation.z = (0.72 if _mode == "heavy" else 0.25)*sin(t*PI)
			_ribbon.visible = _age >= _impact_at and _age <= _impact_at+0.14
			_ribbon.scale = Vector3.ONE * lerpf(0.82,1.0,clampf((_age-_impact_at+0.04)*8.0,0.0,1.0))
		_:
			if guarding:
				_arm.rotation.y = -0.95
	_body.rotation.z = _tilt if _mode == "dodge" else stride_side * -0.12

