extends Node3D

const PLAYER_SCRIPT = preload("res://scripts/player.gd")
const ENEMY_SCRIPT = preload("res://scripts/enemy.gd")
const BOONS = preload("res://scripts/boons.gd")
const COMBAT_AUDIO = preload("res://scripts/combat_audio.gd")
const CHASE = preload("res://scripts/chase_camera.gd")
const FORCE_CRATE = preload("res://scripts/force_crate.gd")
const LEVEL_LAYOUT = preload("res://scripts/level_layout.gd")
const RESOURCE_REWARDS := [
	{"id": &"field_mend", "title": "Field Mend · Health", "description": "Restore 45 vitality, up to your maximum."},
	{"id": &"ether_flask", "title": "Ether Flask · Magic", "description": "Restore 40 magic and raise magic capacity by 20."},
	{"id": &"iron_breath", "title": "Iron Breath · Stamina", "description": "Restore 35 stamina and raise stamina capacity by 20."},
]
const MINT := Color("#6cf4de")
const AMBER := Color("#ffb662")
const SPUR_MAGIC_REWARD := 35.0
@export var run_seed: int = 0
var player: CharacterBody3D
var phase: String = "FIGHT"
var room_index: int = 1
var active_boon: StringName = &""
var active_reward: StringName = &""
var _carry: Dictionary = {}
var _stamina_bar: ProgressBar
var _magic_bar: ProgressBar
var _stamina_label: Label
var _magic_label: Label
var _layout: Node3D
var _boss: CharacterBody3D
var _boss_hp: ProgressBar
var _boss_name: Label
var _continue_button: Button
var _spur_button: Button
var _on_spur := false
var _spur_flank := 1.0
var _spur_blades := false
var _audio: Node
var _boon_row: GridContainer
var _boon_buttons: Array[Button] = []
var _fighters: Node3D
var _active: int = 0
var _attempt: int = 0
var _camera: Node3D
var _pause_panel: PanelContainer
var _reticle: Label
var _paused: bool = false
var _impact_freeze_ticks: int = 0
var _impact_frozen: Array[Node] = []
var _health: ProgressBar
var _health_label: Label
var _wave: Label
var _callout: Label
var _cue_clock: float = 0.0
var _end_panel: PanelContainer
var _end_title: Label
var _end_body: Label

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--run-seed="):
			var value := arg.trim_prefix("--run-seed=")
			if value.is_valid_int() and value.to_int() > 0:
				run_seed = value.to_int()
	if run_seed <= 0:
		run_seed = randi_range(1, 999999)
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed
	_spur_flank = -1.0 if rng.randi_range(0, 1) == 0 else 1.0
	_spur_blades = rng.randi_range(0, 1) == 1
	_audio = COMBAT_AUDIO.new()
	add_child(_audio)
	_build_room()
	_build_hud()
	reset_arena()

func reset_arena() -> void:
	_on_spur = false
	room_index = 1
	active_boon = &""
	active_reward = &""
	_carry.clear()
	_attempt += 1
	_start_room()

func choose_boon(id: StringName) -> void:
	if phase != "WON" or room_index != 1 or not is_instance_valid(player):
		return
	var valid := BOONS.has(id)
	for reward in RESOURCE_REWARDS:
		valid = valid or reward["id"] == id
	if not valid:
		return
	_snapshot_resources()
	match id:
		&"field_mend":
			_carry["hp"] = mini(int(player.get("max_hp")), int(_carry["hp"]) + 45)
		&"ether_flask":
			_carry["magic_max"] = float(_carry["magic_max"]) + 20.0
			_carry["magic"] = float(_carry["magic"]) + 40.0
		&"iron_breath":
			_carry["stamina_max"] = float(_carry["stamina_max"]) + 20.0
			_carry["stamina"] = float(_carry["stamina"]) + 35.0
	active_reward = id
	active_boon = id if BOONS.has(id) else &""
	room_index = 2
	_start_room()

