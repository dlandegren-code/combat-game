extends Node3D
## Dev tool: the imported Alpine models side by side, a summer row and a winter row, under a sky.
## Writes .summer/local/alpine_preview_*.png and alpine_sizes.txt, then quits.

const SyntyModelScript := preload("res://scripts/synty_model.gd")

@export var names: PackedStringArray = PackedStringArray([
	"SM_Env_Pine_01", "SM_Env_Pine_02", "SM_Env_Pine_03", "SM_Env_Pine_04", "SM_Env_Pine_05",
	"SM_Env_Pine_NoLeaves_01", "SM_Env_Pine_Stump_01", "SM_Env_Bush_01", "SM_Env_Bush_02",
	"SM_Env_Bush_Flower_01", "SM_Env_Rock_01", "SM_Env_Rock_04", "SM_Env_Rock_07",
	"SM_Env_Rock_Rough_01", "SM_Env_Rock_Cliff_01", "SM_Env_Rock_Cliff_04", "SM_Env_Snow_Mound_01",
	"SM_Env_Branch_01", "SM_Env_Wood_Pile_01", "SM_Prop_Campfire_01", "SM_Env_Grass_01",
	"SM_Env_GroundCover_01", "SM_Env_Flowers_01", "SM_Env_Moss_Lumps_01"])
@export var spacing := 9.0


func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = ProceduralSkyMaterial.new()
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 60)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.35, 0.4, 0.3)
	ground.material_override = gm
	ground.position = Vector3(names.size() * spacing / 2.0, 0, 6)
	add_child(ground)
	var lines: Array[String] = []
	for row in [["summer", 0.0], ["winter", 14.0]]:
		for i in range(names.size()):
			var node := SyntyModelScript.alpine(names[i], 0, row[0])
			if node == null:
				continue
			node.position = Vector3(i * spacing, 0, row[1])
			add_child(node)
			if row[0] == "summer":
				var box := AABB()
				var first := true
				for mi in node.find_children("*", "MeshInstance3D", true, false):
					var b: AABB = mi.global_transform * mi.mesh.get_aabb()
					box = b if first else box.merge(b)
					first = false
				lines.append("%s: size=%s bottom=%.2f" % [names[i], box.size, box.position.y])
	var f := FileAccess.open("res://.summer/local/alpine_sizes.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 50
	# Three shots along the row, each framing a third of it, both seasons in view.
	var third := names.size() / 3.0
	for k in range(3):
		var mid := (k + 0.5) * third * spacing
		cam.position = Vector3(mid, 16, -26)
		cam.look_at(Vector3(mid, 3, 8), Vector3.UP)
		for j in range(6):
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("res://.summer/local/alpine_preview_%d.png" % k)
	get_tree().quit()
