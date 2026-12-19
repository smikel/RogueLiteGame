extends SceneTree
## Run from the project root: godot --headless --fixed-fps 60 --path . --script res://tests/third_person_smoke.gd
## Exercises the main scene with mapped input events. Headless only: not a visual/performance test.

var arena: Node
var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _tick(n: int) -> void:
	for _i in range(n):
		await physics_frame

func _event(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	_event(event)

func _mouse(button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	_event(event)

func _mouse_look(delta: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = delta
	event.screen_relative = delta
	_event(event)

func _check(ok: bool, description: String) -> bool:
	if ok:
		passed += 1
		print("PASS  ", description)
	else:
		failed += 1
		printerr("FAIL  ", description)
	return ok

func _exit() -> void:
	if is_instance_valid(arena):
		arena.queue_free()
		await _tick(3)
	print("Third-person combat smoke: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)

func _enemies() -> Array[Node]:
	var foes: Array[Node] = []
	for foe in get_nodes_in_group("enemies"):
		if is_instance_valid(foe) and not foe.get("dead") and not foe.is_queued_for_deletion():
			foes.append(foe)
	return foes

func _settle_fresh() -> CharacterBody3D:
	arena.call("reset_arena")
	await _tick(5)
	for foe in _enemies():
		foe.set_physics_process(false)
	return arena.get("player")

func _xz(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _forward(camera: Camera3D) -> Vector3:
	return _xz(-camera.global_transform.basis.z).normalized()

func _maps(button: MouseButton, action: StringName) -> bool:
	if not InputMap.has_action(action):
		return false
	for event in InputMap.action_get_events(action):
		if event is InputEventMouseButton and event.button_index == button:
			return true
	return false

func _source(player: CharacterBody3D) -> Vector3:
	var direction: Vector3 = player.get("facing")
	return player.global_position + direction.normalized() * 1.6

func _run() -> void:
	seed(34510)
	var scene_path := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	var scene := load(scene_path) as PackedScene if not scene_path.is_empty() else null
	if not _check(scene != null, "configured game entry loads"):
		_exit()
		return
	arena = scene.instantiate()
	root.add_child(arena)
	current_scene = arena
	arena._audio.enabled = false # Fixed-fps input tests do not run against the real-time audio clock.
	await _tick(8)
	var player := await _settle_fresh()
	var cam := root.get_camera_3d()
	if not _check(cam != null and is_instance_valid(player), "main scene spawns a camera and player"):
		_exit()
		return
	var guard_action: StringName = &"guard" if _maps(MOUSE_BUTTON_RIGHT, &"guard") else &"parry"
	_check(_maps(MOUSE_BUTTON_LEFT, &"light") and not _maps(MOUSE_BUTTON_RIGHT, &"light"), "LMB is light strike; RMB cannot light strike")
	_check(_maps(MOUSE_BUTTON_RIGHT, guard_action) and not _maps(MOUSE_BUTTON_LEFT, guard_action) and not _maps(MOUSE_BUTTON_RIGHT, &"heavy"), "RMB maps to guard/parry and not heavy attack")
	var offset: Vector3 = cam.global_position - player.global_position
	var early_forward := _forward(cam)
	_check(cam.projection == Camera3D.PROJECTION_PERSPECTIVE and _xz(offset).dot(early_forward) < -1.0 and offset.y > 0.5 and offset.y < _xz(offset).length() * 1.1, "perspective camera sits behind and above the player rather than overhead")

	var old_forward := early_forward
	var look_start := player.global_position
	var captured := DisplayServer.get_name() != "headless"
	if captured:
		_check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "live match captures mouse for third-person look")
		for _i in range(8):
			_mouse_look(Vector2(23, 0))
			await _tick(1)
	else:
		# The headless display driver cannot capture a mouse. Exercise the exact
		# orbit method the capture adapter calls; the next test still injects W.
		cam.call("orbit", Vector2(0.5, 0))
	await _tick(14)
	var new_forward := _forward(cam)
	var method := "captured horizontal mouse input" if captured else "headless orbit input"
	_check(old_forward.dot(new_forward) < 0.97 and player.global_position.distance_to(look_start) < 0.05, method + " turns camera without moving the player")
	var before := player.global_position
	_key(KEY_W, true)
	await _tick(13)
	_key(KEY_W, false)
	await _tick(2)
	var along := _xz(player.global_position - before)
	_check(along.length() > 0.25 and along.normalized().dot(new_forward) > 0.92, "physical W advances along the turned camera heading")

	player = await _settle_fresh()
	var near_targets := _enemies()
	if not _check(not near_targets.is_empty(), "room contains real enemies"):
		_exit()
		return
	var target := near_targets[0] as CharacterBody3D
	target.global_position = _source(player)
	var target_start := int(target.get("hp"))
	_mouse(MOUSE_BUTTON_LEFT, true)
	await _tick(22)
	var one_strike := int(target.get("hp"))
	await _tick(55)
	_check(one_strike < target_start and int(target.get("hp")) == one_strike, "one physical LMB hold delivers one strike, not sustained auto-attacks")
	_mouse(MOUSE_BUTTON_LEFT, false)
	await _tick(4)
	if is_instance_valid(target):
		target.global_position = _source(player)
		_mouse(MOUSE_BUTTON_LEFT, true)
		await _tick(26)
		_mouse(MOUSE_BUTTON_LEFT, false)
		_check(not is_instance_valid(target) or int(target.get("hp")) < one_strike, "a fresh deliberate LMB click can strike again")

	player = await _settle_fresh()
	var hp_before := int(player.get("hp"))
	_mouse(MOUSE_BUTTON_RIGHT, true)
	await _tick(2)
	var first := str(player.call("receive_attack", 7, _source(player), true))
	_mouse(MOUSE_BUTTON_RIGHT, false)
	await _tick(4)
	_check(first == "parried" and int(player.get("hp")) == hp_before, "physical RMB produces a timed frontal parry")
	await _tick(85)
	_mouse(MOUSE_BUTTON_RIGHT, true)
	# No incoming attack: the initial parry window expires unspent.
	await _tick(16)
	_mouse(MOUSE_BUTTON_RIGHT, false)
	await _tick(1)
	_mouse(MOUSE_BUTTON_RIGHT, true)
	await _tick(2)
	var hurried := str(player.call("receive_attack", 7, _source(player), true))
	_mouse(MOUSE_BUTTON_RIGHT, false)
	_check(hurried != "parried", "rapid RMB re-tap after a whiff does not reopen the parry window")
	await _tick(80)
	_mouse(MOUSE_BUTTON_RIGHT, true)
	await _tick(2)
	var recovered := str(player.call("receive_attack", 7, _source(player), true))
	_mouse(MOUSE_BUTTON_RIGHT, false)
	_check(recovered == "parried", "RMB parry works again after recovery")

	# The combat smoke covers whole fights. Here dispatch actual death signals
	# to test the first-room HUD transition and the real physical number key.
	for foe in _enemies():
		foe.call("receive_strike", 999, 0, Vector3.FORWARD, 0.0)
	await _tick(6)
	_check(arena.get("phase") == "WON" and arena.get("room_index") == 1, "room-one clear waits for a boon")
	_key(KEY_2, true)
	await _tick(3)
	_key(KEY_2, false)
	await _tick(6)
	_check(arena.get("phase") == "FIGHT" and arena.get("room_index") == 2 and arena.get("active_boon") == &"mirror_edge" and _enemies().size() == 3, "physical 2 selects Mirror Edge and enters the three-enemy rematch")
	_key(KEY_R, true)
	await _tick(3)
	_key(KEY_R, false)
	await _tick(4)
	_check(arena.get("phase") == "FIGHT" and arena.get("room_index") == 1 and _enemies().size() == 2, "physical R restores room one and its two enemies")
	_exit()
