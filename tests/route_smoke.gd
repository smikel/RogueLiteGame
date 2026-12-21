extends SceneTree
## Real input and combat transitions. Position foes to isolate route contracts from AI timing.
var failures := 0
var arena: Node
var scene: PackedScene

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1

func ticks(n: int) -> void:
	for i in range(n):
		await physics_frame

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code, true)
	await ticks(2)
	key(code, false)
	await ticks(2)

func foes() -> Array[Node]:
	return get_nodes_in_group("enemies").filter(func(node): return not node.is_queued_for_deletion())

func clear_with_blade() -> void:
	var player := arena.get("player") as CharacterBody3D
	player.global_position = Vector3(0.0, 0.0, 3.7)
	player.set("facing", Vector3.FORWARD)
	root.get_camera_3d().call("set_target", player, true)
	for foe in foes():
		foe.set_physics_process(false)
		foe.global_position = Vector3(5.0, 0.0, -3.2)
	for foe in foes():
		if not is_instance_valid(foe):
			continue
		for strike in range(8):
			if not is_instance_valid(foe):
				break
			player.global_position = Vector3(0.0, 0.0, 3.7)
			foe.global_position = player.global_position + Vector3.FORWARD * 1.35
			await ticks(2)
			key(KEY_F, true)
			await ticks(22)
			key(KEY_F, false)
			await ticks(95)

func new_attempt(number: int) -> void:
	if is_instance_valid(arena):
		arena.queue_free()
		await ticks(4)
	arena = scene.instantiate()
	arena.set("run_seed", number)
	root.add_child(arena)
	arena.get("_audio").set("enabled", false)
	await ticks(4)

func reach_fork() -> void:
	await clear_with_blade()
	await tap(KEY_1)
	await clear_with_blade()

func title() -> String:
	return str(arena.get("_layout").get_meta("title"))

func check_variant(blades: bool) -> void:
	var has_buttress: bool = arena.get("_layout").has_node("IronButtress")
	var ranged_count := foes().filter(func(foe): return bool(foe.get("ranged"))).size()
	check(has_buttress == blades and ranged_count == (0 if blades else 1),
		"seed selects lanes and actual enemy roles, not just reflected positions")

func run() -> void:
	scene = load(str(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene
	await new_attempt(42)
	await reach_fork()
	check(arena.get("phase") == "WON" and title() == "Twin Relays" and arena.get("_spur_button").visible, "blade inputs clear first two rooms and reveal the actual fork")
	if arena.get("phase") != "WON":
		quit(1)
		return
	var reserves: RefCounted = arena.get("player").get("resources")
	reserves.call("set_totals", 65.0, 20.0)
	await tap(KEY_ENTER)
	check(title() == "Crown Chamber" and foes().size() == 1 and not arena.get("_on_spur"), "Enter skips Iron Spur and starts the existing boss")
	check(float(arena.get("player").get("resources").get("magic")) < 22.0, "direct route carries magic without the detour reward")

	await tap(KEY_R)
	await reach_fork()
	await tap(KEY_G)
	check(title() == "Iron Spur" and arena.get("phase") == "FIGHT" and foes().size() == 2, "G enters the distinct Iron Spur fight before the boss")
	var screen: Node3D = arena.get("_layout").get_node_or_null("IronScreen")
	check(screen != null and screen.is_in_group("arena_cover"), "Iron Spur has its own projectile-blocking screen")
	if screen == null:
		quit(1)
		return
	var expected_x := screen.position.x
	var seeded_blades := bool(arena.get("_spur_blades"))
	check_variant(seeded_blades)
	await tap(KEY_ENTER)
	check(title() == "Iron Spur", "Enter can't exit an unfinished encounter")
	await clear_with_blade()
	check(arena.get("phase") == "WON" and not arena.get("_spur_button").visible, "two real defeats unlock the exit, not a repeatable detour")
	reserves = arena.get("player").get("resources")
	reserves.call("set_totals", 65.0, 20.0)
	await tap(KEY_ENTER)
	var after := float(arena.get("player").get("resources").get("magic"))
	check(title() == "Crown Chamber" and after >= 55.0 and after < 57.0, "winning the detour restores 35 magic once at convergence")

	await new_attempt(42)
	await reach_fork()
	await tap(KEY_G)
	screen = arena.get("_layout").get_node_or_null("IronScreen")
	check(screen != null and is_equal_approx(screen.position.x, expected_x), "same seed reproduces the cover/flank across independent scenes")
	check_variant(seeded_blades)
	var other_seed := 43
	var rng := RandomNumberGenerator.new()
	while other_seed < 60:
		rng.seed = other_seed
		var opposite := (rng.randi_range(0, 1) == 0) != (expected_x > 0.0)
		var different := (rng.randi_range(0, 1) == 1) != seeded_blades
		if opposite and different:
			break
		other_seed += 1
	await new_attempt(other_seed)
	await reach_fork()
	await tap(KEY_G)
	screen = arena.get("_layout").get_node_or_null("IronScreen")
	check(screen != null and is_equal_approx(screen.position.x, -expected_x), "different seed selects the opposite cover/flank")
	check_variant(not seeded_blades)
	await clear_with_blade()
	check(arena.get("phase") == "WON", "opposite seeded lineup can also be cleared")
	arena.queue_free()
	await ticks(4)
	quit(1 if failures else 0)
