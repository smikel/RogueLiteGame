extends SceneTree
## Godot native impact acceptance:
## godot --headless --fixed-fps 60 --path . --script res://tests/impact_smoke.gd
## Loads the production entry scene. These assertions verify timing/state/pose and
## damage, not how the animation feels or reads on a physical display.

const PREVIOUS_SPEED := 5.65
const FIXED_TICKS_PER_SECOND := 60.0

var arena: Node
var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _tick(n: int = 1) -> void:
	for _i in range(n):
		await physics_frame

func _event(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _key(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = down
	_event(event)

func _mouse(button: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	_event(event)

func _check(ok: bool, label: String, detail: String = "") -> bool:
	if ok:
		passed += 1
		print("PASS  ", label, detail)
	else:
		failed += 1
		printerr("FAIL  ", label, detail)
	return ok

func _finish() -> void:
	if is_instance_valid(arena):
		arena.queue_free()
		await _tick(3)
	print("Native movement/impact smoke: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)

func _live_enemies() -> Array:
	return get_nodes_in_group("enemies").filter(
		func(foe): return is_instance_valid(foe) and not foe.get("dead") and not foe.is_queued_for_deletion()
	)

func _facing(player: CharacterBody3D) -> Vector3:
	var direction: Vector3 = player.get("facing")
	return direction.normalized()

func _side_foe(separation: float = 1.60) -> Dictionary:
	arena.call("reset_arena")
	await _tick(5)
	var player := arena.get("player") as CharacterBody3D
	var melee: CharacterBody3D = null
	for enemy in _live_enemies():
		enemy.set_physics_process(false)
		if not bool(enemy.get("ranged")):
			melee = enemy as CharacterBody3D
	melee.global_position = player.global_position + _facing(player) * separation
	return {"player": player, "melee": melee}

func _motion_test(player: CharacterBody3D) -> void:
	# Start in the clean lane to the right of room one’s central plinth and force crate.
	player.global_position.x = 3.9
	await _tick(3)
	var start := player.global_position
	_key(KEY_W, true)
	await _tick(30)
	_key(KEY_W, false)
	var motion := player.global_position - start
	var units_per_second := Vector2(motion.x, motion.z).length() * FIXED_TICKS_PER_SECOND / 30.0
	_check(units_per_second > PREVIOUS_SPEED * 1.15, "physical W covers at least 15% more ground than the previous build", " (%.2f measured units/s; %.2f previous)" % [units_per_second, PREVIOUS_SPEED])
	await _tick(4)

func _attack_test(player: CharacterBody3D, melee: CharacterBody3D) -> void:
	var player_contacts: Array[String] = []
	if not _check(player.has_signal("impact"), "player exposes actual weapon contact outcome"):
		return
	player.connect("impact", func(cue: String, _strength: float): player_contacts.append(cue))
	var hp := int(melee.get("hp"))
	_mouse(MOUSE_BUTTON_LEFT, true)
	await _tick(24)
	var single := int(melee.get("hp"))
	await _tick(42)
	_mouse(MOUSE_BUTTON_LEFT, false)
	_check(single < hp and int(melee.get("hp")) == single, "physical LMB hold still causes exactly one attack")
	_check(player_contacts.count("BLADE CONTACT") == 1, "landed LMB swing emits one blade contact cue")
	await _tick(4)
	melee.global_position = player.global_position + _facing(player) * 7.0
	_mouse(MOUSE_BUTTON_LEFT, true)
	await _tick(29)
	_mouse(MOUSE_BUTTON_LEFT, false)
	_check(int(melee.get("hp")) == single and player_contacts.size() == 1, "new LMB swing into empty space emits no blade contact")
	await _tick(16)

func _can_parry(player: CharacterBody3D) -> bool:
	return str(player.call("receive_attack", 7, player.global_position + _facing(player) * 1.25, false)) == "parried"

func _guard_test(player: CharacterBody3D) -> void:
	_mouse(MOUSE_BUTTON_RIGHT, true)
	await _tick(17) # The ordinary timing window expires without a hit.
	_mouse(MOUSE_BUTTON_RIGHT, false)
	await _tick(1)
	_mouse(MOUSE_BUTTON_RIGHT, true)
	await _tick(2)
	_check(not _can_parry(player), "rapid physical RMB re-tap after a whiff still cannot auto-parry")
	_mouse(MOUSE_BUTTON_RIGHT, false)
	await _tick(60)
	_mouse(MOUSE_BUTTON_RIGHT, true)
	await _tick(2)
	_check(_can_parry(player), "a deliberate RMB press can parry once recovery ends")
	_mouse(MOUSE_BUTTON_RIGHT, false)
	await _tick(4)

func _enemy_trial(miss: bool) -> void:
	var pair := await _side_foe()
	var player: CharacterBody3D = pair["player"]
	var melee: CharacterBody3D = pair["melee"]
	if not _check(melee.has_signal("impact"), "real melee warden exposes modeled hit and miss outcomes"):
		return
	var states: Dictionary = melee.get_script().get_script_constant_map().get("State", {})
	if not _check(states.has("TELL") and states.has("SWING") and states.has("RECOVER"), "warden has distinct tell, swing and recovery phases"):
		return
	var windup_indicator: Node3D = melee.get("tell")
	var swing_indicator: Node3D = melee.get("slash")
	var blade_arm: Node3D = melee.get("arm")
	var contacts: Array[String] = []
	melee.connect("impact", func(cue: String, _strength: float): contacts.append(cue))
	var camera := root.get_camera_3d()
	var strongest_recoil := 0.0
	var longest_hitstop := 0
	var hp_initial := int(player.get("hp"))
	var last_hp := hp_initial
	var tell_frames := 0
	var swing_frames := 0
	var recover_frames := 0
	var hp_during_tell := true
	var saw_tell := false
	var saw_slash := false
	var damage_events := 0
	var tell_pose := Vector3.ZERO
	var swing_pose_delta := 0.0
	melee.set("cooldown", 0.0)
	melee.set_physics_process(true)
	var sidestep := false
	for _frame in range(145):
		await _tick()
		var phase := int(melee.get("state"))
		var hp_now := int(player.get("hp"))
		strongest_recoil = maxf(strongest_recoil, float(camera.get("impact_strength")))
		longest_hitstop = maxi(longest_hitstop, int(arena.get("_impact_freeze_ticks")))
		if hp_now < last_hp:
			damage_events += 1
		last_hp = hp_now
		if phase == int(states["TELL"]):
			tell_frames += 1
			saw_tell = saw_tell or (is_instance_valid(windup_indicator) and windup_indicator.is_visible_in_tree())
			hp_during_tell = hp_during_tell and hp_now == hp_initial
			tell_pose = blade_arm.rotation if is_instance_valid(blade_arm) else Vector3.ZERO
			# A player action, not a direct transform edit. Start early enough
			# to leave the enemy's real locked attack cone before commitment.
			if miss and tell_frames == 4:
				_key(KEY_D, true)
				sidestep = true
		elif phase == int(states["SWING"]):
			swing_frames += 1
			saw_slash = saw_slash or (is_instance_valid(swing_indicator) and swing_indicator.is_visible_in_tree())
			if is_instance_valid(blade_arm):
				swing_pose_delta = maxf(swing_pose_delta, tell_pose.distance_to(blade_arm.rotation))
			if sidestep:
				_key(KEY_D, false)
				sidestep = false
		elif phase == int(states["RECOVER"]):
			recover_frames += 1
		elif phase == int(states.get("HUNT", -1)) and recover_frames > 0:
			break
	if sidestep:
		_key(KEY_D, false)
	melee.set_physics_process(false)
	if miss:
		_check(tell_frames > 0 and swing_frames > 0 and recover_frames > 0 and last_hp == hp_initial and damage_events == 0 and not contacts.has("MELEE HIT"), "sidestepped blade completes a full swing with zero HP loss and no hit cue", " (%s)" % [", ".join(contacts)])
		_check(is_zero_approx(strongest_recoil) and longest_hitstop == 0, "whiff leaves the camera steady and grants no contact hitstop")
	else:
		_check(tell_frames >= 15 and saw_tell and hp_during_tell, "melee windup visibly telegraphs before it can deal damage", " (%d frames)" % tell_frames)
		_check(swing_frames >= 3 and saw_slash and swing_pose_delta > 0.30, "committed swing has a visible slash and distinct blade pose", " (%d frames, %.2f rad change)" % [swing_frames, swing_pose_delta])
		_check(recover_frames >= 10, "warden has a measurable recovery before chasing or attacking again", " (%d frames)" % recover_frames)
		_check(damage_events == 1 and last_hp < hp_initial and contacts.count("MELEE HIT") == 1, "one blade swing strikes and emits one hit cue, without repeat damage", " (HP %d→%d, %d damage events, cues %s)" % [hp_initial, last_hp, damage_events, ", ".join(contacts)])
		_check(strongest_recoil > 0.01 and longest_hitstop > 0, "a real blade hit produces both camera recoil and contact hitstop", " (strength %.3f, %d ticks)" % [strongest_recoil, longest_hitstop])

func _run() -> void:
	seed(12027)
	var main := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	var scene := load(main) as PackedScene if not main.is_empty() else null
	if not _check(scene != null, "configured game entry loads"):
		_finish()
		return
	arena = scene.instantiate()
	root.add_child(arena)
	current_scene = arena
	await _tick(6)
	# Audio playback is not under test. Mute via the real controls so the
	# accelerated fixed-FPS smoke does not tear down a real-time clip mid-play.
	_key(KEY_M, true)
	await _tick()
	_key(KEY_M, false)
	var initial := await _side_foe(8.0)
	await _motion_test(initial["player"])
	initial = await _side_foe()
	await _attack_test(initial["player"], initial["melee"])
	await _guard_test(initial["player"])
	await _enemy_trial(false)
	await _enemy_trial(true)
	_finish()
