extends Node3D
## Single-use, swept projectile. A parry changes allegiance; a roll lets it pass.
var player: CharacterBody3D
var shooter: CharacterBody3D
var heading := Vector3.FORWARD
var reflected := false
var crossed_player := false
var remaining := 2.8
var spent := false
var speed := 9.0
var trail: StandardMaterial3D

func _ready() -> void:
	add_to_group("bolts")
	var core := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = Vector3(0.12, 0.12, 0.55)
	core.mesh = shape
	trail = StandardMaterial3D.new()
	trail.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail.albedo_color = Color("#ffbe58")
	core.material_override = trail
	add_child(core)
	rotation.y = atan2(heading.x, heading.z)

func _physics_process(delta: float) -> void:
	if spent:
		return
	remaining -= delta
	if remaining <= 0.0 or not is_instance_valid(player):
		_finish()
		return
	var start := global_position
	var finish := start + heading * speed * delta
	if not reflected:
		if not crossed_player and _touch(start, finish, player.global_position, 0.55):
			crossed_player = true
			var from := start - heading * 0.65
			var result := str(player.call("receive_attack", 12, from, true))
			if result == "parried":
				reflected = true
				speed = 15.0
				remaining = 2.0
				heading = _return_direction()
				trail.albedo_color = Color("#78ffff")
				rotation.y = atan2(heading.x, heading.z)
				return
			if result != "evaded":
				_finish()
				return
	else:
		var nearest: Node3D = null
		var nearest_dist := INF
		for thing in get_tree().get_nodes_in_group("enemies"):
			var enemy := thing as Node3D
			if not is_instance_valid(enemy) or enemy.get("dead"):
				continue
			if _touch(start, finish, enemy.global_position, 0.64):
				var distance := _flat(enemy.global_position - start).dot(heading)
				if distance < nearest_dist:
					nearest_dist = distance
					nearest = enemy
		if nearest != null:
			var damage := int(player.call("reflected_bolt_damage", 25)) if player.has_method("reflected_bolt_damage") else 25
			nearest.call("receive_strike", damage, 40, heading, 4.0)
			_finish()
			return
	global_position = finish

func _return_direction() -> Vector3:
	if is_instance_valid(shooter) and not shooter.get("dead"):
		var back := _flat(shooter.global_position - global_position)
		if back.length_squared() > 0.0001:
			return back.normalized()
	var toward := -heading
	var best := 0.80
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not enemy is Node3D or enemy.get("dead"):
			continue
		var offset := _flat((enemy as Node3D).global_position - global_position).normalized()
		var alignment := offset.dot(-heading)
		if alignment > best:
			best = alignment
			toward = offset
	return toward

func _touch(start: Vector3, finish: Vector3, target: Vector3, radius: float) -> bool:
	var step := _flat(finish - start)
	var offset := _flat(target - start)
	var t := clampf(offset.dot(step) / maxf(step.length_squared(), 0.000001), 0.0, 1.0)
	return (offset - t * step).length_squared() <= radius * radius

func _flat(point: Vector3) -> Vector3:
	return Vector3(point.x, 0, point.z)

func _finish() -> void:
	spent = true
	queue_free()