func continue_to_boss() -> void:
	if phase != "WON" or room_index != 2 or not is_instance_valid(player):
		return
	_snapshot_resources()
	if _on_spur:
		_carry["magic"] = minf(float(_carry["magic"]) + SPUR_MAGIC_REWARD, float(_carry["magic_max"]))
	_on_spur = false
	room_index = 3
	_start_room()

func enter_iron_spur() -> void:
	if phase != "WON" or room_index != 2 or _on_spur or not is_instance_valid(player):
		return
	_snapshot_resources()
	_on_spur = true
	_start_room()

func _snapshot_resources() -> void:
	var source: RefCounted = player.get("resources")
	_carry = {
		"hp": int(player.get("hp")),
		"stamina": source.get("stamina"), "stamina_max": source.get("max_stamina"),
		"magic": source.get("magic"), "magic_max": source.get("max_magic"),
	}

func _start_room() -> void:
	_boss = null
	_boss_hp.hide()
	_boss_name.hide()
	_continue_button.hide()
	_spur_button.hide()
	_clear_impact(false)
	if is_instance_valid(_fighters):
		remove_child(_fighters)
		_fighters.queue_free()
	_clear_bolts()
	_fighters = Node3D.new()
	_fighters.name = "Fighters"
	add_child(_fighters)
	LEVEL_LAYOUT.build(_fighters, 4 if _on_spur else room_index, _spur_flank, _spur_blades)
	_layout = _fighters.get_node_or_null("LevelLayout") as Node3D
	phase = "FIGHT"
	_active = 2 if _on_spur else [2,3,1][room_index - 1]
	_paused = false
	_pause_panel.hide()
	_reticle.show()
	player = CharacterBody3D.new()
	player.name = "Player"
	player.set_script(PLAYER_SCRIPT)
	player.set("boon_effects", BOONS.effects(active_boon))
	player.position = Vector3(0.0, 0.0, 2.35)
	_fighters.add_child(player)
	if not _carry.is_empty():
		player.set("hp", int(_carry["hp"]))
		var live_resources: RefCounted = player.get("resources")
		live_resources.set("max_stamina", float(_carry["stamina_max"]))
		live_resources.set("max_magic", float(_carry["magic_max"]))
		live_resources.call("set_totals", float(_carry["stamina"]), float(_carry["magic"]))
	_camera.call("set_target", player, true)
	_camera.call("set_active", true)
	player.connect("died", _on_player_died)
	player.connect("feedback", _show_cue)
	player.connect("impact", _on_contact)
	match room_index:
		1:
			_spawn_enemy(Vector3(-3.35, 0.0, -2.4), false)
			_spawn_enemy(Vector3(4.5, 0.0, -3.75), true)
			_spawn_force_crate(Vector3(2.4, 0.0, 0.65))
			_show_cue("Aim at the marked crate: E pushes, C pulls.")
		2:
			if _on_spur:
				_spawn_enemy(Vector3(2.1 * _spur_flank, 0.0, -1.65), false, "breaker")
				if _spur_blades:
					_spawn_enemy(Vector3(-2.7 * _spur_flank, 0.0, -4.25), false)
					_show_cue("Twin blades. Use the short screen to split their approach.")
				else:
					_spawn_enemy(Vector3(-2.7 * _spur_flank, 0.0, -4.25), true)
					_show_cue("A blade and a marksman. Use the long screen to break line of sight.")
			else:
				_spawn_enemy(Vector3(-4.5, 0.0, -2.5), false)
				_spawn_enemy(Vector3(4.0, 0.0, -1.8), false, "breaker")
				_spawn_enemy(Vector3(0.0, 0.0, -5.0), true)
				_spawn_force_crate(Vector3(-2.5, 0.0, -1.2))
				_show_cue("Use the relays to cut off incoming bolts.")
		3:
			_spawn_enemy(Vector3(0.0, 0.0, -3.1), false, "forge_warden")
			_boss_hp.show()
			_boss_name.show()
			_show_cue("Watch the shoulder and the raised blade. Punish the recovery.")
	_end_panel.hide()

