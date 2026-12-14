extends Node3D
## The town: a clearing in a birch wood, and the hub the whole game loop turns on.
##
## A BACKDROP, not a level. The camera never moves, nothing in the 3D scene can be clicked,
## and nobody walks anywhere — the player's decisions are all buttons, and the clearing exists
## to make those buttons feel like somewhere. That is what keeps it cheap: a walkable town
## would want collision, navigation, a character controller and a camera rig, for exactly the
## same four choices.
##
## Everything is built in code from town_layout.gd rather than authored in the .tscn, because
## the roster is meant to VARY — not every service open every visit, and Phase 4's quest board
## adding its own — and a scene file cannot say "one of these three, today".
##
## The buttons float over the buildings they belong to: each service's `sign_at` is a point in
## world space, projected through the camera onto the screen. They are ordinary Buttons in a
## CanvasLayer, so they behave like buttons; only where they sit is 3D.

const ScreenPanelScript := preload("res://scripts/ui_kit.gd")
const CharacterDataScript := preload("res://scripts/character_data.gd")
const CharacterClassesScript := preload("res://scripts/character_classes.gd")
const SaveGameScript := preload("res://scripts/save_game.gd")
const ProgressionScript := preload("res://scripts/progression.gd")
const CombatantScript := preload("res://scripts/combatant.gd")
const TownLayoutScript := preload("res://scripts/town_layout.gd")
const SyntyModelScript := preload("res://scripts/synty_model.gd")
const TownAmbienceScript := preload("res://scripts/town_ambience.gd")
const PartySheetScript := preload("res://scripts/party_sheet.gd")
const ShopScript := preload("res://scripts/shop.gd")

const FARM_PREFABS := "res://assets/Synty/PolygonFarm/Prefabs/"
const DUNGEON_PREFABS := "res://assets/PolygonDungeon/Prefabs/"

const QUEST_SCENE := "res://scenes/quest_scene.tscn"
const CREATION_SCENE := "res://scenes/character_creation.tscn"
const TITLE_SCENE := "res://scenes/title_screen.tscn"
const TRAINING_SCENE := "res://scenes/training.tscn"
const SHOP_SCENE := "res://scenes/shop.tscn"
const BOARD_SCENE := "res://scenes/quest_board.tscn"
const CAMP_SCENE := "res://scenes/hire_camp.tscn"
const PARTY_SHEET_SCENE := "res://scenes/party_sheet.tscn"

var _camera: Camera3D
var _world: Node3D
var _ui: CanvasLayer
var _signs: Array = []            ## [{button, at}] — repositioned when the window resizes
var _name_tags: Array = []        ## [{label, at}] — the floating party names, same idea

## How far a name is lifted when it would land on one already placed, and how much clear air
## two names must have between them before they count as separate. See _position_name_tags.
const TAG_ROW_GAP := 2.0
const TAG_SIDE_GAP := 7.0
## Where a name may sit, in rows from over its hero's head, tried in this order. Up first
## because that is where a name belongs; then down, over the grass, which is empty. Nothing
## goes further than two rows up, because three would reach the shop signs.
const TAG_ROWS := [0, -1, 1, -2, 2, 3]
var _save_note := ""
## Flames a compound wants lit, as [{root, at}] with `at` local to `root`. Collected while the
## buildings go up and handed to TownAmbience once they are in the tree and have a transform.
var _fires_local: Array = []
var _smoke_local: Array = []      ## the same, for chimney smoke


## GameState, read live rather than through the autoload's global name. See
## game_state_ref.gd for why.
const GameStateRef := preload("res://scripts/game_state_ref.gd")
var GameState: Node:
	get:
		return GameStateRef.live()


func _ready() -> void:
	# Summer's Play button launches the scene that is OPEN IN THE EDITOR, not
	# application/run/main_scene (see viewer_play_mode.enter_play_mode, which only falls
	# back to the main scene when no scene is open). Godot's F5 always runs bootstrap, so
	# this never came up there -- but pressing Play on town.tscn skips bootstrap, the title
	# screen and Continue, and the party arrives empty. Restoring from the save here makes
	# the town playable whichever way it is entered.
	#
	# Only ever fires with NO party: bootstrap, Continue and character creation all arrive
	# with one already in memory, so this cannot overwrite a live party.
	_restore_party_if_empty()
	# Arriving in town IS the checkpoint — see SaveGame for why this is the only place the game
	# writes. Done first so that a failed save is on screen from the first frame.
	_autosave()
	_build_world()
	_build_clearing()
	_build_services()
	_build_dressing()
	_build_party_models()
	_build_ambience()
	_build_ui()
	get_viewport().size_changed.connect(_position_signs)


