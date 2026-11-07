extends RefCounted
## What an outdoor site LOOKS like: the sky and the light, the ground, the cover the generator
## put down, the wall of forest (or rock) round the rim, the horizon behind it, and the grass.
##
## The outdoor half of RoomBuilder, kept in its own file because RoomBuilder is about masonry.
## It only ever adds children to the builder, and it follows the builder's rules: decisions
## about what stands on which square are the layout's (WildsGenerator), and every cosmetic roll
## comes off the builder's own seeded _rng, AFTER everything with a gameplay meaning.
##
## THE RIM is where an outdoor site differs most from a dungeon. Nothing here makes it
## impassable — the layout has no floor there, and Combatant._is_in_arena already refuses it.
## The scenery's job is to make that refusal look like a place: a tree line packed too tight to
## walk through, then the wood going on behind it far enough that the camera never finds an
## edge to the world.

const SyntyModelScript := preload("res://scripts/synty_model.gd")
const TownAmbienceScript := preload("res://scripts/town_ambience.gd")
const ColumnScript := preload("res://scripts/column_obstacle.gd")
const LayoutScript := preload("res://scripts/dungeon_layout.gd")

const TILE := 4.0
const LAYER_GROUND := 1
const LAYER_OBSTACLE := 4

## How many tiles deep the packed tree line runs outside the field, and how far beyond it the
## thinner horizon band reaches (world units past the field's bounds).
const RIM_DEPTH := 3
const HORIZON_NEAR := 14.0
const HORIZON_FAR := 46.0
## The mountain band, for a kit with "peaks": further out still, past the horizon trees.
const PEAKS_NEAR := 70.0
const PEAKS_FAR := 110.0

## What a biome looks like. Models are meadow-pack names as SyntyModel.meadow takes them, each
## [name, min scale, max scale]. "cover" is keyed by the layout's feature types.
## Where the ground textures live (WildsDressing.KITS[...]["ground_layers"]).
const MT := "res://assets/Synty/PolygonMeadow/Textures/Terrain/"
const A := "res://assets/Synty/PolygonAlpine/Textures/"
const GROUND_SHADER := "res://assets/shaders/ground_blend.gdshader"

const BIRCHES := [["SM_Env_Tree_Birch_01", 0.75, 0.95], ["SM_Env_Tree_Birch_02", 0.75, 0.95],
	["SM_Env_Tree_Birch_03", 1.0, 1.25]]
