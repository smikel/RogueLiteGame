extends SceneTree
## Actual shipping scene, Godot headless:
## godot --headless --fixed-fps 60 --path . --script res://tests/brief_milestones_smoke.gd
## Controlled placements isolate prop contacts and boss timing; the actions,
## damage, callbacks, room transition and restart are game behavior.

var arena: Node
var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _ticks(n: int = 1) -> void:
	for _i in range(n):
		await physics_frame

func _input(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _key(key: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	_input(event)

func _mouse(button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	_input(event)

func _tap(key: Key) -> void:
	_key(key, true)
	await _ticks(3)
	_key(key, false)
	await _ticks(3)

func _check(ok: bool, name: String, detail: String = "") -> bool:
	if ok:
		passed += 1
		print("PASS  ", name, detail)
	else:
		failed += 1
		printerr("FAIL  ", name, detail)
	return ok

func _finish() -> void:
	if is_instance_valid(arena):
		arena.queue_free()
		await _ticks(3)
	print("Native brief milestones: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)

func _group(label: StringName) -> Array:
	return get_nodes_in_group(label).filter(func(node): return is_instance_valid(node) and not node.is_queued_for_deletion())

func _foes() -> Array:
	return _group(&"enemies").filter(func(node): return not bool(node.get("dead")))

func _freeze_foes() -> void:
	for enemy in _foes():
		enemy.set_physics_process(false)

func _neutral_pose(player: CharacterBody3D, at: Vector3) -> void:
	player.global_position = at
	player.set("facing", Vector3.FORWARD)
	root.get_camera_3d().call("set_target", player, true)

func _push_trial() -> void:
	var player := arena.get("player") as CharacterBody3D
	var crate := _group(&"force_props")[0] as Node3D
	var enemy := _foes()[0] as CharacterBody3D
	_neutral_pose(player, Vector3(3.1, 0.0, 3.7))
	crate.global_position = player.global_position + Vector3.FORWARD * 3.02 + Vector3.UP * crate.global_position.y
	enemy.global_position = player.global_position + Vector3.FORWARD * 4.35
	await _ticks(18)
	var foe_hp := int(enemy.get("hp"))
	var crate_start := crate.global_position
	await _ticks(20)
	_check(crate.global_position.distance_to(crate_start) < 0.03 and int(enemy.get("hp")) == foe_hp, "stationary crate stays put beside a live enemy and deals no damage")
	var resources: RefCounted = player.get("resources")
	var before := float(resources.get("magic"))
	var max_speed := 0.0
	var hit_events := 0
	var observed_hp := foe_hp
	_key(KEY_E, true)
	for _frame in range(50):
		await _ticks()
		var velocity: Vector3 = crate.get("velocity")
		max_speed = maxf(max_speed, velocity.length())
		var now := int(enemy.get("hp"))
		if now < observed_hp:
			observed_hp = now
			hit_events += 1
	_key(KEY_E, false)
	var pushed_distance := (crate.global_position - crate_start).dot(Vector3.FORWARD)
	_check(max_speed > 2.0 and pushed_distance > 0.17 and float(resources.get("magic")) < before - 18.0, "physical E spends magic and displaces a real crate away from the player", " (%.2f m forward, %.2f m/s peak)" % [pushed_distance, max_speed])
	_check(player.global_position.distance_to(enemy.global_position) > 3.9 and hit_events == 1 and observed_hp < foe_hp, "fast crate hits a live enemy beyond push range once for its impulse", " (%d hit, %d HP)" % [hit_events, foe_hp - observed_hp])

func _pull_and_reset() -> void:
	arena.call("reset_arena")
	await _ticks(5)
	_freeze_foes()
	var player := arena.get("player") as CharacterBody3D
	var crate := _group(&"force_props")[0] as Node3D
	_neutral_pose(player, Vector3(3.1, 0.0, 3.2))
	crate.global_position = player.global_position + Vector3.FORWARD * 3.1 + Vector3.UP * crate.global_position.y
	var crate_id := crate.get_instance_id()
	var from := crate.global_position
	await _ticks(3)
	var resources: RefCounted = player.get("resources")
	var before := float(resources.get("magic"))
	_key(KEY_C, true)
	await _ticks(22)
	_key(KEY_C, false)
	var toward_player := (crate.global_position - from).dot(Vector3.BACK)
	var velocity: Vector3 = crate.get("velocity")
	_check(toward_player > 0.25 and velocity.dot(Vector3.BACK) > 0.5 and float(resources.get("magic")) < before - 16.0, "physical C pulls the pre-aimed crate towards the player and spends magic", " (%.2f m back towards player)" % toward_player)
	await _tap(KEY_R)
	_freeze_foes()
	var new_crates := _group(&"force_props")
	if _check(new_crates.size() == 1 and new_crates[0].get_instance_id() != crate_id, "physical R replaces the moved crate"):
		var rest_speed: Vector3 = new_crates[0].get("velocity")
		_check(rest_speed.length() < 0.01, "restart resets original crate momentum")

func _clear_room() -> void:
	for foe in _foes():
		foe.call("receive_strike", 999, 0, Vector3.FORWARD, 0.0)
	await _ticks(4)

func _boss_counter_test(boss: CharacterBody3D, player: CharacterBody3D) -> void:
	var states: Dictionary = boss.get_script().get_script_constant_map().get("State", {})
	if not _check(states.has("TELL") and states.has("SWING") and states.has("RECOVER"), "boss uses telegraph, commitment and recovery"):
		return
	_neutral_pose(player, Vector3(0.0, 0.0, 2.4))
	boss.global_position = player.global_position + Vector3.FORWARD * 1.65
	boss.set("cooldown", 0.0)
	boss.set_physics_process(true)
	var cues: Array[String] = []
	boss.connect("impact", func(cue: String, _strength: float): cues.append(cue))
	var opening_hp := int(player.get("hp"))
	var tell_frames := 0
	var quiet_tell := true
	for _frame in range(160):
		await _ticks()
		if int(boss.get("state")) == int(states["TELL"]):
			tell_frames += 1
			quiet_tell = quiet_tell and int(player.get("hp")) == opening_hp
		if not cues.is_empty():
			break
	_check(str(boss.get("attack_kind")) == "sweep" and tell_frames > 25 and quiet_tell and cues.count("MELEE HIT") == 1 and int(player.get("hp")) < opening_hp, "boss opening sweep telegraphs before dealing one real hit", " (%d tell frames, %d HP)" % [tell_frames, opening_hp - int(player.get("hp"))])

	for _frame in range(65):
		if int(boss.get("state")) == int(states["RECOVER"]):
			break
		await _ticks()
	var boss_before := int(boss.get("hp"))
	var was_recovering := int(boss.get("state")) == int(states["RECOVER"])
	_mouse(MOUSE_BUTTON_LEFT, true)
	await _ticks(16)
	_mouse(MOUSE_BUTTON_LEFT, false)
	_check(was_recovering and int(boss.get("hp")) < boss_before and int(boss.get("state")) == int(states["RECOVER"]), "physical light strike punishes the actual sweep recovery without skipping the window")

	# Keep the same boss (so its pattern index carries on) and restage only
	# position once it re-enters Hunt. Use its real second attack timing.
	for _frame in range(150):
		if int(boss.get("state")) == int(states.get("HUNT", -1)):
			break
		await _ticks()
	boss.global_position = player.global_position + Vector3.FORWARD * 1.60
	boss.set("cooldown", 0.0)
	cues.clear()
	var before_overhead := int(player.get("hp"))
	var saw_overhead := false
	var held := false
	var overhead_telegraph := 0
	var committed_frames := 0
	for _frame in range(175):
		await _ticks()
		var state := int(boss.get("state"))
		var kind := str(boss.get("attack_kind"))
		if kind == "overhead" and state == int(states["TELL"]):
			overhead_telegraph += 1
		if kind == "overhead" and state == int(states["SWING"]):
			saw_overhead = true
			committed_frames += 1
			if not held and committed_frames >= 8:
				_mouse(MOUSE_BUTTON_RIGHT, true)
				held = true
		if not cues.is_empty():
			break
	if held:
		_mouse(MOUSE_BUTTON_RIGHT, false)
	_check(saw_overhead and overhead_telegraph > 30 and cues.count("MELEE PARRY") == 1 and int(player.get("hp")) == before_overhead, "distinct overhead attack can be countered by a real timed RMB parry", " (%d tell frames, %s)" % [overhead_telegraph, ", ".join(cues)])

func _finish_boss_with_controls(boss: CharacterBody3D, player: CharacterBody3D) -> bool:
	var states: Dictionary = boss.get_script().get_script_constant_map()["State"]
	var advance := false
	var guard := false
	var heavy := false
	for frame in range(1500):
		if not is_instance_valid(boss) or bool(boss.get("dead")) or arena.get("phase") != "FIGHT":
			break
		var distance := player.global_position.distance_to(boss.global_position)
		var phase := int(boss.get("state"))
		var interruptible := phase == int(states["STAGGER"]) or phase == int(states["RECOVER"])
		var press_guard := false
		if phase == int(states["SWING"]):
			var time_to_contact := float(boss.get("timer")) - (float(boss.call("_swing_duration")) - float(boss.call("_contact_time")))
			press_guard = time_to_contact > 0.005 and time_to_contact < 0.105
		if guard != press_guard:
			guard = press_guard
			_mouse(MOUSE_BUTTON_RIGHT, guard)
		var press_advance := distance > 1.40 and not guard and boss.global_position.z < player.global_position.z
		if advance != press_advance:
			advance = press_advance
			_key(KEY_W, advance)
		var press_heavy: bool = interruptible and distance < 2.25 and frame % 17 == 4 and player.get("_mode") == "free"
		if press_heavy != heavy:
			heavy = press_heavy
			_key(KEY_F, heavy)
		await _ticks()
	_mouse(MOUSE_BUTTON_RIGHT, false)
	_key(KEY_W, false)
	_key(KEY_F, false)
	await _ticks(3)
	return _foes().is_empty() and arena.get("phase") == "WON"

func _progression_test() -> void:
	await _clear_room()
	if not _check(arena.get("phase") == "WON" and arena.get("room_index") == 1, "first room clear reaches the one reward decision"):
		return
	await _tap(KEY_2)
	_freeze_foes()
	if not _check(arena.get("room_index") == 2 and arena.get("phase") == "FIGHT" and arena.get("active_boon") == &"mirror_edge", "physical 2 picks Mirror Edge and opens the rematch"):
		return
	var player := arena.get("player") as CharacterBody3D
	player.set("hp", 83)
	await _clear_room()
	if not _check(arena.get("phase") == "WON" and arena.get("room_index") == 2 and not bool(arena.get("_boon_row").visible), "room-two win offers progression without another boon choice"):
		return
	await _tap(KEY_ENTER)
	var enemies := _foes()
	if not _check(arena.get("phase") == "FIGHT" and arena.get("room_index") == 3 and enemies.size() == 1 and str(enemies[0].get("variant")) == "forge_warden", "physical Enter opens room three with a single Forge Warden boss"):
		return
	player = arena.get("player") as CharacterBody3D
	_check(int(player.get("hp")) == 83 and arena.get("active_boon") == &"mirror_edge", "boss room carries vitality and the one boon")
	var boss := enemies[0] as CharacterBody3D
	await _boss_counter_test(boss, player)
	_check(await _finish_boss_with_controls(boss, player), "actual parries and heavy attacks finish the boss without injecting damage")
	_check(arena.get("phase") == "WON" and arena.get("room_index") == 3 and not bool(arena.get("_boon_row").visible) and not player.is_physics_processing(), "boss defeat ends the run instead of offering a new room or boon")
	await _tap(KEY_ENTER)
	_check(arena.get("phase") == "WON" and arena.get("room_index") == 3, "Enter at final completion does not reopen a room")
	await _tap(KEY_R)
	_check(arena.get("phase") == "FIGHT" and arena.get("room_index") == 1 and arena.get("active_boon") == &"" and _foes().size() == 2, "physical R starts room one with no prior boon after final completion")

func _run() -> void:
	seed(20261219)
	var entry := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	var scene := load(entry) as PackedScene if not entry.is_empty() else null
	if not _check(scene != null, "configured game entry loads"):
		_finish()
		return
	arena = scene.instantiate()
	root.add_child(arena)
	current_scene = arena
	await _ticks(5)
	_key(KEY_M, true)
	await _ticks()
	_key(KEY_M, false)
	_freeze_foes()
	if _check(_group(&"force_props").size() == 1, "production room one spawns its own force crate"):
		await _push_trial()
		await _pull_and_reset()
	await _progression_test()
	_finish()