# --- The place -------------------------------------------------------------

func _build_world() -> void:
	var env := WorldEnvironment.new()
	env.name = "Weather"
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = TownLayoutScript.SKY_TOP
	sky_mat.sky_horizon_color = TownLayoutScript.SKY_HORIZON
	sky_mat.ground_bottom_color = TownLayoutScript.GROUND_COLOUR
	sky_mat.ground_horizon_color = TownLayoutScript.SKY_HORIZON
	sky.sky_material = sky_mat
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_sky_contribution = 0.85
	# Depth fog, gently: it is what puts air between the clearing and the wood behind it, and
	# air is what makes the far trees read as distance rather than as clutter.
	e.fog_enabled = true
	e.fog_light_color = TownLayoutScript.FOG_COLOUR
	# 0.008 put a third of a white veil over the middle of the clearing; this is thin enough
	# to only show up on the far tree line, which is all it was ever for.
	e.fog_density = 0.0015
	e.fog_sky_affect = 0.0
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = TownLayoutScript.SUN_ROTATION
	sun.light_color = TownLayoutScript.SUN_COLOUR
	sun.light_energy = TownLayoutScript.SUN_ENERGY
	sun.shadow_enabled = true
	# A fixed camera sees a fixed depth range, so the shadow distance is pulled in tight and
	# spends its resolution where the buildings actually are. Everything that matters — the
	# village and the near tree line — is inside 45 m; the wood behind it does not cast at all
	# (see _disable_shadow_casting).
	sun.directional_shadow_max_distance = 48.0
	add_child(sun)

	_camera = Camera3D.new()
	_camera.name = "View"
	_camera.position = TownLayoutScript.CAMERA_POSITION
	_camera.fov = TownLayoutScript.CAMERA_FOV
	add_child(_camera)
	_camera.look_at(TownLayoutScript.CAMERA_TARGET, Vector3.UP)
	# Claim the viewport explicitly. Godot promotes the first camera in a viewport to current
	# on its own, which is why this worked under plain Godot. Summer's embedded runtime
	# arrives with a camera of its own already current, so being first is not enough: the
	# town rendered onto a bare clear colour with only its 2D UI visible.
	_camera.make_current()

	_world = Node3D.new()
	_world.name = "Clearing"
	add_child(_world)

	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var plane := PlaneMesh.new()
	plane.size = Vector2(TownLayoutScript.GROUND_SIZE, TownLayoutScript.GROUND_SIZE)
	ground.mesh = plane
	var soil := StandardMaterial3D.new()
	soil.albedo_color = TownLayoutScript.GROUND_TINT
	soil.roughness = 0.95
	soil.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	ground.material_override = soil
	_world.add_child(ground)


func _build_clearing() -> void:
	## The wood, and the floor of the clearing. Scattered from a FIXED seed: a town that
	## reshuffled its trees on every visit would be unsettling in a way nobody could name.
	var rng := RandomNumberGenerator.new()
	rng.seed = TownLayoutScript.FOREST_SEED

	var big: AABB = TownLayoutScript.KEEP_CLEAR_BIG
	var small: AABB = TownLayoutScript.KEEP_CLEAR_SMALL
	# Where the buildings and props stand, so nothing is planted through them. Read from the
	# layout rather than from the scene, because the wood is grown before they are placed.
	var taken := _occupied_spots()

	for band in TownLayoutScript.FOREST_BANDS:
		_scatter(rng, band["models"], band["count"], band["radius"], band["scale"], big,
			taken, band["lod"], float(band.get("max_z", 1000.0)))
	_scatter(rng, TownLayoutScript.BUSH_MODELS, TownLayoutScript.BUSH_COUNT,
		TownLayoutScript.BUSH_RADIUS, Vector2(0.8, 1.4), big, taken)
	_scatter(rng, TownLayoutScript.ROCK_MODELS, TownLayoutScript.ROCK_COUNT,
		TownLayoutScript.ROCK_RADIUS, Vector2(0.7, 1.6), big, taken)
	_scatter(rng, TownLayoutScript.GRASS_MODELS, TownLayoutScript.GRASS_COUNT,
		TownLayoutScript.GRASS_RADIUS, Vector2(0.7, 1.5), small, taken)
	_scatter(rng, TownLayoutScript.FLOWER_MODELS, TownLayoutScript.FLOWER_COUNT,
		TownLayoutScript.FLOWER_RADIUS, Vector2(0.8, 1.3), small, taken)
	_scatter(rng, TownLayoutScript.COVER_MODELS, TownLayoutScript.COVER_COUNT,
		TownLayoutScript.COVER_RADIUS, Vector2(0.9, 1.6), small, taken)
	_scatter(rng, [TownLayoutScript.HILL_MODEL], TownLayoutScript.HILL_COUNT,
		TownLayoutScript.HILL_RADIUS, TownLayoutScript.HILL_SCALE, big, taken, 0)