func _spawn_force_crate(at: Vector3) -> void:
	var crate := CharacterBody3D.new()
	crate.name = "Force Crate"
	crate.set_script(FORCE_CRATE)
	crate.position = at
	_fighters.add_child(crate)
	crate.connect("impact", _on_contact)

func _spawn_enemy(pos: Vector3, is_ranged: bool, variant: String = "warden") -> void:
	var enemy := CharacterBody3D.new()
	match variant:
		"forge_warden":
			enemy.name = "Forge Warden"
			_boss = enemy
		"breaker":
			enemy.name = "Breaker"
		_:
			enemy.name = "Bolt Warden" if is_ranged else "Blade Warden"
	enemy.set_script(ENEMY_SCRIPT)
	enemy.set("ranged", is_ranged)
	enemy.set("variant", variant)
	enemy.set("player", player)
	enemy.position = pos
	_fighters.add_child(enemy)
	enemy.connect("died", _on_enemy_died)
	enemy.connect("impact", _on_contact)

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pad_menu"):
		if phase == "FIGHT":
			_toggle_pause()
		elif phase == "LOST" or (phase == "WON" and room_index == 3):
			reset_arena()
		get_viewport().set_input_as_handled()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if (event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE) and _paused:
		_toggle_pause()
		get_viewport().set_input_as_handled()
		return
	if event.physical_keycode == KEY_H:
		var movement := not bool(_camera.get("impact_motion_enabled"))
		_camera.set("impact_motion_enabled", movement)
		_show_cue("Camera impact on" if movement else "Camera impact off")
		return
	if event.physical_keycode == KEY_M:
		_audio.set("enabled", not bool(_audio.get("enabled")))
		_show_cue("Sound on" if bool(_audio.get("enabled")) else "Sound muted")
		return
	if phase == "WON" and room_index == 2 and not _on_spur and event.physical_keycode == KEY_G:
		enter_iron_spur()
		get_viewport().set_input_as_handled()
		return
	if phase == "WON" and room_index == 2 and (event.keycode == KEY_ENTER or event.physical_keycode == KEY_ENTER):
		continue_to_boss()
		get_viewport().set_input_as_handled()
		return
	if phase == "WON" and room_index == 1:
		var index := int(event.physical_keycode) - int(KEY_1)
		if index >= 0 and index < _boon_buttons.size():
			_boon_buttons[index].pressed.emit()

func _process(delta: float) -> void:
	if Input.is_action_just_pressed("restart"):
		reset_arena()
	if not is_instance_valid(player):
		return
	var life := int(player.get("hp"))
	var maximum := maxi(1, int(player.get("max_hp")))
	_health.max_value = maximum
	_health.value = life
	_health_label.text = "VITALITY   %d / %d" % [life, maximum]
	var reserves: RefCounted = player.get("resources")
	if reserves:
		_stamina_bar.max_value = float(reserves.get("max_stamina"))
		_stamina_bar.value = float(reserves.get("stamina"))
		_magic_bar.max_value = float(reserves.get("max_magic"))
		_magic_bar.value = float(reserves.get("magic"))
		_stamina_label.text = "STAMINA   %d / %d" % [int(_stamina_bar.value), int(_stamina_bar.max_value)]
		_magic_label.text = "MAGIC   %d / %d" % [int(_magic_bar.value), int(_magic_bar.max_value)]
	var title := str(_layout.get_meta("title")).to_upper()
	var step := "DETOUR" if _on_spur else "%d / 3" % room_index
	_wave.text = "%s   ·   %s   ·   %02d LEFT" % [title, step, _active]
	if is_instance_valid(_boss):
		_boss_hp.max_value = maxi(1, int(_boss.get("max_hp")))
		_boss_hp.value = int(_boss.get("hp"))
	_cue_clock = maxf(0.0, _cue_clock - delta)
	_callout.modulate.a = minf(_cue_clock * 3.0, 1.0)

