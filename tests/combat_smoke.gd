extends SceneTree
## Native integration smoke. Run at project root:
## godot --headless --fixed-fps 60 --path . --script res://tests/combat_smoke.gd
## Loads the shipping main scene; never substitutes a test arena or fake combatant.

var arena
var failures: Array[String] = []
var passed := 0
var held_actions: Dictionary = {}
const BOONS = preload("res://scripts/boons.gd")

func _initialize() -> void:
	_run.call_deferred()

func _ticks(n: int) -> void:
	for _i in range(n):
		await physics_frame

func _input_action(action: StringName, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = pressed
	event.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _set_button(action: StringName, pressed: bool) -> void:
	if bool(held_actions.get(action, false)) != pressed:
		_input_action(action, pressed)
		held_actions[action] = pressed

func _stick(prefix: String, direction: Vector3) -> void:
	if prefix == "aim":
		if direction.length_squared() > 0.01:
			arena._camera.yaw = atan2(-direction.x, -direction.z)
		return
	var forward: Vector3 = arena._camera.forward()
	var right := forward.cross(Vector3.UP)
	var local_x := direction.dot(right)
	var local_y := -direction.dot(forward)
	_set_button("move_left", local_x < -0.30)
	_set_button("move_right", local_x > 0.30)
	_set_button("move_up", local_y < -0.30)
	_set_button("move_down", local_y > 0.30)

func _press(action: StringName, n: int = 2) -> void:
	_input_action(action, true)
	await _ticks(n)
	_input_action(action, false)
	await _ticks(2)

func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
		print("PASS  ", label)
	else:
		failures.append(label)
		printerr("FAIL  ", label)
	return ok

func _finish() -> void:
	print("Native arena smoke: %s passed, %s failed" % [passed, failures.size()])
	quit(0 if failures.is_empty() else 1)

func _alive_enemies() -> Array:
	var found := []
	for foe in get_nodes_in_group("enemies"):
		if is_instance_valid(foe) and not foe.dead and not foe.is_queued_for_deletion():
			found.append(foe)
	return found

func _run() -> void:
	seed(12020)
	var entry := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	var scene := load(entry) as PackedScene if not entry.is_empty() else null
	if not _check(scene != null, "configured game entry loads"):
		_finish()
		return
	arena = scene.instantiate()
	root.add_child(arena)
	current_scene = arena
	arena._audio.enabled = false # Fixed-fps simulation is faster than the audio clock.
	await _ticks(6)
	if not _check(arena.get("player") is CharacterBody3D, "main scene spawns player"):
		_finish()
		return
	var player = arena.player
	var foes := _alive_enemies()
	var ranged := foes.filter(func(foe): return foe.ranged)
	var melee := foes.filter(func(foe): return not foe.ranged)
	if not _check(ranged.size() >= 1 and melee.size() >= 1, "mixed ranged and melee encounter is live"):
		_finish()
		return
	_check(arena.phase == "FIGHT" and not player.dead, "live fight starts")
	var start: Vector3 = player.global_position
	await _press("move_right", 12)
	_check(player.global_position.distance_to(start) > 0.25, "movement input moves real character")

	# A real AI defeat, not injected damage. Idle long enough for the shielder
	# and ranged opponent to act; bounded to fail if the game gets stuck.
	var initial_hp: int = player.hp
	var saw_bolt := false
	for _i in range(2400):
		await physics_frame
		saw_bolt = saw_bolt or not get_nodes_in_group("bolts").is_empty()
		if arena.phase == "LOST":
			break
	_check(saw_bolt, "ranged opponent actually fires a projectile")
	_check(player.hp < initial_hp and player.dead and arena.phase == "LOST", "idle player takes AI damage and reaches defeat")
	await _press("restart")
	if not _check(arena.phase == "FIGHT" and not arena.player.dead, "restart input after defeat opens a fresh fight"):
		_finish()
		return
	player = arena.player
	_check(player.hp == player.max_hp and _alive_enemies().size() == foes.size(), "restart restores health and encounter")

	# Controlled timing trials: disable AI movement but not player physics.
	# Inject a frontal attack, not its expected outcome. Guard and dodge are
	# triggered through the same input actions as the shipped game.
	for foe in _alive_enemies():
		foe.set_physics_process(false)
	_input_action("guard", true)
	await _ticks(2)
	var original_hp: int = player.hp
	var source: Vector3 = player.global_position + player.facing * 1.25
	var on_time: String = player.receive_attack(7, source, true)
	_check(on_time == "parried" and player.hp == original_hp, "on-time frontal guard parries without damage")
	await _ticks(30)
	source = player.global_position + player.facing * 1.25
	var held: String = player.receive_attack(7, source, false)
	_check(held == "blocked", "late hold blocks rather than parries")
	_input_action("guard", false)
	await _ticks(36)
	_input_action("dodge", true)
	await _ticks(2)
	var before_dodge: int = player.hp
	var during_roll: String = player.receive_attack(7, player.global_position + player.facing, false)
	_check(during_roll == "evaded" and player.hp == before_dodge, "roll evades during its invulnerability window")
	_input_action("dodge", false)
	await _ticks(45)

	# Resume the ranged AI and meet one of its actual projectiles with guard.
	# The melee foe stays stationary only for isolating this timing trial.
	var shooter = _alive_enemies().filter(func(foe): return foe.ranged)[0]
	shooter.set_physics_process(true)
	var shooter_hp: int = shooter.hp
	var saw_reflection := false
	for _frame in range(600):
		_stick("aim", (shooter.global_position - player.global_position).normalized())
		var near_inbound := false
		for bolt in get_nodes_in_group("bolts"):
			if bolt.reflected:
				saw_reflection = true
			elif bolt.shooter == shooter and bolt.global_position.distance_to(player.global_position + Vector3.UP * 0.95) <= 1.15:
				near_inbound = true
		_set_button("guard", near_inbound)
		await physics_frame
		if shooter.hp < shooter_hp:
			break
	_set_button("guard", false)
	_stick("aim", Vector3.ZERO)
	_check(saw_reflection and shooter.hp < shooter_hp, "a real ranged bolt returns to damage its shooter on timed guard")

	# Fresh fight: finish entirely through controls (no damage injection,
	# positioning, disabled AI, or direct victory writes).
	arena.reset_arena()
	await _ticks(5)
	player = arena.player
	for frame in range(1800):
		if arena.phase != "FIGHT":
			break
		var nearest = null
		var best := INF
		for foe in _alive_enemies():
			var dist: float = foe.global_position.distance_to(player.global_position)
			if dist < best:
				best = dist
				nearest = foe
		if nearest != null:
			var heading: Vector3 = (nearest.global_position - player.global_position).normalized()
			_stick("aim", heading)
			_stick("move", heading if best > 1.15 else Vector3.ZERO)
			_set_button("light", best < 1.90 and frame % 12 == 0)
		await physics_frame
	_stick("aim", Vector3.ZERO)
	_stick("move", Vector3.ZERO)
	_set_button("light", false)
	await _ticks(5)
	_check(_alive_enemies().is_empty() and arena.phase == "WON", "movement, aiming and light attacks defeat both live AIs and win")
	_check(arena._boon_buttons.size() == 6 and arena._boon_row.visible, "first win makes three combat boons and three resource rewards visible")
	var carried_hp: int = player.hp
	arena._boon_buttons[1].pressed.emit()
	await _ticks(5)
	player = arena.player
	_check(arena.phase == "FIGHT" and arena.room_index == 2 and _alive_enemies().size() == 3, "Mirror Edge opens the three-warden rematch")
	_check(arena.active_boon == &"mirror_edge" and player.hp == carried_hp, "choice carries existing vitality into the rematch")
	_check(player.reflected_bolt_damage(25) == 40, "Mirror Edge raises actual reflected damage from 25 to 40")
	for foe in _alive_enemies():
		foe.set_physics_process(false)
	_input_action("guard", true)
	await _ticks(11)
	_check(player.receive_attack(7, player.global_position + player.facing, true) == "parried", "Mirror Edge extends the usable parry window")
	_input_action("guard", false)
	for foe in _alive_enemies():
		foe.set_physics_process(true)
	for frame in range(2000):
		if arena.phase != "FIGHT":
			break
		var nearest = null
		var best := INF
		for foe in _alive_enemies():
			var dist: float = foe.global_position.distance_to(player.global_position)
			if dist < best:
				best = dist
				nearest = foe
		if nearest != null:
			var heading: Vector3 = (nearest.global_position - player.global_position).normalized()
			_stick("aim", heading)
			_stick("move", heading if best > 1.15 else Vector3.ZERO)
			# Retain the live-AI progression test; the second room is no longer
			# tested by repeatedly trading through hits. Read the nearest strike.
			var guard_now := false
			var threat := false
			if not nearest.ranged and best < 3.0:
				threat = nearest.state in [nearest.State.TELL, nearest.State.SWING]
				if nearest.state == nearest.State.SWING:
					var until_contact: float = nearest.timer - nearest._swing_duration() + nearest._contact_time()
					guard_now = until_contact > 0.0 and until_contact < 0.10
			for bolt in get_nodes_in_group("bolts"):
				if not bolt.reflected and not bolt.crossed_player and bolt.global_position.distance_to(player.global_position + Vector3.UP) < 1.48:
					_stick("aim", -bolt.heading)
					guard_now = true
					threat = true
			_set_button("guard", guard_now)
			_set_button("heavy", not threat and best < 2.25 and frame % 4 == 0 and player._mode == "free")
			_set_button("push", not threat and best < 3.4 and player.resources.stamina < 18.0 and frame % 7 == 2)
		await physics_frame
	_stick("aim", Vector3.ZERO)
	_stick("move", Vector3.ZERO)
	_set_button("light", false)
	_set_button("heavy", false)
	_set_button("guard", false)
	_set_button("push", false)
	await _ticks(3)
	_check(arena.phase == "WON" and not arena._boon_row.visible, "input-driven rematch victory clears room two instead of reopening the reward")
	_check(not player.is_physics_processing() and get_nodes_in_group("bolts").is_empty(), "rematch intermission freezes action and clears bolts")
	await _press("restart")
	_check(arena.phase == "FIGHT" and arena.room_index == 1 and arena.active_boon == &"" and _alive_enemies().size() == foes.size() and not arena.player.dead, "restart starts a fresh first room with no persistent boon")
	var fresh = arena.player
	fresh.boon_effects = BOONS.effects(&"phase_step")
	_input_action("dodge", true)
	await _ticks(15)
	_check(fresh.receive_attack(7, fresh.global_position + fresh.facing, false) == "evaded", "Phase Step protects at the late roll boundary")
	_input_action("dodge", false)
	await _ticks(36)
	fresh.boon_effects = BOONS.effects(&"gravity_well")
	_input_action("push", true)
	await _ticks(2)
	_check(fresh._push_cd > 1.1 and fresh._push_cd <= 1.26, "Gravity Well applies its shorter push cooldown")
	_input_action("push", false)
	_finish()
