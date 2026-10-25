extends RefCounted
class_name SyntyModel
## Turns a raw imported Synty FBX into something usable in a scene.
##
## The meadow pack ships as source FBX rather than as a Godot package, which means two things
## have to be fixed at instance time:
##
##   LODs. Synty bakes each level of detail as its OWN mesh — a birch arrives as
##   _LOD0.._LOD3 plus three more for its branches, all sitting in the same place. Instanced
##   as-is, every tree is four trees stacked inside each other: wrong silhouette, wrong
##   alpha, and four times the triangles. Everything but LOD0 is deleted.
##
##   Materials. The pack's materials are Unity shaders (wind, triplanar rock, billboard tree
##   cards) that carry no meaning in Godot, so the FBX arrives untextured. Each mesh is
##   painted by matching its NAME against the pack's own material list — see MATERIALS, whose
##   keys came out of MaterialList_PNB_Meadow_Forest.txt rather than from guesswork.
##
## The farm pack needs none of this: it ships as a Godot package with its materials already
## assigned, so load() is enough there.

const MEADOW_MODELS := "res://assets/Synty/PolygonMeadow/Models/"
const MEADOW_MATS := "res://assets/Synty/PolygonMeadow/Materials/"

## Longest match wins, so "Tree_Birch" beats "Tree" and "_Branches" beats the trunk rule.
## Left of the arrow is a fragment of the MESH name; right is the material to paint it with.
## HOW THE MAPPING WAS ESTABLISHED
## The pack's material list names a material per mesh but not a FILE, and its textures are not
## self-explanatory: treeBirch_01 looks like a billboard card and is in fact the tree's whole
## unwrap, canopy and trunk both. What settled it was reading the UVs off the meshes
## (tools/inspect_model.gd): a surface whose UVs sit in a small cell — the cabin's are
## 0.016..0.104 — is painted from the palette atlas, and one that spans the full 0..1, as
## every tree LOD0 does, has a sheet of its own. Branch cards have theirs too (bare twigs).
const MATERIALS := {
	"Tree_Birch_01_Branches": "meadow_branches_2",
	"Tree_Birch_02_Branches": "meadow_branches_2",
	"Tree_Birch_03_Branches": "meadow_branches_2",
	"Tree_Birch": "meadow_birch",
	"Tree_Meadow_01_Branches": "meadow_branches",
	"Tree_Meadow_02_Branches": "meadow_branches",
	"Tree_Meadow": "meadow_tree",
	"Bush": "meadow_tree",
	"Grass_Large": "meadow_grass_tall",
	"Grass_Med": "meadow_grass_med",
	"Grass": "meadow_grass_med",
	"Flowers_Flat": "meadow_flowers",
	"Ground_Cover": "meadow_groundcover",
	"Rock": "meadow_rock",
	"Background_Hill": "meadow_rock",
}

## Anything not matched above is a hard surface — a building, a fence, a crate — and the pack
## paints all of those with its one atlas.
const DEFAULT_MATERIAL := "meadow_atlas"

static var _cache := {}


static func meadow(model_name: String, lod: int = 0) -> Node3D:
	## Instance a meadow model by name, LODs pruned and materials applied.
	##
	## `lod` picks WHICH level to keep. A birch's LOD0 is 20,000 verts and its LOD2 is 5,700
	## for the same silhouette at distance — which is the difference between a forest that
	## closes the horizon and a forest that halves the frame rate. Synty baked these levels
	## and then the pack shipped them as separate meshes, so using them is just a matter of
	## keeping a different one.
	var packed := _load(MEADOW_MODELS + model_name + ".fbx")
	if packed == null:
		push_error("SyntyModel: no such meadow model: %s" % model_name)
		return null
	var node := packed.instantiate() as Node3D
	if node == null:
		return null
	_strip_lods(node, lod)
	_paint(node)
	return node


static func _load(path: String) -> PackedScene:
	if _cache.has(path):
		return _cache[path]
	var packed := load(path) as PackedScene
	# Cached because the town plants dozens of trees from a handful of files, and re-loading
	# the same FBX per tree is the difference between a scene that builds instantly and one
	# that hitches.
	_cache[path] = packed
	return packed


static func _strip_lods(root: Node, keep: int) -> void:
	var wanted := "_LOD%d" % keep
	var kept_any := false
	for child in root.get_children():
		_strip_lods(child, keep)
		if String(child.name).ends_with(wanted):
			kept_any = true
	for child in root.get_children():
		var name := String(child.name)
		if not name.contains("_LOD"):
			continue
		# Fall back to LOD0 for a model that has no level that deep — the bushes stop at LOD1.
		var keep_this := name.ends_with(wanted) if kept_any else name.ends_with("_LOD0")
		if not keep_this:
			root.remove_child(child)
			child.queue_free()


static func _paint(node: Node) -> void:
	var mesh_node := node as MeshInstance3D
	if mesh_node != null and mesh_node.mesh != null:
		var material := _material_for(String(mesh_node.name))
		if material != null:
			for surface in range(mesh_node.mesh.get_surface_count()):
				mesh_node.set_surface_override_material(surface, material)
	for child in node.get_children():
		_paint(child)


