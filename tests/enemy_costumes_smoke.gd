extends SceneTree
## Validate the art against the real enemy scene graph, not a hand-maintained model.
var failures := 0
func _initialize() -> void:
	call_deferred("run")
func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
func run() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	var kinds := ["sweeper","ranged","breaker","forge_warden"]
	var meshes := {}
	for kind: String in kinds:
		var mob := preload("res://scripts/enemy.gd").new()
		mob.ranged = kind == "ranged"
		mob.variant = kind
		arena.add_child(mob)
		var gear := mob.torso.get_node_or_null("ForgedCostume") as MeshInstance3D
		check(gear != null, kind + ": visible rig owns costume")
		if not gear: continue
		check(gear.visible and gear.mesh.get_surface_count()==1 and gear.get_child_count()==0,kind+": one mesh surface, no collision or cue children")
		var bounds := gear.mesh.get_aabb()
		check(bounds.position.y > .25 and bounds.end.y < 2.15 and bounds.end.z <= .30, kind + ": clears floor tells and weapon lane")
		check(not meshes.has(gear.mesh),kind+": distinct silhouette mesh")
		meshes[gear.mesh] = true
		var other := Node3D.new()
		arena.add_child(other)
		preload("res://art/enemies/forge_costumes.gd").dress(other,kind)
		check((other.get_child(0) as MeshInstance3D).mesh == gear.mesh,kind+": repeated spawns reuse baked geometry")
	print("Costume failures: ",failures)
	quit(int(failures>0))