func _physics_process(_delta: float) -> void:
	if _impact_freeze_ticks > 0:
		_impact_freeze_ticks -= 1
		if _impact_freeze_ticks == 0:
			_clear_impact(phase == "FIGHT" and not _paused)

func _clear_impact(restore: bool) -> void:
	if restore:
		for actor in _impact_frozen:
			if is_instance_valid(actor) and not actor.is_queued_for_deletion():
				actor.set_physics_process(true)
	_impact_frozen.clear()
	_impact_freeze_ticks = 0

func _on_contact(cue: String, strength: float) -> void:
	if phase != "FIGHT" or _paused:
		return
	_audio.call("play_cue", cue)
	if cue == "MELEE MISS":
		return
	_camera.call("add_impact", strength)
	# Pause simulation for ~33 ms on real heavy contacts. Camera and input stay live.
	if strength >= 0.62 and _impact_freeze_ticks == 0:
		_impact_freeze_ticks = 3
		var actors := _fighters.get_children() + get_tree().get_nodes_in_group("bolts")
		for actor in actors:
			if actor.is_physics_processing() and not actor.is_queued_for_deletion():
				actor.set_physics_process(false)
				_impact_frozen.append(actor)

func _on_enemy_died() -> void:
	_active = maxi(0, _active - 1)
	if _active == 0 and phase == "FIGHT":
		if room_index == 1:
			_finish("WON", "ROOM CLEARED", "Take one reward into Twin Relays. Health, stamina and magic carry over; only Field Mend heals you.")
		elif room_index == 2:
			if _on_spur:
				_finish("WON", "IRON SPUR CLEARED", "Recover up to %d magic on entering the Crown Chamber." % int(SPUR_MAGIC_REWARD))
			else:
				_finish("WON", "RELAYS CLEARED", "Go straight to the Forge Warden, or fight two more enemies to recover magic. Run seed: %d." % run_seed)
		else:
			_finish("WON", "FORGE MASTERED", "The Forge Warden is down. Start over to try another route through the fights.")
	elif phase == "FIGHT":
		_show_cue("One warden remains.")

func _on_player_died() -> void:
	if phase == "FIGHT":
		_finish("LOST", "SIGNAL LOST", "Try holding guard under pressure, then tap it again just before a strike or bolt.")

func _toggle_pause() -> void:
	if phase != "FIGHT":
		return
	_clear_impact(true)
	_paused = not _paused
	player.set_physics_process(not _paused)
	for foe in get_tree().get_nodes_in_group("enemies"):
		if not bool(foe.get("dead")):
			foe.set_physics_process(not _paused)
	for actor in get_tree().get_nodes_in_group("force_props") + get_tree().get_nodes_in_group("bolts"):
		actor.set_physics_process(not _paused)
	_camera.call("set_active", not _paused)
	_reticle.visible = not _paused
	_pause_panel.visible = _paused

func _clear_bolts() -> void:
	for bolt in get_tree().get_nodes_in_group("bolts"):
		bolt.set_physics_process(false)
		bolt.queue_free()

