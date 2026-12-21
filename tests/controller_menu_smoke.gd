extends SceneTree
## Native mapped events with a non-zero device ID. Does not emulate a USB/SDL driver.
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(result: bool, label: String) -> void:
	print(("PASS " if result else "FAIL ") + label)
	if not result:
		failures += 1

func ticks(count: int) -> void:
	for n in range(count):
		await physics_frame

func axis(id: int, which: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = id
	event.axis = which
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func menu(down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 7
	event.button_index = JOY_BUTTON_START
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func run() -> void:
	var scene := load(str(ProjectSettings.get_setting("application/run/main_scene"))) as PackedScene
	var arena := scene.instantiate()
	root.add_child(arena)
	await ticks(4)
	var cam: Camera3D = arena.get("_camera")
	var player: CharacterBody3D = arena.get("player")
	var yaw := float(cam.get("yaw"))
	var pos := player.global_position
	axis(0, JOY_AXIS_RIGHT_X, 0.10)
	await ticks(8)
	check(is_equal_approx(yaw, float(cam.get("yaw"))), "idle controller drift cannot rotate camera")
	axis(7, JOY_AXIS_LEFT_X, 0.9)
	axis(7, JOY_AXIS_RIGHT_X, 0.85)
	await ticks(10)
	check(absf(angle_difference(yaw, cam.get("yaw"))) > 0.05, "mapped right stick on second device rotates actual camera")
	check(pos.distance_to(player.global_position) > 0.20, "same device moves player")
	axis(7, JOY_AXIS_LEFT_X, 0.0)
	axis(7, JOY_AXIS_RIGHT_X, 0.0)
	menu(true)
	await ticks(3)
	check(arena.get("_paused") and not player.is_physics_processing() and arena.get("player") == player, "Start pauses, never restarts a fight")
	menu(false)
	menu(true)
	await ticks(3)
	check(not arena.get("_paused") and player.is_physics_processing() and arena.get("player") == player, "Start resumes same fight")
	menu(false)
	arena.call("_finish", "WON", "Test reward", "")
	menu(true)
	await ticks(2)
	check(arena.get("phase") == "WON" and arena.get("player") == player, "Start does not throw away an intermediate reward")
	menu(false)
	arena.call("_finish", "LOST", "Test defeat", "")
	menu(true)
	await ticks(3)
	check(arena.get("phase") == "FIGHT" and arena.get("room_index") == 1, "Start after defeat begins fresh attempt")
	menu(false)
	arena.queue_free()
	await ticks(3)
	quit(1 if failures else 0)