func _occupied_spots() -> Array:
	## Every placed object and how much room it needs around it, as [{at, radius}].
	##
	## This is what stopped a birch growing through the windmill: the mill's sails sweep ten
	## metres and a scatter that only avoids a box around the village had no reason to leave
	## them alone.
	var spots: Array = []
	for group in [TownLayoutScript.SERVICES, TownLayoutScript.SCENERY, TownLayoutScript.TOWNSFOLK,
			TownLayoutScript.PARTY_STAND]:
		for entry in group:
			spots.append({
				"at": entry["position"],
				"radius": float(entry.get("clear", TownLayoutScript.DEFAULT_CLEARANCE)),
			})
	return spots


func _scatter(rng: RandomNumberGenerator, models: Array, count: int, radius: Vector2,
		scale_range: Vector2, keep_clear: AABB, taken: Array, lod: int = 0,
		max_z: float = 1000.0) -> void:
	for i in range(count):
		var model_name: String = models[rng.randi() % models.size()]
		# Rejection sampling: a bush standing in a shopfront is worse than a slightly thinner
		# scatter, and at these counts the rejections cost nothing.
		var at := Vector3.ZERO
		var placed := false
		for attempt in range(16):
			var angle := rng.randf() * TAU
			var distance := rng.randf_range(radius.x, radius.y)
			at = Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
			if at.z > max_z:
				continue   # behind the camera; see FOREST_BANDS
			if keep_clear.has_point(at) or _too_close(at, taken):
				continue
			placed = true
			break
		if not placed:
			continue
		var node := SyntyModelScript.meadow(model_name, lod)
		if node == null:
			continue
		if lod > 0:
			# The distant bands are lit but cast nothing. Every tree in the shadow range is
			# drawn a second time into the shadow map, and a wood eighty metres back throws
			# its shadows onto ground the camera cannot see.
			_disable_shadow_casting(node)
		node.position = at
		node.rotation_degrees = Vector3(0.0, rng.randf() * 360.0, 0.0)
		node.scale = Vector3.ONE * rng.randf_range(scale_range.x, scale_range.y)
		_world.add_child(node)


func _disable_shadow_casting(node: Node) -> void:
	var mesh_node := node as MeshInstance3D
	if mesh_node != null:
		mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_disable_shadow_casting(child)


func _too_close(at: Vector3, taken: Array) -> bool:
	for spot in taken:
		var gap: Vector3 = at - spot["at"]
		# Horizontal distance only: everything here stands on the same flat ground.
		if Vector2(gap.x, gap.z).length() < float(spot["radius"]):
			return true
	return false


# --- The buildings ---------------------------------------------------------

func _build_services() -> void:
	for entry in TownLayoutScript.SERVICES:
		var node := _place(entry)
		if node != null:
			node.name = "Service_" + String(entry["id"])


func _build_dressing() -> void:
	for entry in TownLayoutScript.SCENERY:
		_place(entry)
	for run in TownLayoutScript.FENCES:
		_build_fence(run[0], run[1])
	for folk in TownLayoutScript.TOWNSFOLK:
		_place_townsfolk(folk)


func _place(entry: Dictionary, parent: Node3D = null) -> Node3D:
	var model_name: String = entry["model"]
	var node := _instance(model_name)
	if node == null:
		push_warning("Town: could not place %s" % model_name)
		return null
	node.position = entry["position"]
	var r = entry.get("rotation", 0.0)
	node.rotation_degrees = r if r is Vector3 else Vector3(0.0, float(r), 0.0)
	var s = entry.get("scale", 1.0)
	node.scale = s if s is Vector3 else Vector3.ONE * float(s)
	(parent if parent != null else _world).add_child(node)
	return node