func _finish(new_phase: String, heading: String, detail: String) -> void:
	_clear_impact(false)
	phase = new_phase
	_camera.call("set_active", false)
	_reticle.hide()
	player.set_physics_process(false)
	for foe in get_tree().get_nodes_in_group("enemies"):
		foe.set_physics_process(false)
	_clear_bolts()
	for crate in get_tree().get_nodes_in_group("force_props"):
		crate.set_physics_process(false)
	_end_title.text = heading
	_end_title.add_theme_color_override("font_color", MINT if new_phase == "WON" else AMBER)
	_end_body.text = detail
	_boon_row.visible = new_phase == "WON" and room_index == 1
	if new_phase == "WON" and is_instance_valid(_layout):
		var marker := _layout.get_node_or_null("RewardShrine/Awakened" if room_index == 1 else "FinishSeal/Awakened") as Node3D
		if marker:
			marker.show()
	_continue_button.visible = new_phase == "WON" and room_index == 2
	_continue_button.text = "Crown Chamber · Direct  [Enter]" if not _on_spur else "Crown Chamber · Claim magic  [Enter]"
	_spur_button.text = "Iron Spur · %s · +%d magic  [G]" % ["Twin blades" if _spur_blades else "Blade + marksman", int(SPUR_MAGIC_REWARD)]
	_spur_button.visible = _continue_button.visible and not _on_spur
	_end_panel.show()
	if _boon_row.visible:
		_boon_buttons[0].grab_focus()
	elif _continue_button.visible:
		_continue_button.grab_focus()
	_audio.call("play_cue", new_phase)

func _show_cue(value: String) -> void:
	_audio.call("play_cue", value)
	_callout.text = value
	_cue_clock = 2.2

func _build_room() -> void:
	_camera = CHASE.new()
	_camera.name = "ChaseRig"
	add_child(_camera)
	_camera.connect("pause_requested", _toggle_pause)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("#161529")
	world.environment.fog_enabled = true
	world.environment.fog_light_color = Color("#25213b")
	world.environment.fog_density = 0.026
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("#b4a8e9")
	world.environment.ambient_light_energy = 0.57
	add_child(world)
	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-58.0, -28.0, 0.0)
	key_light.light_color = Color("#ffdec2")
	key_light.light_energy = 1.25
	key_light.shadow_enabled = true
	key_light.directional_shadow_max_distance = 32.0
	add_child(key_light)
	_box(Vector3(0,-0.5,0), Vector3(23,0.98,17), Color("#111c2c"))
	for x in range(-5,6):
		for z in range(-3,4):
			var c := Color("#332741") if (x + z) % 2 == 0 else Color("#2b243b")
			_box(Vector3(x*2.0,-0.09,z*2.0),Vector3(1.96,0.12,1.96),c)
	_box(Vector3(0,-0.07,-7.0),Vector3(22.1,0.13,0.085),MINT,true)
	_box(Vector3(0,-0.07,7.0),Vector3(22.1,0.13,0.085),MINT,true)
	_box(Vector3(-11,-0.07,0),Vector3(0.085,0.13,14.0),MINT,true)
	_box(Vector3(11,-0.07,0),Vector3(0.085,0.13,14.0),MINT,true)
	_wall(Vector3(0,0.6,-7.5),Vector3(22.5,1.2,0.55))
	_wall(Vector3(0,0.15,7.5),Vector3(22.5,0.34,0.55))
	_wall(Vector3(-11.25,0.3,0),Vector3(0.5,0.6,15.5))
	_wall(Vector3(11.25,0.3,0),Vector3(0.5,0.6,15.5))
	for x in [-9.7, 9.7]:
		_box(Vector3(x,0.85,-7.55),Vector3(0.7,1.7,0.7),Color("#354765"))
		_box(Vector3(x,1.72,-7.55),Vector3(0.54,0.13,0.54),MINT,true)
	for x in [-2.1, 0.0, 2.1]:
		_box(Vector3(x,-0.03,-5.85),Vector3(1.1,0.05,0.045),AMBER,true)

	# An original ink-and-ember silhouette: gate, distant columns and warm pools.
	_box(Vector3(0.0,-0.68,-0.8),Vector3(47.0,0.32,36.0),Color("#1d172a"))
	for column in range(-4,5):
		var x := float(column) * 3.4
		var height := 2.45 + float(abs(column) % 3) * 0.55
		_box(Vector3(x, height * 0.5, -9.5),Vector3(1.0,height,1.05),Color("#29213b"))
		_box(Vector3(x, height + 0.08, -9.5),Vector3(1.28,0.22,1.28),Color("#423156"))
		if column % 2 != 0:
			_box(Vector3(x,0.88,-8.91),Vector3(0.26,1.26,0.075),AMBER,true)
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(x,1.25,-8.3)
			lamp.light_color = Color("#ff9b5f")
			lamp.light_energy = 1.3
			lamp.omni_range = 4.5
			add_child(lamp)
	for side in [-1.0,1.0]:
		var x := 3.2 * float(side)
		_box(Vector3(x,2.4,-10.75),Vector3(1.7,4.8,1.6),Color("#1f1831"))
		_box(Vector3(x,4.62,-10.7),Vector3(2.1,0.36,1.85),Color("#62405c"))
		_box(Vector3(6.9 * float(side),0.09,-6.5),Vector3(2.1,0.16,0.15),Color("#8b6665"))
	_box(Vector3(0.0,5.3,-10.75),Vector3(8.1,1.3,1.55),Color("#2e2442"))
	_box(Vector3(0.0,5.92,-9.92),Vector3(6.15,0.10,0.1),AMBER,true)
	var sigil := _box(Vector3(0.0,6.2,-10.75),Vector3(0.85,0.85,0.44),MINT,true)
	sigil.rotation.z = PI / 4.0