static func _material_for(mesh_name: String) -> Material:
	var best_key := ""
	for key in MATERIALS:
		if mesh_name.contains(key) and key.length() > best_key.length():
			best_key = key
	var mat_name: String = MATERIALS[best_key] if best_key != "" else DEFAULT_MATERIAL
	return _load_material(mat_name)


static func _load_material(mat_name: String) -> Material:
	var path := MEADOW_MATS + mat_name + ".tres"
	if _cache.has(path):
		return _cache[path]
	var mat := load(path) as Material
	if mat == null:
		push_error("SyntyModel: missing material %s" % path)
	_cache[path] = mat
	return mat


static func find_child_containing(root: Node, fragment: String) -> Node3D:
	## The one part of a model something needs to move on its own — the windmill's blades,
	## for instance, which are their own mesh precisely so they can turn.
	if String(root.name).contains(fragment):
		return root as Node3D
	for child in root.get_children():
		var found := find_child_containing(child, fragment)
		if found != null:
			return found
	return null


# --- The Alpine Mountain pack ------------------------------------------------
#
# Source FBX like the meadow pack, LODs and all, so the same pruning applies. The painting is
# different, because the pack is drawn by three Unity shaders rather than one atlas:
#
#   PINES are ONE surface holding trunk and needles, split by vertex colour (blue 1 = needle
#   card) — alpine_tree.gdshader. Which needle sheet each pine wants is from the pack's
#   MaterialList_PNB_Alpine_Mountain.txt (PINE_LEAVES).
#   CLIFFS, MOUNDS AND MOUNTAINS are triplanar in Unity and collapsed into one atlas cell here —
#   alpine_rock.gdshader puts a texture on top and another down the sides.
#   EVERYTHING ELSE is either a foliage card with its own sheet (bushes, grass, flowers) or a
#   hard surface on the palette atlas (rocks, stumps, branches, the campfire, log piles).
#
# `season` is "summer" or "winter": winter puts snow on the pines and on top of every rock.
#
# Only the pack's nature and the campfire and log piles were imported (assets/Synty/PolygonAlpine).
# Its tents, cabin, ice hut, sleeping bags, thermos, folding chairs, fishing gear and canoe are
# modern and were left in the zip on purpose.

const ALPINE_MODELS := "res://assets/Synty/PolygonAlpine/Models/"
const ALPINE_TEX := "res://assets/Synty/PolygonAlpine/Textures/"
const ALPINE_MAT := "res://assets/Synty/PolygonAlpine/Materials/"

## The billboard each pine turns into at its last LOD — a 20-vertex card that wants a picture of
## the whole tree, not the needle sheet (MaterialList_PNB_Alpine_Mountain.txt, "AlpineTree_0N_Card").
const PINE_CARDS := {
	"Pine_01": "TreePine_01.tga",
	"Pine_02": "TreePine_02.tga",
	"Pine_03": "TreePine_03.tga",
	"Pine_04": "pine04.tga",
	"Pine_05": "pine05.tga",
}
## Fewer vertices than this on a pine LOD and it is that card.
const CARD_VERTS := 64

const PINE_LEAVES := {
	"Pine_01": "Pine_cluster_01_Vibrant.tga",
	"Pine_02": "Pine_cluster_01_Vibrant.tga",
	"Pine_03": "Pine_02_Vibrant.tga",
	"Pine_04": "Pine_02_Vibrant.tga",
	"Pine_05": "Pine_02.tga",
}

## Foliage cards by mesh-name fragment, longest match first as for the meadow pack.
const ALPINE_CARDS := {
	"Bush_01_Leaves": "Alpine_Bush_01.tga",
	"Bush_01_Branches": "Branches_01.tga",
	"Bush_02": "Alpine_Bush_02.tga",
	"Bush_Flower": "Alpine_Bush_Flowers_01.tga",
	"Grass": "Alpine_Grass_01.tga",
	"GroundCover": "Alpine_GroundCover_01.tga",
	"Flowers": "Flowers_01.tga",
}

## Triplanar meshes, and what goes on top of each in summer (winter is always snow).
const ALPINE_TRIPLANAR := {
	"Rock_Cliff": "rock",
	"MountainRange": "snow",
	"Snow_Mound": "snow",
	"Ground_Mound": "snow",
	"Moss_Lumps": "moss",
}

## The meshes that stay on the atlas in summer but get a snowy top in winter.
const ALPINE_SNOWABLE := ["Rock_0", "Rock_Rough", "Rock_Small", "Pine_Stump", "Wood_Pile", "Branch_0"]


static func alpine(model_name: String, lod: int = 0, season: String = "summer") -> Node3D:
	## Instance an alpine model by name, LODs pruned and painted for the season.
	var packed := _load(ALPINE_MODELS + model_name + ".fbx")
	if packed == null:
		push_error("SyntyModel: no such alpine model: %s" % model_name)
		return null
	var node := packed.instantiate() as Node3D
	if node == null:
		return null
	_strip_lods(node, lod)
	# Some FBX (the mountain ranges) bring an empty AnimationPlayer along.
	for ap in node.find_children("*", "AnimationPlayer", true, false):
		ap.get_parent().remove_child(ap)
		ap.queue_free()
	_paint_alpine(node, model_name, season)
	return node