func _instance(model_name: String) -> Node3D:
	if model_name.begins_with("compound:"):
		return _build_compound(model_name.trim_prefix("compound:"))
	if model_name.begins_with("res://"):
		# A bare mesh — the armour pieces cut by tools/build_synty_armor.gd, which carry their
		# own material.
		var mesh := load(model_name) as Mesh
		if mesh == null:
			return null
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		return mi
	if model_name.begins_with("farm:") or model_name.begins_with("dungeon:"):
		# Both of these came as Godot packages with their materials already on them, so they
		# need none of the LOD-pruning and painting that the raw meadow FBX do.
		var path := DUNGEON_PREFABS + model_name.trim_prefix("dungeon:") + ".tscn"
		if model_name.begins_with("farm:"):
			path = FARM_PREFABS + _farm_path(model_name.trim_prefix("farm:"))
		var packed := load(path) as PackedScene
		return packed.instantiate() as Node3D if packed != null else null
	return SyntyModelScript.meadow(model_name)


func _build_compound(compound: String) -> Node3D:
	## A building made of several models, laid out in its own local space so the whole thing
	## stands, turns and is cleared around as one entry in SERVICES.
	var root := Node3D.new()
	var spec: Dictionary = TownLayoutScript.COMPOUNDS.get(compound, {})
	if spec.is_empty():
		push_warning("Town: no such compound %s" % compound)
		return root
	for part in spec["parts"]:
		_place(part, root)
	if spec.get("palisade", false):
		_build_palisade(root)
	# Each fire or smoke entry is a bare local position, or {at, tint[, light]} to colour it.
	for entry in spec.get("fires", []):
		_fires_local.append(_effect(root, entry))
	for entry in spec.get("smoke", []):
		_smoke_local.append(_effect(root, entry))
	return root


func _effect(root: Node3D, entry) -> Dictionary:
	var effect: Dictionary = entry.duplicate() if entry is Dictionary else {"at": entry}
	effect["root"] = root
	return effect


func _build_palisade(root: Node3D) -> void:
	## Stakes along TownLayout.PALISADE, one every PALISADE_SPACING, each picked, sunk and
	## leaned from a fixed seed so the wall comes out the same on every visit.
	var rng := RandomNumberGenerator.new()
	rng.seed = TownLayoutScript.PALISADE_SEED
	var line: Array = TownLayoutScript.PALISADE
	var stakes: Array = TownLayoutScript.PALISADE_STAKES
	for i in range(line.size() - 1):
		var from: Vector3 = line[i]
		var run: Vector3 = line[i + 1] - from
		var count := int(floor(run.length() / TownLayoutScript.PALISADE_SPACING))
		for j in range(count):
			var stake: Dictionary = stakes[rng.randi() % stakes.size()]
			var node := _instance(String(stake["model"]))
			if node == null:
				return
			node.position = from + run.normalized() * (TownLayoutScript.PALISADE_SPACING * j)
			node.position.y = float(stake["y"]) + rng.randf_range(-0.15, 0.15)
			node.rotation_degrees = Vector3(rng.randf_range(-4.0, 4.0), rng.randf_range(0.0, 360.0),
				rng.randf_range(-4.0, 4.0))
			root.add_child(node)


func _farm_path(prefab: String) -> String:
	## The farm pack files its prefabs by category, so the category is derived from the name
	## rather than written into every layout entry.
	var folder := "Props"
	if prefab.begins_with("SM_Bld_"):
		folder = "Buildings"
	elif prefab.begins_with("SM_Env_"):
		folder = "Environments"
	elif prefab.begins_with("SM_Chr_"):
		folder = "Characters"
	return "%s/%s.tscn" % [folder, prefab]


func _build_fence(from: Vector3, to: Vector3) -> void:
	var run := to - from
	var span := TownLayoutScript.FENCE_SPAN
	var panels := int(floor(run.length() / span))
	var heading := rad_to_deg(atan2(run.x, run.z)) - 90.0
	for i in range(panels):
		var node := SyntyModelScript.meadow(TownLayoutScript.FENCE_MODEL)
		if node == null:
			return
		node.position = from + run.normalized() * (span * i)
		node.rotation_degrees = Vector3(0.0, heading, 0.0)
		_world.add_child(node)


func _place_townsfolk(folk: Dictionary) -> void:
	var packed := load(String(folk["model"])) as PackedScene
	if packed == null:
		return
	var node := packed.instantiate() as Node3D
	# Dressed before the tree: a Sidekick body builds itself from these in its own _ready.
	var props: Dictionary = folk.get("props", {})
	for prop in props:
		node.set(prop, props[prop])
	node.position = folk["position"]
	node.rotation_degrees = Vector3(0.0, float(folk.get("rotation", 0.0)), 0.0)
	node.scale = Vector3.ONE * TownLayoutScript.TOWNSFOLK_SCALE
	_world.add_child(node)
	# Rigged with the idle the combat scene plays, so a townsperson breathes instead of
	# standing there like a shop dummy.
	var anim := _find_anim_player(node)
	if anim != null and anim.has_animation("idle"):
		anim.play("idle")