func _wall(at: Vector3, size: Vector3) -> void:
	_box(at,size,Color("#344663"))
	var body := StaticBody3D.new()
	body.position = at
	var hitbox := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x,2.4,size.z)
	hitbox.shape = shape
	body.add_child(hitbox)
	add_child(body)

func _box(at: Vector3, size: Vector3, color: Color, glow: bool = false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.84
	if glow:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	node.mesh = mesh
	node.position = at
	add_child(node)
	return node

func _label(value: String, font: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size",font)
	label.add_theme_color_override("font_color",color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _style(fill: Color, edge: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(1)
	s.set_corner_radius_all(7)
	s.content_margin_left = 20
	s.content_margin_right = 20
	s.content_margin_top = 13
	s.content_margin_bottom = 13
	return s

func _make_meter(color: Color) -> ProgressBar:
	var meter := ProgressBar.new()
	meter.custom_minimum_size = Vector2(205, 7)
	meter.show_percentage = false
	var back := StyleBoxFlat.new()
	back.bg_color = Color("#14213a")
	back.set_corner_radius_all(3)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(3)
	meter.add_theme_stylebox_override("background", back)
	meter.add_theme_stylebox_override("fill", fill)
	return meter

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var screen := Control.new()
	layer.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var header := VBoxContainer.new()
	header.position = Vector2(25,16)
	screen.add_child(header)
	header.add_child(_label("PARALLAX FORGE",26,Color("#edf5ff")))
	_wave = _label("",13,MINT)
	header.add_child(_wave)
	_health_label = _label("",12,Color("#b8cde2"))
	header.add_child(_health_label)
	_health = ProgressBar.new()
	_health.custom_minimum_size = Vector2(260,12)
	_health.show_percentage = false
	_health.add_theme_stylebox_override("background",_style(Color("#172439"),Color("#45617c")))
	_health.add_theme_stylebox_override("fill",_style(MINT,MINT))
	header.add_child(_health)
	_stamina_label = _label("",12,Color("#c3d989"))
	header.add_child(_stamina_label)
	_stamina_bar = _make_meter(Color("#81af5e"))
	header.add_child(_stamina_bar)
	_magic_label = _label("",12,Color("#bda3eb"))
	header.add_child(_magic_label)
	_magic_bar = _make_meter(Color("#a67de2"))
	header.add_child(_magic_bar)
	_boss_name = _label("FORGE WARDEN", 14, AMBER)
	header.add_child(_boss_name)
	_boss_hp = _make_meter(Color("#dd7865"))
	header.add_child(_boss_hp)
	var footer := PanelContainer.new()
	screen.add_child(footer)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_top = -80
	footer.offset_bottom = -12
	footer.offset_left = 24
	footer.offset_right = -24
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_theme_stylebox_override("panel",_style(Color("#122038ed"),Color("#354765")))
	var controls := VBoxContainer.new()
	footer.add_child(controls)
	controls.add_child(_label("WASD Move   ·   Mouse Look   ·   LMB Strike   ·   RMB Parry / Hold Guard   ·   F Heavy   ·   Space Dodge   ·   E Push  ·  C Pull",15,Color("#e6f1ff")))
	controls.add_child(_label("PAD   Sticks Move/Look  ·  X/Y Light/Heavy  ·  LB Parry/Guard  ·  A Dodge  ·  B Push  ·  RB Pull    |    Esc/Start Pause  ·  R Restart  ·  M Sound  ·  H Camera Impact",13,Color("#a5bfd9")))
	_callout = _label("",18,AMBER)
	screen.add_child(_callout)
	_callout.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_callout.offset_top = -112
	_callout.offset_bottom = -86
	_callout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reticle = _label("·",23,Color("#a9cfc6"))
	screen.add_child(_reticle)
	_reticle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_reticle.offset_left = -12
	_reticle.offset_right = 12
	_reticle.offset_top = -15
	_reticle.offset_bottom = 15
	_reticle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reticle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var center := CenterContainer.new()
	screen.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_end_panel = PanelContainer.new()
	_end_panel.custom_minimum_size = Vector2(460,180)
	center.add_child(_end_panel)
	_end_panel.add_theme_stylebox_override("panel",_style(Color("#0e1a2cf8"),MINT))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",10)
	_end_panel.add_child(body)
	_end_title = _label("",33,MINT)
	body.add_child(_end_title)
	_end_body = _label("",17,Color("#d7e9fc"))
	_end_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end_body.custom_minimum_size.x = 420
	body.add_child(_end_body)
	_boon_row = GridContainer.new()
	_boon_row.columns = 2
	_boon_row.add_theme_constant_override("h_separation", 10)
	_boon_row.add_theme_constant_override("v_separation", 10)
	body.add_child(_boon_row)
	var rewards: Array = BOONS.choices()
	rewards.append_array(RESOURCE_REWARDS)
	for choice: Dictionary in rewards:
		var option := Button.new()
		option.text = "%d. %s\n%s" % [_boon_buttons.size() + 1, choice["title"], choice["description"]]
		option.add_theme_font_size_override("font_size", 14)
		option.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		option.custom_minimum_size = Vector2(310, 65)
		option.pressed.connect(choose_boon.bind(choice["id"]))
		_boon_row.add_child(option)
		_boon_buttons.append(option)
	_continue_button = Button.new()
	_continue_button.text = "Enter Crown Chamber  [Enter]"
	_continue_button.pressed.connect(continue_to_boss)
	body.add_child(_continue_button)
	_spur_button = Button.new()
	_spur_button.text = "Iron Spur · +%d magic if cleared  [G]" % int(SPUR_MAGIC_REWARD)
	_spur_button.pressed.connect(enter_iron_spur)
	body.add_child(_spur_button)
	var retry := Button.new()
	retry.text = "New attempt   [R]"
	retry.pressed.connect(reset_arena)
	body.add_child(retry)
	_pause_panel = PanelContainer.new()
	center.add_child(_pause_panel)
	_pause_panel.add_theme_stylebox_override("panel",_style(Color("#1c182ef7"),MINT))
	var pause_body := VBoxContainer.new()
	_pause_panel.add_child(pause_body)
	pause_body.add_child(_label("PAUSED",32,MINT))
	var resume := Button.new()
	resume.text = "Resume  [Esc / Start]"
	resume.pressed.connect(_toggle_pause)
	pause_body.add_child(resume)
	_pause_panel.hide()