const KITS := {
	"woods": {
		"sky_top": Color(0.36, 0.52, 0.74),
		"sky_horizon": Color(0.72, 0.78, 0.80),
		"ground": Color(0.29, 0.36, 0.18),
		"fog": Color(0.70, 0.76, 0.74),
		"fog_density": 0.006,
		"sun_colour": Color(1.0, 0.95, 0.84),
		"sun_energy": 1.15,
		"ambient": 0.75,
		"cover": {
			"tree": BIRCHES,
			"bush": [["SM_Env_Bush_01", 0.5, 0.6], ["SM_Env_Bush_02", 0.38, 0.45],
				["SM_Env_Bush_03", 0.33, 0.38]],
			"rock": [["SM_Env_Rock_01", 0.75, 0.9], ["SM_Env_Rock_02", 0.7, 0.85]],
			"boulder": [["SM_Env_Rock_04", 0.75, 0.85], ["SM_Env_Rock_03", 0.9, 1.0]],
		},
		"rim": [["SM_Env_Tree_Birch_01", 0.95, 1.3], ["SM_Env_Tree_Birch_02", 0.95, 1.3],
			["SM_Env_Tree_Meadow_02", 0.8, 1.1]],
		"rim_under": [["SM_Env_Bush_01", 0.7, 1.0], ["SM_Env_Bush_03", 0.5, 0.7],
			["SM_Env_Rock_03", 0.8, 1.2]],
		"horizon": [["SM_Env_Tree_Meadow_01", 1.0, 1.5], ["SM_Env_Tree_Birch_01", 1.1, 1.5],
			["SM_Env_Tree_Meadow_02", 1.2, 1.6]],
		"horizon_count": 90,
		"ground_layers": {
			"base": MT + "Grass_Texture_02.png", "base_tiling": 6.0,
			"layers": [[MT + "Grass_Leaves_Texture_01.png", 6.0, 0.35, 12.0],
				[MT + "Moss_Texture_01.png", 5.0, 0.2, 8.0],
				[MT + "Dirt_Cracked_Leaves_Texture_01.png", 6.0, 0.14, 10.0]],
		},
		"clutter": [["SM_Env_Grass_Med_Clump_01", 0.7, 1.2, 3], ["SM_Env_Grass_Med_Clump_02", 0.7, 1.2, 3],
			["SM_Env_Grass_Med_Clump_03", 0.7, 1.2, 2], ["A:SM_Env_Grass_01", 0.7, 1.1, 4],
			["SM_Env_Flowers_Flat_01", 0.8, 1.2, 2], ["SM_Env_Flowers_Flat_02", 0.8, 1.2, 2],
			["SM_Env_Ground_Cover_01", 0.8, 1.3], ["SM_Env_Ground_Cover_02", 0.8, 1.3],
			["A:SM_Env_Rock_Small_03", 0.35, 0.55, 3], ["A:SM_Env_Rock_Small_01", 0.25, 0.4, 2],
			["A:SM_Env_Rock_Pebbles_01", 1.5, 2.5], ["A:SM_Env_Branch_02", 0.7, 1.0],
			["A:SM_Env_Branch_04", 0.8, 1.1], ["SM_Prop_Mushroom_Group_02", 2.0, 3.0, 2]],
		"clutter_per_tile": 4,
		"leaves": true,
	},
	# Grassland under a wide sky, hemmed in by rock: outcrops and scree where the woods have a
	# tree line, rolling hills on the horizon, the odd lone tree.
	"plain": {
		"sky_top": Color(0.30, 0.50, 0.80),
		"sky_horizon": Color(0.80, 0.84, 0.86),
		"ground": Color(0.42, 0.46, 0.24),
		"fog": Color(0.80, 0.84, 0.86),
		"fog_density": 0.003,
		"sun_colour": Color(1.0, 0.96, 0.86),
		"sun_energy": 1.3,
		"ambient": 0.8,
		"cover": {
			"tree": [["SM_Env_Tree_Meadow_02", 0.42, 0.5], ["SM_Env_Tree_Birch_03", 1.0, 1.2]],
			"bush": [["SM_Env_Bush_02", 0.38, 0.45], ["SM_Env_Bush_03", 0.33, 0.38]],
			"rock": [["SM_Env_Rock_01", 0.8, 0.95], ["SM_Env_Rock_02", 0.75, 0.9]],
			"boulder": [["SM_Env_Rock_04", 0.8, 0.9], ["SM_Env_Rock_03", 0.95, 1.05]],
		},
		"rim": [["SM_Env_Rock_04", 1.4, 2.0], ["SM_Env_Rock_03", 1.6, 2.2],
			["SM_Env_Rock_Pile_01", 0.5, 0.7]],
		"rim_under": [["SM_Env_Bush_02", 0.6, 0.9], ["SM_Env_Rock_02", 1.0, 1.4]],
		"horizon": [["SM_Env_Background_Hill_01", 1.5, 3.0], ["SM_Env_Background_Hill_01", 2.0, 3.5],
			["SM_Env_Tree_Meadow_01", 0.8, 1.2]],
		"horizon_count": 60,
		"ground_layers": {
			"base": MT + "Grass_Texture_01.png", "base_tiling": 6.0,
			"layers": [[MT + "Grass_Flowers_Texture_01.png", 5.0, 0.22, 11.0],
				[MT + "Grass_Pebbles_Texture_01.png", 6.0, 0.28, 9.0],
				[MT + "Dirt_Cracked_Pebbles_Texture_01.png", 6.0, 0.12, 13.0]],
		},
		"clutter": [["SM_Env_Grass_Med_Clump_01", 0.8, 1.3, 3], ["SM_Env_Grass_Med_Clump_02", 0.8, 1.3, 3],
			["SM_Env_Grass_Med_Clump_03", 0.8, 1.3, 2], ["A:SM_Env_Grass_01", 0.8, 1.2, 4],
			["SM_Env_Flowers_Flat_01", 0.8, 1.2, 3], ["SM_Env_Flowers_Flat_02", 0.8, 1.2, 3],
			["SM_Env_Flowers_Flat_03", 0.8, 1.2, 3], ["A:SM_Env_Flowers_01", 0.8, 1.1, 4],
			["A:SM_Env_Rock_Small_02", 0.3, 0.5, 2], ["A:SM_Env_Rock_Small_03", 0.35, 0.55, 3],
			["A:SM_Env_Rock_Pebbles_01", 1.5, 2.5], ["A:SM_Env_Rock_Pebbles_02", 1.5, 2.5]],
		"clutter_per_tile": 4,
		"leaves": false,
	},
	# Deep winter under a low grey sky: snow-laden pines, rock with snow on it, cliffs and pines
	# for the rim and mountains past them, snow coming down. All Alpine pack, painted "winter".
	"winter": {
		"season": "winter",
		"sky_top": Color(0.45, 0.53, 0.64),
		"sky_horizon": Color(0.74, 0.78, 0.83),
		"ground": Color(0.72, 0.77, 0.84),
		"fog": Color(0.7, 0.75, 0.81),
		"fog_density": 0.007,
		"sun_colour": Color(0.86, 0.9, 1.0),
		"sun_energy": 0.75,
		"ambient": 0.7,
		"cover": {
			"tree": [["A:SM_Env_Pine_03", 1.0, 1.15], ["A:SM_Env_Pine_05", 1.1, 1.3],
				["A:SM_Env_Pine_02", 0.6, 0.7]],
			"bush": [["A:SM_Env_Snow_Mound_01", 1.0, 1.2], ["A:SM_Env_Snow_Mound_02", 1.0, 1.2],
				["A:SM_Env_Pine_Stump_01", 1.2, 1.5]],
			"rock": [["A:SM_Env_Rock_04", 0.7, 0.8], ["A:SM_Env_Rock_05", 0.55, 0.65]],
			"boulder": [["A:SM_Env_Rock_Cliff_04", 0.18, 0.21], ["A:SM_Env_Rock_Cliff_03", 0.22, 0.26]],
		},
		"rim": [["A:SM_Env_Rock_Cliff_01", 0.45, 0.6], ["A:SM_Env_Rock_Cliff_02", 0.45, 0.6],
			["A:SM_Env_Rock_Cliff_07", 0.4, 0.55], ["A:SM_Env_Pine_01", 0.7, 0.9],
			["A:SM_Env_Pine_02", 0.8, 1.0], ["A:SM_Env_Pine_04", 0.9, 1.1]],
		"rim_under": [["A:SM_Env_Snow_Mound_03", 1.5, 2.5], ["A:SM_Env_Rock_Rough_01", 0.3, 0.45]],
		"horizon": [["A:SM_Env_Pine_01", 0.9, 1.2], ["A:SM_Env_Pine_02", 1.0, 1.3],
			["A:SM_Env_Background_Trees_01", 0.9, 1.2]],
		"horizon_count": 80,
		"peaks": [["A:SM_Env_MountainRange_01", 4.0, 6.0], ["A:SM_Env_MountainRange_02", 4.0, 6.0],
			["A:SM_Env_MountainRange_03", 5.0, 7.0]],
		"peaks_count": 14,
		"ground_layers": {
			"base": A + "Snow_01.png", "base_tiling": 8.0,
			"layers": [[A + "Snow_02.png", 8.0, 0.4, 16.0],
				[MT + "Mud_Gravel_Texture_01.png", 5.0, 0.12, 7.0],
				[MT + "Rock_Rough_Texture_01.png", 6.0, 0.1, 10.0]],
		},
		"clutter": [["A:SM_Env_Snow_Mound_03", 0.6, 1.0, 2], ["A:SM_Env_Snow_Mound_04", 0.4, 0.7],
			["A:SM_Env_Branch_01", 0.8, 1.1], ["A:SM_Env_Branch_02", 0.8, 1.1],
			["A:SM_Env_Rock_Small_02", 0.3, 0.5, 3], ["A:SM_Env_Rock_Small_03", 0.35, 0.55, 3],
			["A:SM_Env_Rock_Pebbles_02", 1.5, 2.5]],
		"clutter_per_tile": 2,
		"leaves": false,
		"precipitation": "snow",
	},
	# A dark, wet, close forest: green pines packed tight, dead trunks among them, moss and
	# bracken underfoot, rain coming through the canopy and the far trees lost in it.
	"deepwood": {
		"season": "summer",
		"sky_top": Color(0.32, 0.36, 0.4),
		"sky_horizon": Color(0.48, 0.52, 0.52),
		"ground": Color(0.2, 0.25, 0.15),
		"fog": Color(0.42, 0.47, 0.46),
		"fog_density": 0.02,
		"sun_colour": Color(0.78, 0.84, 0.9),
		"sun_energy": 0.5,
		"ambient": 0.65,
		"cover": {
			"tree": [["A:SM_Env_Pine_03", 1.0, 1.2], ["A:SM_Env_Pine_02", 0.6, 0.75],
				["A:SM_Env_Pine_05", 1.1, 1.3], ["A:SM_Env_Pine_NoLeaves_01", 0.45, 0.55]],
			"bush": [["SM_Env_Bush_01", 0.5, 0.6], ["SM_Env_Bush_03", 0.33, 0.38],
				["A:SM_Env_Bush_02", 0.9, 1.1]],
			"rock": [["A:SM_Env_Pine_Stump_01", 1.2, 1.5], ["A:SM_Env_Rock_04", 0.7, 0.8]],
			"boulder": [["A:SM_Env_Rock_09", 0.26, 0.29], ["A:SM_Env_Rock_08", 0.26, 0.28]],
		},
		"rim": [["A:SM_Env_Pine_01", 0.8, 1.0], ["A:SM_Env_Pine_02", 0.9, 1.1],
			["A:SM_Env_Pine_04", 1.0, 1.2], ["A:SM_Env_Pine_NoLeaves_01", 0.6, 0.8]],
		"rim_per_tile": 3,
		"rim_under": [["SM_Env_Bush_01", 0.7, 1.0], ["SM_Env_Bush_03", 0.5, 0.7],
			["A:SM_Env_Bush_01", 1.2, 1.6]],
		"horizon": [["A:SM_Env_Pine_01", 1.0, 1.3], ["A:SM_Env_Pine_04", 1.2, 1.5],
			["A:SM_Env_Background_Trees_01", 1.0, 1.3]],
		"horizon_count": 110,
		"ground_layers": {
			"base": A + "Synty_Alpine_Ground_Pine_basecolor.png", "base_tiling": 8.0,
			"layers": [[MT + "Moss_Texture_01.png", 5.0, 0.3, 10.0],
				[MT + "Mud_Debris_Texture_01.png", 6.0, 0.25, 8.0],
				[MT + "Grass_Texture_02.png", 6.0, 0.2, 14.0]],
			"tint": Color(0.85, 0.9, 0.85),
		},
		"clutter": [["SM_Env_Grass_Med_Clump_01", 0.7, 1.1, 2], ["A:SM_Env_Grass_01", 0.7, 1.0, 3],
			["SM_Env_Ground_Cover_01", 0.8, 1.3], ["SM_Env_Ground_Cover_02", 0.8, 1.3],
			["A:SM_Env_Branch_01", 0.8, 1.1], ["A:SM_Env_Branch_03", 0.8, 1.1],
			["A:SM_Env_Branch_04", 0.8, 1.1], ["A:SM_Env_Rock_Small_01", 0.25, 0.4, 2],
			["A:SM_Env_Rock_Pebbles_02", 1.5, 2.5], ["A:SM_Env_Bush_Flower_01", 0.4, 0.6, 2],
			["SM_Prop_Mushroom_Group_02", 2.0, 3.2, 3], ["SM_Prop_Mushroom_Group_03", 1.8, 2.8, 2]],
		"clutter_per_tile": 4,
		"leaves": false,
		"precipitation": "rain",
	},
}