func _build_party_models() -> void:
	## Stand the actual party in the clearing, one body per member.
	##
	## Models only — no Combatant, no inventory, no collision. A town body is a PICTURE of a
	## character, and everything a Combatant brings (derived stats, equipment sockets, turn
	## order) would be machinery in aid of a picture. What it does share with the dungeon is
	## where the picture comes from: the class body and model props off the member's own
	## CharacterData, so the archer standing here has the quiver the archer downstairs has.
	##
	## Their GEAR is not shown. The sockets that put a sword in a hand are built by Combatant
	## off the model's skeleton, and lifting that out for a town that only needs a silhouette
	## is a job for the day somebody asks to see their armour from the outside.
	if not GameState.has_party():
		return
	for i in range(GameState.party.size()):
		if i >= TownLayoutScript.PARTY_STAND.size():
			# More party than marks. Not a crash and not silent: PARTY_MAX and the mark list
			# are two numbers that have to agree, and this is where they would stop agreeing.
			push_warning("Town: no mark to stand party member %d on" % i)
			break
		_place_party_member(GameState.party[i], TownLayoutScript.PARTY_STAND[i])


func _place_party_member(member, mark: Dictionary) -> void:
	var packed := load(member.model_scene_path()) as PackedScene
	if packed == null:
		push_warning("Town: %s has no body to stand in" % member.character_name)
		return
	var node := packed.instantiate() as Node3D
	# Before the tree, like everywhere else these models are built: CharacterSkin reads its
	# props in its own _ready, and an archer whose quiver is switched on afterwards never gets
	# one built. Same rule as QuestScene._spawn_member.
	for prop in member.model_props():
		node.set(prop, member.model_props()[prop])
	node.position = mark["position"]
	node.rotation_degrees = Vector3(0.0, float(mark.get("rotation", 180.0)), 0.0)
	node.scale = Vector3.ONE * TownLayoutScript.TOWNSFOLK_SCALE
	_world.add_child(node)
	# A body that dresses from its gear stands here in the gear: the soldier in his leather, a
	# hireling in whatever was handed over at the camp.
	if node.has_method("wear_items"):
		node.wear_items(member.worn_items())

	var anim := _find_anim_player(node)
	if anim != null and anim.has_animation("idle"):
		anim.play("idle")



func _find_anim_player(node: Node) -> AnimationPlayer:
	var player := node as AnimationPlayer
	if player != null:
		return player
	for child in node.get_children():
		var found := _find_anim_player(child)
		if found != null:
			return found
	return null


func _build_ambience() -> void:
	var ambience := TownAmbienceScript.new()
	ambience.name = "Ambience"
	add_child(ambience)
	ambience.setup(_world)
	# The magician's chimney, then the fire in the middle of the clearing. (The witch's
	# chimney is part of her compound, below, so it moves when the hut does.)
	ambience.add_chimney_smoke(Vector3(12.0, 4.4, -9.0), 9)
	ambience.add_campfire(Vector3(3.0, 0.0, 11.0))
	# The mercenaries' fire. Its stones and cook tripod are laid out with the rest of the
	# scenery; this is the flame in them, so the camp reads as occupied from across the
	# clearing rather than as an empty tent.
	ambience.add_campfire(TownLayoutScript.MERC_FIRE)
	for smoke in _smoke_local:
		var at: Vector3 = (smoke["root"] as Node3D).to_global(smoke["at"])
		if smoke.has("tint"):
			ambience.add_chimney_smoke(at, 14, smoke["tint"])
		else:
			ambience.add_chimney_smoke(at)
	# The compounds' fires — the fort's braziers, the forge. add_campfire lifts its flame a quarter metre off `at`, which is
	# right for a fire on the ground and wrong for one in a bowl, so it is taken back off here.
	for fire in _fires_local:
		var at: Vector3 = (fire["root"] as Node3D).to_global(fire["at"]) - Vector3(0, 0.25, 0)
		if fire.has("tint"):
			ambience.add_campfire(at, fire["tint"], fire["light"])
		else:
			ambience.add_campfire(at)
	ambience.add_falling_leaves(Vector3(0.0, 9.0, -2.0), Vector3(26.0, 4.0, 18.0))
	ambience.add_butterflies(Vector3(0.0, 0.0, 2.0), 14.0)


# --- The buttons -----------------------------------------------------------

