extends SceneTree
## Godot: --headless --fixed-fps 60 --path . --script res://tests/layout_smoke.gd
## Loads production rooms. Uses staged positions and the real ranged enemy shot
## factory to isolate cover geometry from an AI that can choose not to shoot.

const WORLD_LAYER := 1
const PROJECTILE_COVER_LAYER := 4
var arena: Node
var passed := 0
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _tick(n: int = 1) -> void:
	for _i in range(n):
		await physics_frame

func _key(key: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _check(ok: bool, description: String, detail: String = "") -> bool:
	if ok:
		passed += 1
		print("PASS  ", description, detail)
	else:
		failed += 1
		printerr("FAIL  ", description, detail)
	return ok

func _finish() -> void:
	if is_instance_valid(arena):
		arena.queue_free()
		await _tick(3)
	print("Native layout and gait smoke: %d passed, %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)

func _group(group: StringName) -> Array:
	return get_nodes_in_group(group).filter(func(entry): return is_instance_valid(entry) and not entry.is_queued_for_deletion())

func _stage() -> CharacterBody3D:
	for enemy in _group(&"enemies"):
		enemy.set_physics_process(false)
	return arena.get("player") as CharacterBody3D

func _collider(body: StaticBody3D) -> BoxShape3D:
	for child in body.get_children():
		if child is CollisionShape3D and not child.disabled:
			return child.shape as BoxShape3D
	return null

func _shoot(player: CharacterBody3D, shooter_pos: Vector3, player_pos: Vector3) -> Dictionary:
	var shooter: CharacterBody3D = null
	for enemy in _group(&"enemies"):
		if bool(enemy.get("ranged")):
			shooter = enemy as CharacterBody3D
			break
	if not _check(is_instance_valid(shooter), "production room provided a real bolt warden"):
		return {"born": false, "stopped": false, "loss": 0}
	player.global_position = player_pos
	shooter.global_position = shooter_pos
	var aim := (player_pos-shooter_pos).normalized()
	shooter.set("aim", aim)
	await _tick(3)
	var before := int(player.get("hp"))
	shooter.call("_shoot")
	var bolts := _group(&"bolts")
	var natural: bool = bolts.size() == 1 and bolts[0].get("shooter") == shooter and not bool(bolts[0].get("reflected"))
	var elapsed := 0
	if natural:
		for i in range(60):
			await _tick()
			elapsed = i + 1
			if _group(&"bolts").is_empty():
				break
	return {
		"born": natural,
		"stopped": _group(&"bolts").is_empty(),
		"frames": elapsed,
		"loss": before - int(player.get("hp")),
	}

func _gait_test(player: CharacterBody3D) -> void:
	var feet: Array = player.get("_feet")
	var shins: Array = player.get("_shins")
	if not _check(feet.size() == 2 and shins.size() == 2, "player has two articulated lower legs"):
		return
	player.global_position = Vector3(2.80, 0.0, 2.35)
	await _tick(4)
	var left: Node3D = feet[0]
	var right: Node3D = feet[1]
	var idle_left_y := left.position.y
	var idle_right_y := right.position.y
	var root_y := player.global_position.y
	var left_step := false
	var right_step := false
	var knee_rotation := false
	var idle_shin: Quaternion = shins[0].quaternion
	_key(KEY_W, true)
	for _i in range(30):
		await _tick()
		left_step = left_step or left.position.y > right.position.y + 0.09
		right_step = right_step or right.position.y > left.position.y + 0.09
		knee_rotation = knee_rotation or idle_shin.angle_to(shins[0].quaternion) > 0.15
	_key(KEY_W, false)
	await _tick(16)
	_check(left_step and right_step and knee_rotation, "physical W alternates raised feet and articulates the lower leg")
	_check(absf(left.position.y - idle_left_y) < 0.025 and absf(right.position.y - idle_right_y) < 0.025 and absf(player.global_position.y - root_y) < 0.01, "stop plants both feet; mesh gait never lifts the physics body")

func _run() -> void:
	seed(21337)
	var main := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	var scene := load(main) as PackedScene if not main.is_empty() else null
	if not _check(scene != null, "configured game entry loads"):
		_finish()
		return
	arena = scene.instantiate()
	root.add_child(arena)
	current_scene = arena
	await _tick(5)
	_key(KEY_M, true)
	await _tick()
	_key(KEY_M, false)
	var player := _stage()
	var obstructions := _group(&"arena_obstacle")
	if not _check(obstructions.size() == 1 and obstructions[0] is StaticBody3D and _group(&"arena_cover").is_empty(), "room one has one low solid, and no projectile cover"):
		_finish()
		return
	var plinth := obstructions[0] as StaticBody3D
	var low_shape := _collider(plinth)
	if not _check(low_shape != null and low_shape.size.y < 0.60 and plinth.collision_layer & WORLD_LAYER != 0 and plinth.collision_layer & PROJECTILE_COVER_LAYER == 0, "low plinth is on world collision but not the projectile-cover layer"):
		_finish()
		return
	var low_at := plinth.global_position
	player.global_position = Vector3(low_at.x, 0, low_at.z + 2.0)
	await _tick(4)
	_key(KEY_W, true)
	await _tick(28)
	_key(KEY_W, false)
	await _tick(2)
	var measured_gap := player.global_position.z - low_at.z
	_check(measured_gap > low_shape.size.z * 0.5 and measured_gap < 1.22, "physical W runs into the low plinth rather than through it", " (%.2f units from its center)" % measured_gap)
	var low_bolt := await _shoot(player, Vector3(low_at.x, 0, low_at.z - 2.5), Vector3(low_at.x, 0, low_at.z + 2.5))
	_check(low_bolt["born"] and low_bolt["stopped"] and int(low_bolt["loss"]) == 12, "hostile bolt travels over the low plinth and hits the player")

	await _gait_test(player)

	for enemy in _group(&"enemies"):
		enemy.call("receive_strike", 999, 0, Vector3.FORWARD, 0.0)
	await _tick(5)
	_key(KEY_2, true)
	await _tick(2)
	_key(KEY_2, false)
	await _tick(4)
	player = _stage()
	var relays := _group(&"arena_cover")
	if not _check(arena.get("room_index") == 2 and relays.size() == 2 and _group(&"arena_obstacle").size() == 2, "normal boon transition replaces the plinth with two tagged relays"):
		_finish()
		return
	var both_high := true
	for relay in relays:
		if not relay is StaticBody3D:
			both_high = false
			break
		var collider := _collider(relay as StaticBody3D)
		both_high = both_high and collider != null and collider.size.y > 0.95 and (relay.collision_layer & WORLD_LAYER != 0 and relay.collision_layer & PROJECTILE_COVER_LAYER != 0)
	_check(both_high, "both tall relays are solid and on projectile-cover bit 4")
	for relay in relays:
		var center: Vector3 = relay.global_position
		var half_depth := _collider(relay as StaticBody3D).size.z * 0.5
		# Stand close enough to the back face that player-radius-only collision
		# can falsely count a hit just before the projectile touches cover.
		var outcome := await _shoot(player, Vector3(center.x, 0, center.z - 2.4), Vector3(center.x, 0, center.z + half_depth + 0.42))
		_check(outcome["born"] and outcome["stopped"] and int(outcome["frames"]) < 20 and int(outcome["loss"]) == 0, "hostile bolt stops in " + str(relay.name) + " before reaching the closely sheltered player")
	var open := await _shoot(player, Vector3(0, 0, -2.4), Vector3(0, 0, 2.5))
	_check(open["born"] and open["stopped"] and int(open["loss"]) == 12, "same warden still lands damage through a clear middle lane")
	_key(KEY_R, true)
	await _tick(2)
	_key(KEY_R, false)
	await _tick(5)
	_check(arena.get("room_index") == 1 and _group(&"arena_cover").is_empty() and _group(&"arena_obstacle").size() == 1, "physical restart clears room-two cover from room one")
	_finish()