var room: Node3D
var layout: RefCounted
var rng: RandomNumberGenerator
var kit: Dictionary
## Canopies near the play area, for the builder's OcclusionFader to ghost.
var occluders: Array = []
var _ambience: Node3D = null
## Where the fires are, lit once the ambience exists (it is built last: the wind it adds can only
## reach models that are already there).
var _fires: Array = []


func _init(builder: Node3D, the_layout: RefCounted, the_rng: RandomNumberGenerator) -> void:
	room = builder
	layout = the_layout
	rng = the_rng
	kit = KITS.get(String(layout.biome), KITS["woods"])


# --- Cover: what the layout put on the field --------------------------------

func build_cover(f: Dictionary) -> bool:
	## One of the layout's outdoor features; false when `f` is not one of them.
	var at: Vector3 = f["at"]
	match String(f["type"]):
		"tree", "bush", "rock":
			# Like a pillar: owns its square, gives cover, does not seal a diagonal past it.
			var body := StaticBody3D.new()
			body.set_script(ColumnScript)
			body.name = String(f["type"]).capitalize()
			body.collision_layer = LAYER_OBSTACLE
			body.position = Vector3(at.x, 0.0, at.z)
			var cs := CollisionShape3D.new()
			cs.shape = CylinderShape3D.new()
			body.add_child(cs)
			var visual := _model(kit["cover"][f["type"]], 0)
			if visual != null:
				body.add_child(visual)
				if f["type"] == "tree":
					_add_occluders(visual)
			room.add_child(body)
			return true
		"boulder":
			# Fills its square and stands taller than anybody: no step past it on the diagonal,
			# no sight line through it.
			var body := StaticBody3D.new()
			body.name = "Boulder"
			body.collision_layer = LAYER_OBSTACLE
			body.collision_mask = 0
			body.position = Vector3(at.x, 0.0, at.z)
			body.add_to_group("obstacles")
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(1.9, 3.0, 1.9)
			cs.shape = box
			cs.position = Vector3(0.0, 1.5, 0.0)
			body.add_child(cs)
			var visual := _model(kit["cover"]["boulder"], 0)
			if visual != null:
				body.add_child(visual)
			room.add_child(body)
			return true
	return false


