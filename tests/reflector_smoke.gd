extends SceneTree
## Real reward selection and real bolt physics; fixed placements isolate timing and line of sight.
var failures := 0
var arena: Node

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	print(("PASS " if ok else "FAIL ") + description)
	if not ok:
		failures += 1

func ticks(n: int) -> void:
	for i in range(n):
		await physics_frame

func button(down: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_RIGHT
	mouse.pressed = down
	Input.parse_input_event(mouse)
	Input.flush_buffered_events()

func trial(reward: int, early_block: bool, use_cover: bool) -> Vector3i:
	arena.call("reset_arena")
	await ticks(5)
	arena.call("_finish", "WON", "Test reward", "")
	var choices: Array = arena.get("_boon_buttons")
	choices[reward].pressed.emit() # Exact connected button from the live reward grid.
	await ticks(3)
	var fighters: Node3D = arena.get("_fighters")
	var player: CharacterBody3D = arena.get("player")
	var shooter := fighters.get_node("Bolt Warden") as CharacterBody3D
	var close := fighters.get_node("Blade Warden") as CharacterBody3D
	var spare := fighters.get_node("Breaker") as CharacterBody3D
	for foe in [shooter, close, spare]:
		foe.set_physics_process(false)
	# Use Twin Relays' actual East Relay for the blocked path.
	var x := 3.0 if use_cover else 0.0
	var z := 1.20 if use_cover else 0.0
	player.global_position = Vector3(x, 0.0, z + 3.0)
	player.set("facing", Vector3.FORWARD)
	root.get_camera_3d().call("set_target", player, true)
	shooter.global_position = Vector3(x, 0.0, z)
	close.global_position = Vector3(x + (3.5 if use_cover else 1.3), 0.0, z)
	spare.global_position = Vector3(x - (5.0 if use_cover else 2.0), 0.0, z - 0.4)
	shooter.set("aim", Vector3.BACK)
	await ticks(3)
	var before := Vector3i(shooter.get("hp"), close.get("hp"), spare.get("hp"))
	if early_block:
		button(true)
		await ticks(25)
	shooter.call("_shoot")
	if not early_block:
		await ticks(8)
		button(true)
	await ticks(35)
	button(false)
	await ticks(2)
	return before - Vector3i(shooter.get("hp"), close.get("hp"), spare.get("hp"))

func run() -> void:
	var scene := load(str(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene
	arena = scene.instantiate()
	root.add_child(arena)
	arena.get("_audio").set("enabled", false) # Headless combat test, not audio playback.
	await ticks(5)
	var result := await trial(1, false, false)
	check(result == Vector3i(40, 12, 0), "Mirror Edge reflected 40 to shooter and arced 12 to the nearest foe only; measured %s" % str(result))
	result = await trial(2, false, false)
	check(result == Vector3i(25, 0, 0), "without Mirror Edge a successful parry returns the bolt but never arcs; measured %s" % str(result))
	result = await trial(1, true, false)
	check(result == Vector3i.ZERO, "holding guard blocks but does not reflect or arc; measured %s" % str(result))
	result = await trial(1, false, true)
	check(result == Vector3i(40, 0, 0), "Twin Relays cover blocks the chain without blocking the returned bolt; measured %s" % str(result))
	arena.queue_free()
	await ticks(12)
	quit(1 if failures else 0)
