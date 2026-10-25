extends Node3D
## Dev tool: the world-space bounds of meadow models as SyntyModel builds them (LOD0, painted).
## Writes .summer/local/meadow_sizes.txt and quits.

const SyntyModelScript := preload("res://scripts/synty_model.gd")
const NAMES := ["SM_Env_Tree_Birch_01", "SM_Env_Tree_Birch_02", "SM_Env_Tree_Birch_03",
	"SM_Env_Tree_Meadow_01", "SM_Env_Tree_Meadow_02", "SM_Env_Bush_01", "SM_Env_Bush_02",
	"SM_Env_Bush_03", "SM_Env_Rock_01", "SM_Env_Rock_02", "SM_Env_Rock_03", "SM_Env_Rock_04",
	"SM_Env_Rock_Pile_01", "SM_Env_Background_Hill_01", "SM_Env_Grass_Large_01",
	"SM_Prop_Mushroom_Group_02", "SM_Prop_Camp_Tent_01", "SM_Prop_Camp_Fireplace_01",
	"SM_Bld_Stone_Cabin_01"]


func _ready() -> void:
	var lines: Array[String] = []
	for n in NAMES:
		var node := SyntyModelScript.meadow(n)
		if node == null:
			lines.append("%s: (none)" % n)
			continue
		add_child(node)
		var box := AABB()
		var first := true
		for mi in node.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = mi.global_transform * mi.mesh.get_aabb()
			box = b if first else box.merge(b)
			first = false
		lines.append("%s: pos=%s size=%s" % [n, box.position, box.size])
		node.queue_free()
	var f := FileAccess.open("res://.summer/local/meadow_sizes.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	get_tree().quit()
