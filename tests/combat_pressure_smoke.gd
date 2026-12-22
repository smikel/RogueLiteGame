extends SceneTree
## Shipping scene, real attack controls and AI. Deterministic starts, no damage injection in face-tank case.
var arena
var failures := 0
var passes := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok: failures += 1
	else: passes += 1

func button(down: bool, pad: bool) -> void:
	if pad:
		var b := InputEventJoypadButton.new()
		b.device = 1
		b.button_index = JOY_BUTTON_X
		b.pressed = down
		Input.parse_input_event(b)
	else:
		var b := InputEventMouseButton.new()
		b.button_index = MOUSE_BUTTON_LEFT
		b.pressed = down
		Input.parse_input_event(b)
	Input.flush_buffered_events()

func attack_pressure(pad: bool) -> void:
	arena.reset_arena()
	await physics_frame
	for foe in get_nodes_in_group("enemies"): foe.set_physics_process(false)
	var p = arena.player
	var starts := 0
	var low := 100.0
	var prior := 100.0
	for frame in range(300):
		if frame % 4 == 0: button(true, pad)
		if frame % 4 == 1: button(false, pad)
		await physics_frame
		var now := float(p.resources.stamina)
		if now < prior - 0.5: starts += 1
		low = minf(low, now)
		prior = now
	button(false, pad)
	check(starts >= 6 and starts <= 10 and low < 9.0, "%s: 75 taps over 5s yielded %d swings, minimum %.1f stamina" % ["Controller X" if pad else "Mouse", starts, low])
	for i in range(230): await physics_frame
	check(p.resources.stamina > 99.0, "disengaging restores full stamina")
	starts = 0
	prior = 100.0
	button(true, pad)
	for i in range(100):
		await physics_frame
		if p.resources.stamina < prior - 0.5: starts += 1
		prior = p.resources.stamina
	button(false, pad)
	check(starts == 1, "held attack accepts exactly one swing")

func tank(guard: bool) -> void:
	arena.room_index = 3
	arena._start_room()
	var p = arena.player
	var boss = arena._boss
	p.global_position = Vector3(0,0,2.4)
	boss.global_position = p.global_position + Vector3.FORWARD * 1.65
	boss.cooldown = 0.0
	var cues: Array[String] = []
	boss.impact.connect(func(cue: String, _strength: float): cues.append(cue))
	if guard:
		Input.action_press("guard")
	for i in range(780):
		await physics_frame
		if p.dead or (guard and cues.count("MELEE HIT") > 0): break
	Input.action_release("guard")
	if guard:
		check(cues.count("MELEE BLOCK") == 3 and cues.count("MELEE HIT") == 1, "sword guard stops three boss blows, then breaks: %s" % str(cues))
	else:
		check(p.dead and cues.count("MELEE HIT") == 4, "full-health stationary player falls to four clean boss hits: %s" % str(cues))

func heavy_button(on: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_F
	e.physical_keycode = KEY_F
	e.pressed = on
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func sword_mash(alternate: bool) -> void:
	arena.room_index = 3
	arena._start_room()
	var p = arena.player
	var boss = arena._boss
	p.global_position = Vector3(0, 0, 1.5)
	boss.global_position = p.global_position + Vector3.FORWARD * 1.6
	boss.cooldown = 0.0
	var cues: Array[String] = []
	p.feedback.connect(func(cue: String): cues.append(cue))
	for tick in range(960):
		if not is_instance_valid(boss) or p.dead:
			break
		var cycle := tick % (8 if alternate else 4)
		if cycle == 0: heavy_button(true)
		if cycle == 2: heavy_button(false)
		if alternate and cycle == 4: button(true, false)
		if alternate and cycle == 6: button(false, false)
		await physics_frame
	heavy_button(false)
	button(false, false)
	check(p.dead and is_instance_valid(boss) and boss.hp > 0, "%s without defending loses against the live Warden" % ["Alternating light/heavy mash" if alternate else "Repeated 15 Hz heavy mash"])
	check(cues.has("WARDEN BRACED"), "the blocked swing identifies the Warden's brace in the HUD")

func _run() -> void:
	arena = load("res://scenes/proving_room.tscn").instantiate()
	root.add_child(arena)
	current_scene = arena
	arena._audio.enabled = false
	await attack_pressure(false)
	await attack_pressure(true)
	await tank(false)
	await tank(true)
	await sword_mash(false)
	await sword_mash(true)
	arena.queue_free()
	await process_frame
	print("Combat pressure: %d passed, %d failed" % [passes, failures])
	quit(1 if failures else 0)