func _model(choices: Array, lod: int) -> Node3D:
	## One of `choices`, turned and sized at random. A name starting "A:" is an Alpine-pack model,
	## painted for the kit's "season"; anything else is the meadow pack's.
	var pick: Array = choices[rng.randi() % choices.size()]
	var model_name := String(pick[0])
	var node: Node3D
	if model_name.begins_with("A:"):
		node = SyntyModelScript.alpine(model_name.substr(2), lod, String(kit.get("season", "summer")))
	else:
		node = SyntyModelScript.meadow(model_name, lod)
	if node == null:
		return null
	node.rotation_degrees = Vector3(0.0, rng.randf() * 360.0, 0.0)
	node.scale = Vector3.ONE * rng.randf_range(float(pick[1]), float(pick[2]))
	return node


func _add_occluders(node: Node) -> void:
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		occluders.append(mi)


# --- The world round it ----------------------------------------------------

func build_world() -> void:
	## After the cover and the fires (build_cover, build_campfire), so the wind reaches them.
	_build_weather()
	_build_ground()
	_build_rim()
	_build_horizon()
	_build_peaks()
	_build_clutter()
	_build_ambience()
	_build_precipitation()


func _build_weather() -> void:
	var env := WorldEnvironment.new()
	env.name = "Weather"
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = kit["sky_top"]
	sky_mat.sky_horizon_color = kit["sky_horizon"]
	sky_mat.ground_bottom_color = kit["ground"]
	sky_mat.ground_horizon_color = kit["sky_horizon"]
	sky.sky_material = sky_mat
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_sky_contribution = float(kit["ambient"])
	e.fog_enabled = true
	e.fog_light_color = kit["fog"]
	e.fog_density = float(kit["fog_density"])
	e.fog_sky_affect = 0.0
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	room.add_child(env)
	# The scene's own sun, recoloured for the biome rather than a second one added.
	var sun := room.get_parent().get_node_or_null("Sun") as DirectionalLight3D \
		if room.get_parent() != null else null
	if sun != null:
		sun.light_color = kit["sun_colour"]
		sun.light_energy = float(kit["sun_energy"])
		sun.directional_shadow_max_distance = 60.0


