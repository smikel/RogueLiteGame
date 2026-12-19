extends Camera3D
## Perspective orbit around a shoulder-height pivot. Input heading is not tied to follow lag.
signal pause_requested

@export var boom_length := 5.1
@export var shoulder_offset := 0.36
@export var pivot_height := 1.42
@export var follow_rate := 18.0
@export var obstruction_mask: int = 1
@export var mouse_sensitivity := 0.00265
@export var stick_speed := 2.55

const PITCH_DEFAULT := deg_to_rad(15.0)
const PITCH_MIN := deg_to_rad(-6.0)
const PITCH_MAX := deg_to_rad(32.0)
const STICK_DEADZONE := 0.20
const OBSTRUCTION_RADIUS := 0.24

var yaw := 0.0
var pitch := PITCH_DEFAULT
var target: Node3D
var active := false
var impact_strength: float = 0.0
var impact_motion_enabled: bool = true
var _impact_age: float = 0.0

var _focus := Vector3.ZERO
var _length := 0.0
var _exclude: Array[RID] = []
var _sphere := SphereShape3D.new()


func _ready() -> void:
	projection = PROJECTION_PERSPECTIVE
	fov = 62.0
	near = 0.055
	far = 110.0
	process_physics_priority = 10
	_sphere.radius = OBSTRUCTION_RADIUS
	if is_instance_valid(target):
		set_target(target, true)


func set_target(node: Node3D, snap: bool = true) -> void:
	target = node
	impact_strength = 0.0
	_impact_age = 0.0
	_exclude.clear()
	if not is_instance_valid(node):
		return
	if node is CollisionObject3D:
		_exclude.append((node as CollisionObject3D).get_rid())
	if not snap:
		return
	var direction: Vector3 = -node.global_basis.z
	var facing: Variant = node.get("facing")
	if facing is Vector3:
		direction = facing
	direction.y = 0.0
	if direction.length_squared() > 0.001:
		yaw = atan2(-direction.x, -direction.z)
	pitch = PITCH_DEFAULT
	_focus = _pivot()
	_length = boom_length
	if is_inside_tree():
		_apply_pose()


func set_active(value: bool) -> void:
	## Call on entering or leaving play; caller owns pause/reward and menu input.
	active = value
	var mode := Input.MOUSE_MODE_CAPTURED if value else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode


func add_impact(amount: float) -> void:
	if not active or not impact_motion_enabled:
		return
	impact_strength = maxf(impact_strength, clampf(amount, 0.0, 1.0))
	_impact_age = 0.0


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func movement_direction(input: Vector2) -> Vector3:
	## For Input.get_vector(left, right, forward, back), keep analogue magnitude.
	return forward().cross(Vector3.UP) * input.x - forward() * input.y


func orbit(motion: Vector2) -> void:
	## Positive values look right/down. Radians; shared by mouse and stick.
	yaw = wrapf(yaw - motion.x, -PI, PI)
	pitch = clampf(pitch + motion.y, PITCH_MIN, PITCH_MAX)


func _unhandled_input(event: InputEvent) -> void:
	if not active or not current:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if pause_requested.has_connections():
			pause_requested.emit()
		else:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		orbit(event.screen_relative * mouse_sensitivity)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(target):
		return
	if active and current:
		var pads := Input.get_connected_joypads()
		var stick := Vector2.ZERO
		if not pads.is_empty():
			stick = Vector2(Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_X), Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_Y))
		var magnitude := stick.length()
		if magnitude > STICK_DEADZONE:
			var response := clampf((magnitude - STICK_DEADZONE) / (1.0 - STICK_DEADZONE), 0.0, 1.0)
			orbit(stick.normalized() * response * response * stick_speed * delta)
	_impact_age += delta
	impact_strength = maxf(0.0, impact_strength - 7.5 * delta)
	var desired := _pivot()
	if _focus.distance_squared_to(desired) >= 6.0:
		_focus = desired
	else:
		_focus = _focus.lerp(desired, 1.0 - exp(-follow_rate * delta))
	var allowed := _safe_length()
	# Retract immediately to stay outside walls; return to range gradually.
	if allowed < _length:
		_length = allowed
	else:
		_length = lerpf(_length, allowed, 1.0 - exp(-8.0 * delta))
	_apply_pose()


func _pivot() -> Vector3:
	return target.global_position + Vector3.UP * pivot_height + forward().cross(Vector3.UP) * shoulder_offset


func _boom_direction() -> Vector3:
	return -forward() * cos(pitch) + Vector3.UP * sin(pitch)


func _apply_pose() -> void:
	global_position = _focus + _boom_direction() * maxf(_length, 0.07)
	var nudge := Vector3.ZERO
	if impact_motion_enabled and active:
		nudge = Vector3.UP * (0.12 * impact_strength * cos(_impact_age * 24.0))
	look_at(_focus + nudge, Vector3.UP)


func _safe_length() -> float:
	if obstruction_mask == 0:
		return boom_length
	var world := get_world_3d()
	if world == null:
		return boom_length
	var motion := _boom_direction() * boom_length
	var state := world.direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _sphere
	query.transform = Transform3D(Basis.IDENTITY, _focus)
	query.motion = motion
	query.collision_mask = obstruction_mask
	query.exclude = _exclude
	var reach: PackedFloat32Array = state.cast_motion(query)
	var allowed := boom_length
	if not reach.is_empty() and reach[0] < 1.0:
		allowed = reach[0] * boom_length - near
	# Sweeps can skip a shape they're already touching; a centre ray handles thin geometry.
	var ray := PhysicsRayQueryParameters3D.create(_focus, _focus + motion, obstruction_mask, _exclude)
	ray.hit_from_inside = true
	var hit := state.intersect_ray(ray)
	if not hit.is_empty():
		var impact: Vector3 = hit["position"]
		allowed = minf(allowed, _focus.distance_to(impact) - OBSTRUCTION_RADIUS)
	return maxf(allowed, 0.07)
