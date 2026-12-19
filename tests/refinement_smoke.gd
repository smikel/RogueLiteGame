extends SceneTree
## godot --headless --fixed-fps 60 --path . --script res://tests/refinement_smoke.gd
## Native gameplay regression. Inputs use real keyboard/mouse map events; test
## setup can place/freeze enemies and set resource levels at known boundaries.

const IDS := [&"gravity_well", &"mirror_edge", &"phase_step", &"field_mend", &"ether_flask", &"iron_breath"]
var arena: Node
var failures := 0
var passes := 0

func _initialize() -> void:
	_run.call_deferred()

func _ticks(n: int = 1) -> void:
	for _i in range(n):
		await physics_frame

func _event(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	_event(event)

func _mouse(button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	_event(event)

func _check(ok: bool, label: String, detail: String = "") -> bool:
	if ok:
		passes += 1
		print("PASS  ", label, detail)
	else:
		failures += 1
		printerr("FAIL  ", label, detail)
	return ok

func _finish() -> void:
	if is_instance_valid(arena):
		arena.queue_free()
		await _ticks(3)
	print("Native resource, blade and rewards smoke: %d passed, %d failed" % [passes, failures])
	quit(0 if failures == 0 else 1)

func _enemies() -> Array:
	return get_nodes_in_group("enemies").filter(func(foe): return is_instance_valid(foe) and not foe.get("dead") and not foe.is_queued_for_deletion())

func _freeze_ai() -> void:
	for foe in _enemies():
		foe.set_physics_process(false)

func _fresh() -> CharacterBody3D:
	arena.call("reset_arena")
	await _ticks(5)
	_freeze_ai()
	return arena.get("player") as CharacterBody3D

func _meter(player: CharacterBody3D, which: StringName) -> float:
	return float(player.get("resources").get(which))

func _face_source(player: CharacterBody3D, distance: float = 1.45) -> Vector3:
	var facing: Vector3 = player.get("facing")
	return player.global_position + facing.normalized() * distance

func _set_test_lane(player: CharacterBody3D) -> void:
	player.global_position = Vector3(2.75, 0, 2.80)

func _target(player: CharacterBody3D, distance: float = 1.45) -> CharacterBody3D:
	var foe := _enemies()[0] as CharacterBody3D
	foe.global_position = _face_source(player, distance)
	return foe

func _resource_inputs() -> void:
	var player := await _fresh()
	if not _check(player.get("resources") is RefCounted, "player exposes actual stamina and magic pools"):
		return
	var cap_stamina := _meter(player, &"max_stamina")
	var cap_magic := _meter(player, &"max_magic")
	_check(cap_stamina > 0 and cap_magic > 0 and is_equal_approx(_meter(player, &"stamina"), cap_stamina) and is_equal_approx(_meter(player, &"magic"), cap_magic), "new run starts with full usable stamina and magic")
	_set_test_lane(player)
	await _ticks(3)
	var start := player.global_position
	var stamina_start := _meter(player, &"stamina")
	var minimum := stamina_start
	var prev := stamina_start
	var debit_frames := 0
	_key(KEY_SPACE, true)
	for _i in range(48):
		await _ticks()
		var now := _meter(player, &"stamina")
		minimum = minf(now, minimum)
		if now < prev - 0.10:
			debit_frames += 1
		prev = now
	_key(KEY_SPACE, false)
	_check(start.distance_to(player.global_position) > 1.1 and is_equal_approx(stamina_start - minimum, 12.0) and debit_frames == 1, "one held physical Space gives one moving dodge and one stamina debit", " (spent %.2f, %d debit)" % [stamina_start - minimum, debit_frames])

	player = await _fresh()
	_set_test_lane(player)
	var foe := _target(player)
	var hp := int(foe.get("hp"))
	stamina_start = _meter(player, &"stamina")
	minimum = stamina_start
	prev = stamina_start
	debit_frames = 0
	_mouse(MOUSE_BUTTON_LEFT, true)
	for _i in range(62):
		await _ticks()
		var now := _meter(player, &"stamina")
		minimum = minf(now, minimum)
		if now < prev - 0.10:
			debit_frames += 1
		prev = now
	_mouse(MOUSE_BUTTON_LEFT, false)
	_check(int(foe.get("hp")) < hp and is_equal_approx(stamina_start - minimum, 7.0) and debit_frames == 1, "one held physical LMB strikes and debits stamina only once", " (spent %.2f, %d debit)" % [stamina_start - minimum, debit_frames])

	player = await _fresh()
	_set_test_lane(player)
	foe = _target(player, 2.55)
	hp = int(foe.get("hp"))
	var magic_start := _meter(player, &"magic")
	minimum = magic_start
	prev = magic_start
	debit_frames = 0
	var cues: Array[String] = []
	player.connect("impact", func(cue: String, _strength: float): cues.append(cue))
	_key(KEY_E, true)
	for _i in range(39):
		await _ticks()
		var now := _meter(player, &"magic")
		minimum = minf(now, minimum)
		if now < prev - 0.10:
			debit_frames += 1
		prev = now
	_key(KEY_E, false)
	_check(int(foe.get("hp")) < hp and is_equal_approx(magic_start - minimum, 22.0) and debit_frames == 1 and cues.count("PUSH CONTACT") == 1, "one physical E push fires with enough magic and debits it only once", " (spent %.2f, %d debit)" % [magic_start - minimum, debit_frames])

	player = await _fresh()
	_set_test_lane(player)
	foe = _target(player, 2.55)
	hp = int(foe.get("hp"))
	player.get("resources").set("magic", 0.0)
	var failed_cues: Array[String] = []
	player.connect("impact", func(cue: String, _strength: float): failed_cues.append(cue))
	_key(KEY_E, true)
	var entered_push := false
	for _i in range(38):
		await _ticks()
		entered_push = entered_push or player.get("_mode") == "push"
	_key(KEY_E, false)
	_check(not entered_push and int(foe.get("hp")) == hp and not failed_cues.has("PUSH CONTACT") and _meter(player, &"magic") >= 0.0, "empty magic prevents the push itself, damage and contact cue")

func _blade_defense() -> void:
	var player := await _fresh()
	if not player.get("resources") is RefCounted:
		return
	var arm := player.get_node_or_null("ProceduralRig/Torso/BladeArm") as Node3D
	if not _check(is_instance_valid(arm), "production player carries a visible blade arm"):
		return
	var weapon := player.get_node_or_null("ProceduralRig/Torso/BladeArm/EnergyBlade") as MeshInstance3D
	var ready_rotation := arm.quaternion
	var idle_materials := player.find_children("*Shield*", "MeshInstance3D", true, false)
	# Old build stores an unnamed energy shield here. New build ought to remove
	# the node entirely or never display it during guard and timed parry.
	var legacy_shield: Variant = null
	for entry in player.get_property_list():
		if str(entry["name"]) in ["_ward", "_shield"]:
			legacy_shield = player.get(entry["name"])
	player.get("resources").set("stamina", 30.0)
	player.get("resources").set("magic", 20.0)
	var hp := int(player.get("hp"))
	_mouse(MOUSE_BUTTON_RIGHT, true)
	await _ticks(3)
	var blade_moves := ready_rotation.angle_to(arm.quaternion) > 0.1
	var during_guard_shield: bool = is_instance_valid(legacy_shield) and legacy_shield is Node3D and legacy_shield.is_visible_in_tree()
	var charge_before := _meter(player, &"magic")
	var breath_before := _meter(player, &"stamina")
	var result := str(player.call("receive_attack", 13, _face_source(player), true))
	var restored_magic := _meter(player, &"magic") - charge_before
	var restored_stamina := _meter(player, &"stamina") - breath_before
	await _ticks(2)
	var during_parry_shield: bool = is_instance_valid(legacy_shield) and legacy_shield is Node3D and legacy_shield.is_visible_in_tree()
	_check(is_instance_valid(weapon) and weapon.is_visible_in_tree() and blade_moves and idle_materials.is_empty() and not during_guard_shield and not during_parry_shield, "RMB uses a raised blade rather than a shield mesh")
	_check(result == "parried" and int(player.get("hp")) == hp and is_equal_approx(restored_magic, 8.0) and is_equal_approx(restored_stamina, 4.0), "timed frontal blade parry avoids HP loss and restores magic and stamina")
	_mouse(MOUSE_BUTTON_RIGHT, false)
	await _ticks(18)
	_mouse(MOUSE_BUTTON_RIGHT, true)
	await _ticks(13)
	var guard_stamina := _meter(player, &"stamina")
	var held_result := str(player.call("receive_attack", 13, _face_source(player), false))
	_check(held_result == "blocked" and int(player.get("hp")) == hp and is_equal_approx(guard_stamina - _meter(player, &"stamina"), 8.0), "held blade block prevents HP loss at an 8-stamina cost")
	_mouse(MOUSE_BUTTON_RIGHT, false)
	await _ticks(5)

func _breaker_trial(player: CharacterBody3D) -> void:
	var breakers := _enemies().filter(func(foe): return str(foe.get("variant")) == "breaker")
	if not _check(breakers.size() == 1 and not bool(breakers[0].get("ranged")), "room two has one distinct close-range Breaker among three enemies"):
		return
	var breaker := breakers[0] as CharacterBody3D
	var states: Dictionary = breaker.get_script().get_script_constant_map()["State"]
	var cues: Array[String] = []
	breaker.connect("impact", func(cue: String, _strength: float): cues.append(cue))
	breaker.global_position = _face_source(player, 1.5)
	breaker.set("cooldown", 0.0)
	breaker.set_physics_process(true)
	var before := int(player.get("hp"))
	var visible_tell := 0
	for _i in range(110):
		await _ticks()
		if int(breaker.get("state")) == int(states["TELL"]) and breaker.get("tell").visible:
			visible_tell += 1
		if not cues.is_empty():
			break
	breaker.set_physics_process(false)
	_check(visible_tell >= 50 and int(player.get("hp")) == before - 20 and cues.count("MELEE HIT") == 1, "Breaker has its own slower tell and one harder unguarded hit", " (%d visible tell frames, %d HP loss)" % [visible_tell, before - int(player.get("hp"))])

func _rewards() -> void:
	for i in IDS.size():
		var player := await _fresh()
		if not player.get("resources") is RefCounted:
			return
		var hp := 60
		var stamina := 30.0
		var magic := 20.0
		var cap_stamina := _meter(player, &"max_stamina")
		var cap_magic := _meter(player, &"max_magic")
		player.set("hp", hp)
		player.get("resources").set("stamina", stamina)
		player.get("resources").set("magic", magic)
		for foe in _enemies():
			foe.call("receive_strike", 999, 0, Vector3.FORWARD, 0.0)
		await _ticks(3)
		if not _check(arena.get("phase") == "WON" and arena.get("room_index") == 1, "room-one win offers a reward before rematch"):
			return
		if i == 0:
			var buttons: Array = arena.get("_boon_buttons")
			_check(buttons.size() == 6 and buttons.all(func(button): return button.is_visible_in_tree()), "all six reward choices are visible on the won room")
		var physical: Key = int(KEY_1) + i
		_key(physical, true)
		await _ticks(2)
		_key(physical, false)
		player = arena.get("player") as CharacterBody3D
		_freeze_ai()
		if not _check(arena.get("room_index") == 2 and arena.get("active_reward") == IDS[i] and arena.get("active_boon") == (IDS[i] if i < 3 else &""), "physical %d selects %s and opens room two" % [i + 1, IDS[i]]):
			continue
		match IDS[i]:
			&"field_mend":
				hp = mini(hp + 45, int(player.get("max_hp")))
			&"ether_flask":
				cap_magic += 20.0
				magic = minf(magic + 40.0, cap_magic)
			&"iron_breath":
				cap_stamina += 20.0
				stamina = minf(stamina + 35.0, cap_stamina)
		var close_stamina := absf(_meter(player, &"stamina") - stamina) < 2.0 # Allow a single normal regeneration frame after entering.
		var exact := int(player.get("hp")) == hp and close_stamina and absf(_meter(player, &"magic") - magic) < 0.20 and is_equal_approx(_meter(player, &"max_stamina"), cap_stamina) and is_equal_approx(_meter(player, &"max_magic"), cap_magic)
		_check(exact, "%s preserves carry-over and applies only its own refill/cap" % IDS[i], " (HP %d / STA %.2f/%.2f / MAG %.2f/%.2f)" % [int(player.get("hp")), _meter(player, &"stamina"), _meter(player, &"max_stamina"), _meter(player, &"magic"), _meter(player, &"max_magic")])
		match IDS[i]:
			&"gravity_well":
				_check(float(player.get("boon_effects")["push_cooldown_factor"]) < 1.0, "Gravity Well carries its selected push effect")
				await _breaker_trial(player)
			&"mirror_edge":
				_check(player.call("reflected_bolt_damage", 25) > 25, "Mirror Edge carries its selected reflection effect")
			&"phase_step":
				_check(float(player.get("boon_effects")["dodge_cooldown_factor"]) < 1.0, "Phase Step carries its selected dodge effect")
		await _ticks(2)
	_key(KEY_R, true)
	await _ticks(3)
	_key(KEY_R, false)
	var fresh := arena.get("player") as CharacterBody3D
	_check(arena.get("room_index") == 1 and arena.get("active_boon") == &"" and arena.get("active_reward") == &"" and _meter(fresh, &"stamina") == _meter(fresh, &"max_stamina") and _meter(fresh, &"magic") == _meter(fresh, &"max_magic") and int(fresh.get("hp")) == int(fresh.get("max_hp")), "only a new attempt fully restores the unmodified pools")

func _run() -> void:
	seed(10939)
	var main := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	var scene := load(main) as PackedScene if not main.is_empty() else null
	if not _check(scene != null, "configured game entry loads"):
		_finish()
		return
	arena = scene.instantiate()
	root.add_child(arena)
	current_scene = arena
	await _ticks(6)
	_key(KEY_M, true)
	await _ticks()
	_key(KEY_M, false)
	await _resource_inputs()
	await _blade_defense()
	await _rewards()
	_finish()