static func _paint_alpine(node: Node, model_name: String, season: String) -> void:
	var mi := node as MeshInstance3D
	if mi != null and mi.mesh != null:
		for surface in range(mi.mesh.get_surface_count()):
			var m: Material
			var card := _pine_card(String(mi.name), mi.mesh, surface)
			if card != "":
				m = _alpine_card(card, season == "winter")
			else:
				m = _alpine_material(String(mi.name), model_name, surface, season)
			if m != null:
				mi.set_surface_override_material(surface, m)
	for child in node.get_children():
		_paint_alpine(child, model_name, season)


static func _pine_card(mesh_name: String, mesh: Mesh, surface: int) -> String:
	## The card texture for a pine's billboard LOD, or "" for anything else.
	if not mesh_name.contains("Pine_0") or mesh.surface_get_array_len(surface) >= CARD_VERTS:
		return ""
	for key in PINE_CARDS:
		if mesh_name.contains(key):
			return PINE_CARDS[key]
	return ""


static func _alpine_material(mesh_name: String, model_name: String, surface: int,
		season: String) -> Material:
	var winter := season == "winter"
	if mesh_name.contains("Pine_0") and not mesh_name.contains("NoLeaves"):
		for key in PINE_LEAVES:
			if mesh_name.contains(key):
				return _alpine_tree(PINE_LEAVES[key], winter)
	if mesh_name.contains("Background_Trees"):
		return _alpine_card("pine04.tga" if surface == 0 else "TreePine_02.tga", winter)
	var best := ""
	for key in ALPINE_CARDS:
		if mesh_name.contains(key) and key.length() > best.length():
			best = key
	if best != "":
		return _alpine_card(ALPINE_CARDS[best])
	for key in ALPINE_TRIPLANAR:
		if mesh_name.contains(key):
			return _alpine_rock("snow" if winter else String(ALPINE_TRIPLANAR[key]))
	if winter:
		for key in ALPINE_SNOWABLE:
			if model_name.contains(key):
				return _alpine_rock("snow_atlas")
	return _alpine_atlas()


static func _alpine_tex(file: String) -> Texture2D:
	var path := ALPINE_TEX + file
	if not _cache.has(path):
		_cache[path] = load(path)
	return _cache[path]


static func _alpine_atlas() -> Material:
	var key := "alpine:atlas"
	if not _cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = _alpine_tex("PolygonNatureBiomesS2_Alpine_Texture_01.png")
		m.roughness = 0.9
		_cache[key] = m
	return _cache[key]


static func _alpine_card(file: String, winter := false) -> Material:
	## A foliage card. `winter` frosts it: the tree cards have no snow of their own, and a green
	## billboard behind a white wood is the first thing the eye finds.
	var key := "alpine:card:%s:%s" % [file, winter]
	if not _cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = _alpine_tex(file)
		if winter:
			m.albedo_color = Color(0.85, 0.9, 0.95)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.45
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.9
		_cache[key] = m
	return _cache[key]


static func _alpine_tree(leaf_file: String, winter: bool) -> Material:
	var key := "alpine:tree:%s:%s" % [leaf_file, winter]
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = load(ALPINE_MAT + "alpine_tree.gdshader")
		m.set_shader_parameter("leaf_tex", _alpine_tex(leaf_file))
		m.set_shader_parameter("trunk_tex", _alpine_tex("PolygonNatureBiomesS2_Alpine_Texture_01.png"))
		m.set_shader_parameter("snow", 0.75 if winter else 0.0)
		if winter:
			# A winter pine is darker and bluer under its snow than the pack's summer green.
			m.set_shader_parameter("leaf_tint", Color(0.62, 0.72, 0.68))
		_cache[key] = m
	return _cache[key]


static func _alpine_rock(top: String) -> Material:
	## "snow" (snow on rock), "rock" (rock all over), "moss" (moss on rock), or "snow_atlas" —
	## a small rock in winter: snow on top of its own flat palette grey.
	var key := "alpine:rock:" + top
	if not _cache.has(key):
		var m := ShaderMaterial.new()
		m.shader = load(ALPINE_MAT + "alpine_rock.gdshader")
		var side := _alpine_tex("Rock_Alpine_Light.png")
		m.set_shader_parameter("side_tex", side)
		match top:
			"snow", "snow_atlas":
				m.set_shader_parameter("top_tex", _alpine_tex("Snow_01.png"))
			"moss":
				m.set_shader_parameter("top_tex", _alpine_tex("Moss_Red_Texture_01.png"))
			_:
				m.set_shader_parameter("top_tex", side)
		if top == "snow_atlas":
			m.set_shader_parameter("tiling", 2.0)
			m.set_shader_parameter("top_from", 0.3)
		_cache[key] = m
	return _cache[key]