func _build_ground() -> void:
	var b: Rect2 = layout.bounds()
	var ground := MeshInstance3D.new()
	ground.name = "WildGround"
	var plane := PlaneMesh.new()
	var reach := HORIZON_FAR * 2.0 + 40.0
	plane.size = b.size + Vector2(reach, reach)
	ground.mesh = plane
	ground.material_override = _ground_material()
	ground.position = Vector3(b.get_center().x, -0.01, b.get_center().y)
	room.add_child(ground)
	# Something for the click-to-move ray to hit. Indoors every floor tile brings its own
	# collider; out here the plane above is only a picture, and the scene's own Ground box is
	# 30 units square — smaller than any field, so the party's end of it took no clicks at all.
	# The field's extent is enough: past it is out of bounds anyway (_is_in_arena).
	var floor_body := StaticBody3D.new()
	floor_body.name = "WildGroundBody"
	floor_body.collision_layer = LAYER_GROUND
	floor_body.collision_mask = 0
	floor_body.position = Vector3(b.get_center().x, 0.0, b.get_center().y)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(b.size.x, 0.2, b.size.y)
	cs.shape = box
	floor_body.add_child(cs)
	room.add_child(floor_body)


func _ground_material() -> Material:
	## The kit's textured ground (ground_blend.gdshader): a base and up to three overlays in
	## noise patches. The noise is seeded off the quest, so every site lays its patches out
	## differently. A kit with no "ground_layers" gets its flat "ground" colour.
	if not kit.has("ground_layers"):
		var soil := StandardMaterial3D.new()
		soil.albedo_color = kit["ground"]
		soil.roughness = 0.95
		soil.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		return soil
	var g: Dictionary = kit["ground_layers"]
	var m := ShaderMaterial.new()
	m.shader = load(GROUND_SHADER)
	m.set_shader_parameter("base_tex", load(String(g["base"])))
	m.set_shader_parameter("base_tiling", float(g.get("base_tiling", 6.0)))
	var tiling := Vector3(6, 6, 6)
	var cover := Vector3(-1, -1, -1)
	var patch := Vector3(10, 10, 10)
	var layers: Array = g.get("layers", [])
	for i in range(mini(3, layers.size())):
		var l: Array = layers[i]
		m.set_shader_parameter("layer%d_tex" % (i + 1), load(String(l[0])))
		tiling[i] = float(l[1])
		cover[i] = float(l[2])
		patch[i] = float(l[3])
	m.set_shader_parameter("layer_tiling", tiling)
	m.set_shader_parameter("layer_cover", cover)
	m.set_shader_parameter("layer_patch", patch)
	m.set_shader_parameter("tint", g.get("tint", Color.WHITE))
	var noise := FastNoiseLite.new()
	noise.seed = layout.quest_seed
	noise.frequency = 0.012
	noise.fractal_octaves = 3
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.normalize = true
	tex.noise = noise
	m.set_shader_parameter("noise_tex", tex)
	return m