func _build_ui() -> void:
	if _ui != null:
		_ui.queue_free()
	_signs.clear()
	_name_tags.clear()
	_ui = CanvasLayer.new()
	_ui.name = "TownUI"
	add_child(_ui)

	_build_party_panel()
	_build_service_signs()
	_build_name_tags()
	_build_party_toolbar()
	_build_system_buttons()
	_position_signs()


func _build_party_panel() -> void:
	var panel := VBoxContainer.new()
	panel.name = "PartyPanel"
	panel.position = Vector2(24, 20)
	panel.add_theme_constant_override("separation", 4)
	_ui.add_child(panel)

	_label(panel, "Riverwatch", ScreenPanelScript.TITLE_SIZE, ScreenPanelScript.TITLE)
	if not GameState.has_party():
		_label(panel, "Nobody here yet.", ScreenPanelScript.HEADING_SIZE, ScreenPanelScript.HEADING)
		var make := Button.new()
		ScreenPanelScript.style_button(make)
		make.text = "Create a character"
		make.pressed.connect(_on_create)
		panel.add_child(make)
		return

	var purse := "%d gold" % GameState.gold
	if _save_note != "":
		purse += "      " + _save_note
	_label(panel, purse, ScreenPanelScript.HEADING_SIZE, ScreenPanelScript.HEADING)
	for member in GameState.party:
		_label(panel, "%s the %s — level %d, %d xp to spend, %s" % [
			member.character_name,
			CharacterClassesScript.display_name(member.class_id),
			member.level,
			member.xp,
			_condition(member),
		], ScreenPanelScript.BODY_SIZE, ScreenPanelScript.BODY)


func _build_service_signs() -> void:
	for entry in TownLayoutScript.SERVICES:
		var button := Button.new()
		ScreenPanelScript.style_button(button)
		button.text = _service_text(entry)
		button.tooltip_text = String(entry.get("note", ""))
		button.pressed.connect(_on_service.bind(entry))
		button.disabled = not _service_enabled(entry)
		_ui.add_child(button)
		_signs.append({"button": button, "at": entry["sign_at"]})


func _build_name_tags() -> void:
	## A floating name over each party member.
	##
	## Screen-space Labels projected through the camera, NOT Label3D in the world. They were
	## Label3D first, and a world-space label cannot be kept from colliding with the one beside
	## it: the heroes stand less than three metres apart, the names are as long as the names
	## happen to be — "Tobin the Quiet" is a perfectly ordinary hireling — and a fixed-size 3D
	## label keeps its pixel size while the gap between two heroes shrinks with the window. In
	## screen space the collision is measurable, so it can be resolved. See _position_name_tags.
	if not GameState.has_party():
		return
	for i in range(GameState.party.size()):
		if i >= TownLayoutScript.PARTY_STAND.size():
			break
		var mark: Dictionary = TownLayoutScript.PARTY_STAND[i]
		var tag := _label(_ui, GameState.party[i].character_name,
			TownLayoutScript.PARTY_LABEL_SIZE, ScreenPanelScript.TITLE)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_name_tags.append({
			"label": tag,
			"at": mark["position"] + Vector3(0.0, TownLayoutScript.PARTY_LABEL_Y, 0.0),
		})


func _position_signs() -> void:
	## Put each button where its building is on screen, then fit the party's names around them.
	##
	## Projected in code rather than parented to a Node3D because the camera never moves: one
	## projection when the town is built is enough, and the only thing that can invalidate it
	## is the window being resized.
	##
	## ORDER MATTERS. The buildings go first and keep their places — a sign that wandered off
	## its roof would stop naming anything. The NAMES move, because a name belongs to a person
	## who is standing right there and a few pixels up still points at them.
	if _camera == null:
		return
	# The Summer editor re-parents the scene when Play restarts and then resizes the
	# viewport, which reaches here through the size_changed connection while this node is
	# briefly out of the tree. get_viewport() is null for that moment, and the unguarded
	# call threw on every restart, taking the rest of the frame's layout with it.
	var tree_viewport := get_viewport()
	if tree_viewport == null:
		return
	var viewport := tree_viewport.get_visible_rect().size
	var taken: Array = []
	for sign_entry in _signs:
		var button: Button = sign_entry["button"]
		if not is_instance_valid(button):
			continue
		var screen_pos := _camera.unproject_position(sign_entry["at"])
		var size := button.get_minimum_size()
		button.size = size
		# Centred on the point, and kept inside the window, so a building near the edge cannot
		# push its own label off the screen.
		button.position = Vector2(
			clampf(screen_pos.x - size.x * 0.5, 8.0, maxf(8.0, viewport.x - size.x - 8.0)),
			clampf(screen_pos.y - size.y * 0.5, 8.0, maxf(8.0, viewport.y - size.y - 8.0)))
		taken.append(Rect2(button.position, size))
	_position_name_tags(viewport, taken)


