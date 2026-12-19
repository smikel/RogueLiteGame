extends Node3D

const PLAYER_SCRIPT = preload("res://scripts/player.gd")
const ENEMY_SCRIPT = preload("res://scripts/enemy.gd")
const BOONS = preload("res://scripts/boons.gd")
const COMBAT_AUDIO = preload("res://scripts/combat_audio.gd")
const MINT := Color("#6cf4de")
const AMBER := Color("#ffb662")
var player: CharacterBody3D
var phase: String = "FIGHT"
var room_index: int = 1
var active_boon: StringName = &""
var _audio: Node
var _boon_row: VBoxContainer
var _boon_buttons: Array[Button] = []
var _fighters: Node3D
var _active: int = 0
var _attempt: int = 0
var _camera: Camera3D
var _health: ProgressBar
var _health_label: Label
var _wave: Label
var _callout: Label
var _cue_clock: float = 0.0
var _end_panel: PanelContainer
var _end_title: Label
var _end_body: Label

func _ready() -> void:
	_audio = COMBAT_AUDIO.new()
	add_child(_audio)
	_build_room()
	_build_hud()
	reset_arena()

func reset_arena() -> void:
	room_index = 1
	active_boon = &""
	_attempt += 1
	_start_room()

func choose_boon(id: StringName) -> void:
	if phase != "WON" or room_index != 1 or not BOONS.has(id):
		return
	active_boon = id
	room_index = 2
	_start_room()

func _start_room() -> void:
	if is_instance_valid(_fighters):
		remove_child(_fighters)
		_fighters.queue_free()
	_clear_bolts()
	_fighters = Node3D.new()
	_fighters.name = "Fighters"
	add_child(_fighters)
	phase = "FIGHT"
	_active = 2 if room_index == 1 else 3
	_camera.make_current()
	player = CharacterBody3D.new()
	player.name = "Player"
	player.set_script(PLAYER_SCRIPT)
	player.set("boon_effects", BOONS.effects(active_boon))
	player.position = Vector3(0.0, 0.0, 3.8)
	_fighters.add_child(player)
	player.connect("died", _on_player_died)
	player.connect("feedback", _show_cue)
	if room_index == 1:
		_spawn_enemy(Vector3(-3.35, 0.0, -2.4), false)
		_spawn_enemy(Vector3(4.5, 0.0, -3.75), true)
	else:
		_spawn_enemy(Vector3(-4.5, 0.0, -2.5), false)
		_spawn_enemy(Vector3(4.0, 0.0, -1.8), false)
		_spawn_enemy(Vector3(0.0, 0.0, -5.0), true)
	_end_panel.hide()
	_show_cue("Read the wind-up. Parry just before impact." if room_index == 1 else "Rematch: your vitality is restored. Try your new boon.")

func _spawn_enemy(pos: Vector3, is_ranged: bool) -> void:
	var enemy := CharacterBody3D.new()
	enemy.name = "Bolt Warden" if is_ranged else "Blade Warden"
	enemy.set_script(ENEMY_SCRIPT)
	enemy.set("ranged", is_ranged)
	enemy.set("player", player)
	enemy.position = pos
	_fighters.add_child(enemy)
	enemy.connect("died", _on_enemy_died)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_M:
		_audio.set("enabled", not bool(_audio.get("enabled")))
		_show_cue("Sound on" if bool(_audio.get("enabled")) else "Sound muted")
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
	_wave.text = "ROOM %d / 2   ·   %02d WARDENS LEFT   ·   ATTEMPT %02d" % [room_index, _active, _attempt]
	_cue_clock = maxf(0.0, _cue_clock - delta)
	_callout.modulate.a = minf(_cue_clock * 3.0, 1.0)

func _on_enemy_died() -> void:
	_active = maxi(0, _active - 1)
	if _active == 0 and phase == "FIGHT":
		if room_index == 1:
			_finish("WON", "ROOM CLEARED", "Choose a boon for the rematch. Your vitality will be restored.")
		else:
			_finish("WON", "FORGE MASTERED", "All five wardens defeated. Start a new attempt to try a different boon.")
	elif phase == "FIGHT":
		_show_cue("One warden remains.")

func _on_player_died() -> void:
	if phase == "FIGHT":
		_finish("LOST", "SIGNAL LOST", "Try holding guard under pressure, then tap it again just before a strike or bolt.")

func _clear_bolts() -> void:
	for bolt in get_tree().get_nodes_in_group("bolts"):
		bolt.set_physics_process(false)
		bolt.queue_free()

func _finish(new_phase: String, heading: String, detail: String) -> void:
	phase = new_phase
	player.set_physics_process(false)
	for foe in get_tree().get_nodes_in_group("enemies"):
		foe.set_physics_process(false)
	_clear_bolts()
	_end_title.text = heading
	_end_title.add_theme_color_override("font_color", MINT if new_phase == "WON" else AMBER)
	_end_body.text = detail
	_boon_row.visible = new_phase == "WON" and room_index == 1
	_end_panel.show()
	if _boon_row.visible:
		_boon_buttons[0].grab_focus()
	_audio.call("play_cue", new_phase)

func _show_cue(value: String) -> void:
	_audio.call("play_cue", value)
	_callout.text = value
	_cue_clock = 2.2

func _build_room() -> void:
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 21.0
	_camera.position = Vector3(0.0, 17.0, 16.0)
	add_child(_camera)
	_camera.look_at(Vector3(0.0, 0.0, -0.35))
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("#09111f")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("#aac7ed")
	world.environment.ambient_light_energy = 0.71
	add_child(world)
	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-58.0, -28.0, 0.0)
	key_light.light_color = Color("#d3e7ff")
	key_light.light_energy = 1.16
	add_child(key_light)
	_box(Vector3(0,-0.5,0), Vector3(23,0.98,17), Color("#111c2c"))
	for x in range(-5,6):
		for z in range(-3,4):
			var c := Color("#202f43") if (x + z) % 2 == 0 else Color("#1d2a3d")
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

func _box(at: Vector3, size: Vector3, color: Color, glow: bool = false) -> void:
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
	controls.add_child(_label("WASD  Move   ·   Mouse  Aim   ·   L/R click  Light/Heavy   ·   Q  Guard/Parry   ·   Space  Dodge   ·   E  Push   ·   R  Restart   ·   M  Sound",15,Color("#e6f1ff")))
	controls.add_child(_label("PAD   Sticks  Move/Aim   ·   X/Y  Light/Heavy   ·   LB  Guard/Parry   ·   A  Dodge   ·   B  Push   ·   Start  Restart",13,Color("#a5bfd9")))
	_callout = _label("",18,AMBER)
	screen.add_child(_callout)
	_callout.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_callout.offset_top = -112
	_callout.offset_bottom = -86
	_callout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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
	_boon_row = VBoxContainer.new()
	_boon_row.add_theme_constant_override("separation", 7)
	body.add_child(_boon_row)
	for choice in BOONS.choices():
		var option := Button.new()
		option.text = "%d. %s\n%s" % [_boon_buttons.size() + 1, choice["title"], choice["description"]]
		option.custom_minimum_size = Vector2(560, 48)
		option.pressed.connect(choose_boon.bind(choice["id"]))
		_boon_row.add_child(option)
		_boon_buttons.append(option)
	var retry := Button.new()
	retry.text = "New attempt   [R / Start]"
	retry.pressed.connect(reset_arena)
	body.add_child(retry)