func _rim_tiles() -> Dictionary:
	## Every tile that is NOT floor within RIM_DEPTH of one that is, with how far it is from the
	## floor (1 = right against it), Chebyshev.
	var out := {}
	for t in layout.tiles:
		for dz in range(-RIM_DEPTH, RIM_DEPTH + 1):
			for dx in range(-RIM_DEPTH, RIM_DEPTH + 1):
				var n: Vector2i = t + Vector2i(dx, dz)
				if layout.tiles.has(n):
					continue
				var d := maxi(absi(dx), absi(dz))
				if not out.has(n) or out[n] > d:
					out[n] = d
	return out


func _build_rim() -> void:
	## The tree line. Right against the field: two trees a tile with undergrowth between, near
	## enough LOD to read as trees, and ghosted when they stand between the camera and the party.
	## Further back, one or two a tile at a cheaper LOD and casting nothing, so the line has depth.
	var rim := _rim_tiles()
	var keys: Array = rim.keys()
	keys.sort()
	for t in keys:
		var d: int = rim[t]
		var dense: int = kit.get("rim_per_tile", 2)
		var trees := dense if d == 1 else rng.randi_range(1, dense)
		for i in range(trees):
			var node := _model(kit["rim"], 1 if d == 1 else 2)
			if node == null:
				continue
			node.position = _in_tile(t, 0.5)
			if d == 1:
				_add_occluders(node)
			else:
				_no_shadow(node)
			room.add_child(node)
		if d == 1:
			for i in range(rng.randi_range(1, 2)):
				var under := _model(kit["rim_under"], 1)
				if under == null:
					continue
				under.position = _in_tile(t, 0.3)
				room.add_child(under)