func _position_name_tags(viewport: Vector2, taken: Array) -> void:
	## Put each name over its hero, moving any that would land on something already placed.
	##
	## Left to right, so "the one before" always means the one to the left. Each name tries a
	## short list of offsets and takes the first that hits NOTHING — not another name, and not
	## a shop sign, which is why the signs are placed first and passed in.
	##
	## The offsets go up one row, then DOWN one, then further out alternately. Lifting only
	## upwards was the first attempt and it walks a name straight into the row of shop signs
	## above the party: it ran out of tries still overlapping "General Store" and left it
	## there. Below the hero is open grass, so down is the better second choice.
	var ordered: Array = _name_tags.duplicate()
	ordered.sort_custom(func(a, b):
		return _camera.unproject_position(a["at"]).x < _camera.unproject_position(b["at"]).x)

	var placed: Array = taken.duplicate()
	for entry in ordered:
		var label: Label = entry["label"]
		if not is_instance_valid(label):
			continue
		var size := label.get_minimum_size()
		label.size = size
		var at := _camera.unproject_position(entry["at"])
		var home := Vector2(
			clampf(at.x - size.x * 0.5, 4.0, maxf(4.0, viewport.x - size.x - 4.0)),
			at.y - size.y)
		var step := size.y + TAG_ROW_GAP

		var chosen := home
		for row in TAG_ROWS:
			var candidate := Rect2(home + Vector2(0.0, step * row), size)
			if not _tag_collides(candidate, placed):
				chosen = candidate.position
				break
		label.position = chosen
		placed.append(Rect2(chosen, size))


func _tag_collides(rect: Rect2, placed: Array) -> bool:
	# Grown sideways before the test: two names that merely touch are still two names read as
	# one, so they are kept a clear gap apart rather than merely not overlapping.
	var padded := rect.grow_individual(TAG_SIDE_GAP, 0.0, TAG_SIDE_GAP, 0.0)
	for other in placed:
		if padded.intersects(other):
			return true
	return false


func _build_party_toolbar() -> void:
	## Gear, Sheet and Spells, bottom left — the town's answer to the quest screen's toolbar,
	## and deliberately the same three words in the same order, because they open the same
	## three things about the same characters.
	##
	## Opposite corner from the system buttons: those are about the GAME (board, menu, quit)
	## and these are about the PARTY, and a player should not have to read a label to tell a
	## "look at my sword" button from a "quit" button.
	if not GameState.has_party():
		return
	var row := HBoxContainer.new()
	row.name = "PartyToolbar"
	row.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	row.position = Vector2(24, -24)
	row.add_theme_constant_override("separation", 6)
	_ui.add_child(row)

	for tab in PartySheetScript.TABS:
		var button := Button.new()
		ScreenPanelScript.style_button(button)
		button.text = String(tab["label"])
		button.pressed.connect(_on_party_sheet.bind(String(tab["id"])))
		row.add_child(button)


func _on_party_sheet(tab: String) -> void:
	# Which page to open on travels on the screen's own script rather than through GameState:
	# it is a property of this trip to that screen, not of the game, and nothing else in the
	# project should be able to read or write it. See PartySheet.opening_tab.
	PartySheetScript.opening_tab = tab
	get_tree().change_scene_to_file(PARTY_SHEET_SCENE)


func _build_system_buttons() -> void:
	var column := VBoxContainer.new()
	column.name = "SystemButtons"
	column.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	column.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	column.grow_vertical = Control.GROW_DIRECTION_BEGIN
	column.position = Vector2(-24, -24)
	column.add_theme_constant_override("separation", 6)
	_ui.add_child(column)

	var board := Button.new()
	ScreenPanelScript.style_button(board)
	board.text = "Quest Board"
	board.pressed.connect(_on_quest_board)
	column.add_child(board)

	var menu := Button.new()
	ScreenPanelScript.style_button(menu)
	menu.text = "Main Menu"
	menu.pressed.connect(_on_title)
	column.add_child(menu)

	var quit := Button.new()
	ScreenPanelScript.style_button(quit)
	quit.text = "Quit"
	quit.pressed.connect(func(): get_tree().quit())
	column.add_child(quit)


func _label(parent: Node, text: String, font_size: int, colour: Color) -> Label:
	var item := Label.new()
	item.text = text
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", colour)
	# An outline, because this text sits over a bright 3D scene rather than on a dark panel.
	item.add_theme_constant_override("outline_size", 6)
	item.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	parent.add_child(item)
	return item