func _in_tile(t: Vector2i, margin: float) -> Vector3:
	return Vector3(t.x * TILE + rng.randf_range(margin, TILE - margin), 0.0,
		t.y * TILE + rng.randf_range(margin, TILE - margin))


func _build_horizon() -> void:
	## Big trees in a ring past the rim, so a camera turned outwards finds more wood rather than
	## the end of the world.
	var b: Rect2 = layout.bounds()
	var c := b.get_center()
	var half := b.size / 2.0
	var count: int = kit["horizon_count"]
	for i in range(count):
		var angle := rng.randf() * TAU
		var dir := Vector2(cos(angle), sin(angle))
		# Out to the bounds' edge along this direction, then the band beyond it.
		var to_edge := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
		var dist := to_edge + rng.randf_range(HORIZON_NEAR, HORIZON_FAR)
		var node := _model(kit["horizon"], 2)
		if node == null:
			continue
		node.position = Vector3(c.x + dir.x * dist, 0.0, c.y + dir.y * dist)
		_no_shadow(node)
		room.add_child(node)


func _build_peaks() -> void:
	## Mountains far beyond the wood, for a kit that has them: the pack's ranges are modelled
	## small and meant to be scaled up, and stood well back they close the horizon in rock.
	if not kit.has("peaks"):
		return
	var b: Rect2 = layout.bounds()
	var c := b.get_center()
	var count: int = kit.get("peaks_count", 14)
	for i in range(count):
		var angle := (float(i) + rng.randf_range(-0.3, 0.3)) / count * TAU
		var dist := maxf(b.size.x, b.size.y) / 2.0 + rng.randf_range(PEAKS_NEAR, PEAKS_FAR)
		var node := _model(kit["peaks"], 0)
		if node == null:
			continue
		node.position = Vector3(c.x + cos(angle) * dist, 0.0, c.y + sin(angle) * dist)
		_no_shadow(node)
		room.add_child(node)


func _build_precipitation() -> void:
	## Snow or rain over the field, for a kit with "precipitation". One emitter, a box over the
	## whole field, so the cost does not grow with the number of trees.
	var kind: String = kit.get("precipitation", "")
	if kind == "":
		return
	var b: Rect2 = layout.bounds()
	var p := GPUParticles3D.new()
	p.name = "Precipitation"
	p.position = Vector3(b.get_center().x, 16.0, b.get_center().y)
	p.visibility_aabb = AABB(Vector3(-b.size.x, -20.0, -b.size.y), Vector3(b.size.x * 2.0, 24.0, b.size.y * 2.0))
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(b.size.x / 2.0 + 6.0, 0.5, b.size.y / 2.0 + 6.0)
	mat.direction = Vector3(0.15, -1.0, 0.05)
	var quad := QuadMesh.new()
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.vertex_color_use_as_albedo = true
	if kind == "snow":
		p.amount = 1600
		p.lifetime = 9.0
		p.preprocess = 9.0
		mat.spread = 12.0
		mat.initial_velocity_min = 1.0
		mat.initial_velocity_max = 1.8
		mat.gravity = Vector3(0.25, -0.35, 0.1)
		mat.turbulence_enabled = true
		mat.turbulence_noise_strength = 0.6
		mat.color = Color(1.0, 1.0, 1.0, 0.9)
		quad.size = Vector2(0.12, 0.12)
		look.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		# A soft round flake rather than a square of white.
		var dot := GradientTexture2D.new()
		dot.fill = GradientTexture2D.FILL_RADIAL
		dot.fill_from = Vector2(0.5, 0.5)
		dot.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		dot.gradient = g
		dot.width = 32
		dot.height = 32
		look.albedo_texture = dot
	else:
		p.amount = 2600
		p.lifetime = 1.1
		p.preprocess = 1.1
		mat.spread = 3.0
		mat.initial_velocity_min = 16.0
		mat.initial_velocity_max = 19.0
		mat.gravity = Vector3(0.0, -4.0, 0.0)
		mat.color = Color(0.75, 0.8, 0.88, 0.3)
		quad.size = Vector2(0.018, 0.55)
		# Turned to face the camera round its own long axis, so a streak always reads as a streak.
		look.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	look.billboard_keep_scale = true
	quad.material = look
	p.process_material = mat
	p.draw_pass_1 = quad
	room.add_child(p)