# --- What the buttons do ---------------------------------------------------

func _service_text(entry: Dictionary) -> String:
	var label: String = entry["label"]
	if String(entry.get("action", "")) == "rest" and _anyone_hurt():
		return "%s — %d gold" % [label, _rest_price()]
	if String(entry.get("action", "")) == "hire" and GameState.has_party():
		# How many are following you, on the sign, because that is the number the camp is
		# there to change and the one thing a player wants to know before walking over.
		return "%s — %d/%d" % [label, GameState.party.size(), GameState.PARTY_MAX]
	return label


func _service_enabled(entry: Dictionary) -> bool:
	if not GameState.has_party():
		return false
	if String(entry.get("action", "")) == "rest":
		return _anyone_hurt() and GameState.gold >= _rest_price()
	return true


func _on_service(entry: Dictionary) -> void:
	match String(entry.get("action", "")):
		"shop":
			# Which stall was clicked, so the armourer shows armour and the weapon shop does
			# not. The service's own id is the key into Shop.SHOPS — one name, not two lists
			# that have to be kept in step.
			ShopScript.opening_shop = String(entry.get("id", ""))
			get_tree().change_scene_to_file(SHOP_SCENE)
		"training":
			get_tree().change_scene_to_file(TRAINING_SCENE)
		"hire":
			get_tree().change_scene_to_file(CAMP_SCENE)
		"adventure":
			# Out through the gate means into a particular dungeon, so the gate is the notice
			# board: pick one of the jobs pinned up and that is where the party goes.
			get_tree().change_scene_to_file(BOARD_SCENE)
		"rest":
			_on_rest()
		_:
			ScreenPanelScript.toast(_toast_host(), "%s is not open yet." % entry["label"])


func _on_rest() -> void:
	var price := _rest_price()
	if not GameState.spend_gold(price):
		ScreenPanelScript.toast(_toast_host(), "A bed costs %d gold and the party has %d."
			% [price, GameState.gold])
		return
	GameState.rest_party()
	_autosave()
	_build_ui()
	ScreenPanelScript.toast(_toast_host(), "Rested. Arrows are not included — buy those.")


func _on_quest_board() -> void:
	if not GameState.has_party():
		ScreenPanelScript.toast(_toast_host(), "There is nobody here to take a job.")
		return
	get_tree().change_scene_to_file(BOARD_SCENE)


func _on_create() -> void:
	get_tree().change_scene_to_file(CREATION_SCENE)


func _on_title() -> void:
	get_tree().change_scene_to_file(TITLE_SCENE)


func _toast_host() -> Control:
	## UiKit.toast hangs its message on a Control, and this scene's root is 3D.
	var host := Control.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(host)
	return host


# --- Party state -----------------------------------------------------------

func _restore_party_if_empty() -> void:
	## Put the saved party back when the town is the FIRST scene of the run.
	##
	## Summer's Play button boots whatever scene is open in the editor. Pressing it with a
	## service scene showing, or with town.tscn open, skips bootstrap entirely -- and
	## bootstrap, the title screen's Continue and character creation are the only three
	## places that ever load the save. Without this, playing town directly gives the
	## clearing with nobody in it, which reads as a lost save rather than as an
	## unusual way in.
	##
	## Deliberately narrow: it fires ONLY when there is no party in memory, so arriving
	## the normal way can never have it overwrite the party the player is carrying.
	if GameState == null or GameState.has_party():
		return
	if SaveGameScript.load_into_state():
		_save_note = "Loaded your saved party."


func _autosave() -> void:
	var state := GameState
	if state == null or not state.has_party():
		return
	if SaveGameScript.save():
		_save_note = "Saved."
	else:
		_save_note = "COULD NOT SAVE — see the console. Your progress is not on disk."


func _condition(member) -> String:
	if member.hp == CharacterDataScript.VITALS_FULL:
		return "unhurt"
	return "wounded (%d hp)" % member.hp


func _anyone_hurt() -> bool:
	for member in GameState.party:
		if member.hp != CharacterDataScript.VITALS_FULL:
			return true
	return false


func _rest_price() -> int:
	var missing := 0
	for member in GameState.party:
		if member.hp != CharacterDataScript.VITALS_FULL:
			missing += maxi(0, _max_hp_of(member) - member.hp)
	return maxi(1, missing * ProgressionScript.REST_GOLD_PER_HP)


func _max_hp_of(member) -> int:
	return CombatantScript.hp_for_stamina(int(member.stats.stamina))