func _build_clutter() -> void:
	## Grass tufts, flowers, stones, pebbles, twigs over the field — and along the inside of the
	## tree line, so the field does not stop at a hard edge. Below knee height, so it hides nothing
	## a rule cares about.
	##
	## In CLUMPS: a clutter entry's optional 4th number is how many of it may stand together, and
	## each clump draws between one and that many round a point. A tuft of three grasses with a
	## stone beside it reads as ground; the same five things salted evenly reads as a pattern.
	var per: int = kit["clutter_per_tile"]
	var tiles: Array = layout.tiles.keys()
	tiles.sort()
	var rim := _rim_tiles()
	var edge: Array = []
	for t in rim:
		if rim[t] == 1:
			edge.append(t)
	edge.sort()
	for t in tiles:
		for i in range(per):
			_clutter_clump(_in_tile(t, 0.3))
	for t in edge:
		for i in range(maxi(1, per / 2)):
			_clutter_clump(_in_tile(t, 0.3))


func _clutter_clump(at: Vector3) -> void:
	var choices: Array = kit["clutter"]
	var pick: Array = choices[rng.randi() % choices.size()]
	var most: int = int(pick[3]) if pick.size() > 3 else 1
	for k in range(rng.randi_range(1, most)):
		var node := _model([pick], 0)
		if node == null:
			continue
		var spread := 0.0 if k == 0 else 0.8
		node.position = at + Vector3(rng.randf_range(-spread, spread), 0.0, rng.randf_range(-spread, spread))
		_no_shadow(node)
		room.add_child(node)


func _build_ambience() -> void:
	## The town's moving parts, reused: wind in the leaves, a fire that flickers, leaves falling.
	_ambience = TownAmbienceScript.new()
	_ambience.name = "Ambience"
	room.add_child(_ambience)
	_ambience.setup(room)
	for at in _fires:
		_ambience.add_campfire(at)
	if kit.get("leaves", false):
		var b: Rect2 = layout.bounds()
		_ambience.add_falling_leaves(Vector3(b.get_center().x, 9.0, b.get_center().y),
			Vector3(b.size.x / 2.0, 1.0, b.size.y / 2.0))


func build_campfire(at: Vector3, pit_mesh: String, material: String) -> void:
	## A ring of stones and a fire in it, on a grid crossing: the collider is small and short —
	## a step can go round it and a shot can go over it — but no diagonal goes through it.
	var body := StaticBody3D.new()
	body.name = "Campfire"
	body.collision_layer = LAYER_OBSTACLE
	body.collision_mask = 0
	body.position = Vector3(at.x, 0.0, at.z)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.55
	cyl.height = 0.8
	cs.shape = cyl
	cs.position = Vector3(0.0, 0.4, 0.0)
	body.add_child(cs)
	var m: Mesh = load(pit_mesh)
	if m != null:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = load(material)
		mi.scale = Vector3.ONE * 0.9
		body.add_child(mi)
	room.add_child(body)
	_fires.append(at)


func _no_shadow(node: Node) -> void:
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
