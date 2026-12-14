extends Resource
class_name ItemResource

## Appended, never renumbered: these ordinals are stored in every .tres in resources/items.
enum ItemType { WEAPON, THROWABLE, CONSUMABLE, AMMO, SHIELD, ARMOR, HELMET, LEGS, KEY, QUIVER,
	REAGENT }

## Appended, never renumbered, like ItemType: saves store these as the keys of `equipped`.
enum EquipSlot {
	ANY_HAND,   ## Can go in either hand (1-handed weapons)
	RIGHT_HAND, ## Main hand only
	LEFT_HAND,  ## Offhand only (shields, offhand weapons)
	ARMOR,      ## Torso slot, not hands
	HELMET,     ## Headgear slot
	LEGS,       ## Legs slot (greaves, leggings)
	BACK        ## Slung on the back (quivers)
}

enum Handedness { ONE_HANDED, TWO_HANDED }

## Which family of weapon this SOUNDS like when it is swung — see weapon_sfx.gd for the clips.
## Appended, never renumbered, for the same reason ItemType is: the ordinals are stored in the
## .tres files under resources/items.
##
## Deliberately a field rather than something derived from the name or the model. A cleaver
## swings like an axe and a staff like a stick; no game rule anywhere else needs to know that,
## so nothing else can be asked to tell us.
enum WeaponSound { SWORD, AXE, DAGGER, HAMMER, STICK }

## Which .tres under resources/items this item was stamped from — its identity, and the only
## thing about it a save file needs to name.
##
## `resource_path` cannot do this job: every item in play is a per-character duplicate (see
## make_instance) and Resource.duplicate() hands back a copy with no path at all. An exported
## field survives duplication, so a sword knows what kind of sword it is for as long as it
## exists.
##
## Empty on a template itself, and on anything built in code rather than from a file. Such an
## item cannot be saved — see CharacterData._item_to_dict.
@export var template_path: String = ""

@export var item_name: String = "Item"
@export var item_type: int = ItemType.WEAPON
@export var equip_slot: int = EquipSlot.ANY_HAND
@export var handedness: int = Handedness.ONE_HANDED
## Defaults to SWORD so an item that never sets it still swings like a blade, which is the
## right guess for most of resources/items. The ones it is wrong for set it explicitly.
@export var weapon_sound: int = WeaponSound.SWORD

## Time units to get this into play — drawn, strapped on, slung or drunk. It prices the equip
## and use actions (Player.equip_weapon / Player.use_item), and it decides what may be
## auto-equipped on pickup: only EQUIP_QUICK things come to hand in the same motion as bending
## down for them (InventoryComponent.try_auto_equip_hand).
##
## So the tiers are not decoration — they are the whole reason a shield or a helmet can never
## be picked up and worn for free the way a sword can be snatched off the floor.
const EQUIP_QUICK := 1   ## drawn in one motion: weapons, throwables, a potion to the lips
const EQUIP_STRAP := 2   ## strapped, buckled or slung: shields, helmets, greaves, quivers, ammo
const EQUIP_DON := 3     ## body armour — not really a thing you do mid-fight

## Per-item override. 0 means "derive from item_type", which is what every existing .tres in
## resources/items relies on, so none of them had to be touched.
@export var equip_time: int = 0

## What a ruined weapon costs to use. Steep on purpose: with these a broken weapon is worse
## than bare hands for hitting — but bare hands cannot parry at all, and a broken weapon can.
## That trade is the point, and it is why dropping one is a decision rather than a formality.
const BROKEN_HIT_PENALTY := 8   ## d20 scale
const BROKEN_DAMAGE_PENALTY := 2

## What lock this opens, for a KEY. Matched against LootContainer.key_id, so a key is not a
## master key by accident: an empty id opens nothing at all.
##
## Deliberately a plain string rather than a reference to the thing it unlocks. A key is made
## before the door it fits is placed, gets carried between levels, and has to survive the chest
## it belongs to not existing yet.
@export var key_id: String = ""

## What this reagent is for, written for the player: "Alchemy — healing draughts".
##
## Deliberately a plain string rather than a reference to a recipe, for exactly the reason
## key_id is one: nothing names its recipe yet, and a reagent is foraged long before the
## bench that will use it is built. It is the item's own description of itself, so the card
## can say what the thing is FOR instead of leaving a bare "Reagent" with no stats under it.
## Empty on every non-reagent item; nothing reads it for those.
@export var reagent_use: String = ""

## Added to the wielder's attack skill on the d20 scale: +2 is ten percentage points.
@export var attack_bonus: int = 0
@export var damage_bonus: int = 0
@export var durability: int = 10
## Set when this is parried to pieces (InventoryComponent._break_item, which also prefixes the
## name with "Broken "). Not the same as `durability <= 0`, which several never-degrading item
## types would satisfy by accident; this says the thing was actually ruined in play.
@export var broken: bool = false
@export var shove_bonus: int = 0
@export var trip_bonus: int = 0
## Reach lives on the weapon, not the wielder — there is no character-level fallback for
## either of these (see Combatant.get_ranged_range).
## 0 means "cannot be shot with": only actual missile weapons set it.
@export var ranged_range: int = 0
## Every weapon can be lobbed a short way, so this defaults to a usable value rather than 0 —
## otherwise removing the old character-level throw_range would have made most weapons
## unthrowable. Purpose-built throwing weapons set it higher (the dagger reaches 7).
const DEFAULT_THROW_RANGE := 2
@export var throw_range: int = DEFAULT_THROW_RANGE

## Defense properties granted while this item is equipped
@export var is_shield: bool = false    ## Allows parrying ranged attacks
@export var parry_ranged: bool = false ## Skill/artifact that allows parrying ranged attacks
## Added to the parry skill (d20 scale) while this is held in either hand
## (Combatant.get_parry_skill).
## Only the Parry stance reads it — a dodging character gets nothing from a shield, since the
## dodge roll never consults equipment.
@export var parry_bonus: int = 0
@export var dodge_ranged: bool = false ## Skill/artifact that allows dodging ranged attacks

## Armor stats (only relevant for ARMOR type)
@export var armor_bonus: int = 0
@export var resistance_bonus: int = 0  ## percentage 0-100

## Consumable effects (only relevant for CONSUMABLE and AMMO types)
@export var heal_amount: int = 0       ## HP restored on use (CONSUMABLE)
@export var ammo_amount: int = 0       ## Ammo restored on use (AMMO); arrows inside (QUIVER)
## How many arrows a QUIVER holds. The arrows are the quiver's, not the archer's: worn, its
## count is the wearer's `ammo` (Combatant keeps the two in step), and taken off or dropped it
## carries them away with it. No quiver on the back, nothing to nock.
@export var ammo_capacity: int = 0

## --- Display model ---
## Fallback disc the glow halo uses if the generated ring is unavailable - the Polygon
## pack's own sparkle sheet, a radial gradient with nothing drawn in it.
const SOFT_SPOT_TEXTURE := "res://assets/PolygonParticles/Textures/PolygonParticles_Soft_Spot.png"
## Where in the halo's radius the ring starts to brighten, peaks, and fades out.
##
## The halo used to be a FILLED disc: brightest in the middle, fading to nothing at the rim.
## Centred on the model as it is, it therefore painted its brightest part straight OVER the
## item - which is what turned the Glowcap into a white blob and drowned the Ember Shard's
## facets, and it is why raising and lowering the gain never fixed either of them. A ring is
## what a halo actually is: light spilling AROUND a bright thing, leaving the thing itself
## alone in the middle. It costs nothing to draw one instead of a disc.
const HALO_RING_INNER := 0.46
const HALO_RING_PEAK := 0.72
const HALO_RING_OUTER := 1.0
## Resolution of the generated ring. Small, because it is only a gradient, and every item
## shares the one texture.
const HALO_RING_PX := 128
## Halo diameter, as a multiple of the model's longest measured side.
##
## The item itself is now drawn at 1/HALO_SPAN of the cell so that its spill has somewhere to
## go - see _fit in item_thumbnails. On the ground the ratio only sets how far the spill
## reaches.
const HALO_SPAN := 1.45
## How opaque the halo is per unit of model_glow_energy, and its ceiling.
##
## This governs how far the spill REACHES, not how bright it is: the albedo is normalised
## below so the halo peaks at the same luminance for every item, whatever its energy.
const HALO_ALPHA := 0.22
const HALO_ALPHA_MAX := 0.6
## The halo's PEAK LUMINANCE once its alpha has been applied - the number the thumbnail
## viewport's bloom threshold is measured against.
##
## Normalised per item rather than multiplied by one constant, because scaling a saturated
## colour is exactly what broke this. Both reagents' halos shared one gain, so the Glowcap's
## green went past 1.0 and clipped to a white core - it photographed as a white mushroom with
## no green left - while the Ember Shard's red, intrinsically dark in luminance, stayed far
## under the threshold and produced no visible spill at all. Dividing by each colour's own
## luminance puts every glow at the same brightness while preserving its hue, which is what
## makes the shard read as red light rather than as a pale lozenge.
const HALO_PEAK_LUM := 0.9
## Emission strength per unit of model_glow_energy, and its ceiling.
##
## Emission ADDs to the surface, so a colour at energy 1.0 or above lands on top of the atlas
## albedo and clips to white — the item stops being a lit thing and becomes a bright shape.
## Keeping the multiplier under 0.4 per unit lifts the surface with the glow colour while
## leaving enough headroom for the mesh's own facets and texture to read through it.
const EMISSION_PER_ENERGY := 0.34
## Lowered from 0.85. Emission ADDs straight onto an albedo the thumbnail's key and fill
## lights have already driven close to full, so a 0.85 addend clipped the Glowcap's green
## channel to 1.0 and it photographed as a white mushroom. What blooms in these cells is
## the HALO - a saturated colour like the Ember Shard's red can never cross a luminance
## threshold, since pure red is only 0.299 - so emission only has to lift the surface off
## the atlas without destroying its colour.
const EMISSION_MAX := 0.32
const LAMP_ENERGY := 0.9

@export_group("Display Model")
## Inventory icon. Leave "" to let ItemIcons guess from the item's name and type, which is
## what every existing item does; set it only to override that guess.
@export var icon_path: String = ""
## Colour to wash a DRAWN icon with. White leaves it as the artist made it.
##
## The pack's "_Clean" icons are white silhouettes, so tinting is what tells two items sharing
## one outline apart in a grid. Nothing uses it now that the armour is photographed rather than
## drawn — a photograph carries its own colour — but any item that falls back to a category
## icon can still be told apart this way.
@export var icon_tint: Color = Color(1, 1, 1)
## Fixed angle to photograph the model at for the inventory cell, in degrees. Off by default,
## and item_thumbnails then picks an angle from the model's own proportions — which is right for
## anything solid, because a sword or a bottle reads the same from either side.
##
## Armour has to be told. A cuirass is a SHELL: its front is the item and its back is an open
## hole, and nothing in the model's proportions distinguishes the two, so the heuristic is free
## to choose the hole and the piece renders as a folded sheet of metal.
@export var icon_rotation_override: bool = false
@export var icon_rotation: Vector3 = Vector3.ZERO
## When model_path is set, it drives BOTH the equipped (in-hand) and dropped
## (ground) visuals, replacing the old name/type-based lookups. Leave it "" to
## fall back to that legacy behaviour.
@export var model_path: String = ""                ## PackedScene or Mesh to show; "" = auto by name/type
@export var model_material_path: String = ""       ## atlas material for meshes shipped without one; "" = embedded
## Colour to wash the model with, multiplied over its atlas. White leaves it as the artist made it.
##
## The Synty packs draw every prop in a category from ONE atlas, so a mushroom, a potion and a
## barrel all sample the same texture page — recolouring the material file itself would repaint
## the whole pack. This tint is applied to a per-item COPY of that material instead (see
## _tinted), which is why two items can share an atlas and still differ in colour.
@export var model_tint: Color = Color(1, 1, 1)
## Colour this item glows, for a reagent that should read as lit from within.
##
## The ALPHA is the switch: 0 leaves the item unlit, anything above it lights it. The RGB is
## the light itself, so a warm ember and a cold ward are the same field.
##
## Not a bloom setting. No environment in this project enables screen glow, so emission on its
## own only makes a surface BRIGHTER — it does not spill. What makes these read as glowing is
## the pair built in _add_glow: an additive halo and a small lamp, neither of which needs bloom.
@export var model_glow: Color = Color(1, 1, 1, 0)
## How hard the glow burns. Drives the emission, the halo's opacity and the lamp's energy
## together, so one number keeps them in step.
@export var model_glow_energy: float = 2.0
@export var model_scale: float = 0.5               ## longest-dimension target size in tiles (<=0 = leave native scale)
@export var model_hand_position: Vector3 = Vector3.ZERO       ## offset in the hand socket
@export var model_hand_rotation: Vector3 = Vector3.ZERO       ## rotation in the hand socket (degrees)
## Whether a TWO_HANDED weapon is held in the two-handed ready stance (both arms posed onto
## it across the chest — see two_handed_grip.gd). Off means it hangs from the right fist and
## the arms animate normally, exactly as a one-hander does.
##
## Bows are off: the stance is built for a shaft gripped at two points along its length, and
## a bow is held by its riser with the other hand at the string, so it reads wrong.
@export var use_two_handed_grip: bool = true
## Spin about the weapon's own shaft when held in that stance, in degrees. The grip aligns a
## weapon's longest axis to the line between the hands, which fixes its angle but says nothing
## about which way it faces around that axis — that depends on how the model was authored.
## Ignored unless use_two_handed_grip is on; one-handers use model_hand_rotation instead.
@export var model_grip_roll: float = 0.0
@export var model_ground_rotation: Vector3 = Vector3(-90, 0, 0)  ## rotation when dropped on the ground (degrees)

## --- Worn on a Sidekick body ---
## How this item looks on a body made of Sidekick parts (sidekick_body.gd), which takes its
## look from what it wears instead of having one painted on. The Kenney bodies ignore all of it.
@export_group("Worn Look")
## Armour, greaves, helmets: the Sidekick parts this piece is made of, by part name
## (e.g. "SK_FANT_KNGT_03_10TORS_HU01"). Each part's slot code says where it goes — a body slot
## replaces the bare part there, an attachment slot (helmet, shoulders, knees...) is added.
@export var worn_parts: PackedStringArray = PackedStringArray()
## Body slots this piece covers without replacing — a helmet over the hair ("02HAIR").
@export var worn_hides: PackedStringArray = PackedStringArray()
## A palette to draw the parts with instead of their own set's ("T_FantasyKnights_02ColorMap.png"),
## which is how one cuirass can be leather-brown or steel. "" keeps their own.
@export var worn_palette: String = ""
## Weapons and shields: the mesh held on the body's prop bone, at native scale. Synty's weapon
## meshes are modelled to sit on that bone, so most need no nudge at all. "" falls back to
## model_path / the name lookup, sized for the body.
@export var worn_model_path: String = ""
## Nudge on the prop bone, in the bone's own space (Sidekick units: the body is 1.8 tall).
@export var worn_position: Vector3 = Vector3.ZERO
@export var worn_rotation: Vector3 = Vector3.ZERO
## Size on top of the default, for an item WITHOUT a worn model: one drawn from model_path or the
## name lookup is sized for a Kenney fist and then scaled up for the body, which overshoots for
## anything long (a bow at 1.0 is taller than the person holding it).
@export var worn_scale: float = 1.0


## What this is worth in a market, or 0 to let gold_value() work it out from the item's stats.
##
## Zero by default so that none of the .tres in resources/items had to be given a number by
## hand, and so that a change to what armour is worth reaches every piece of armour in the
## game at once. Set it only for something whose price is not a function of its stats — a
## quest item, or a famous sword.
@export var value: int = 0

## Prices per point, used when `value` is 0. Attack and damage cost the same because a point
## of either is a point of either; armour is dearer than both because nothing in this game
## lets you dodge a blow you did not see coming.
const VALUE_BASE := {
	ItemType.WEAPON: 12, ItemType.THROWABLE: 10, ItemType.CONSUMABLE: 8, ItemType.AMMO: 5,
	ItemType.SHIELD: 16, ItemType.ARMOR: 20, ItemType.HELMET: 14, ItemType.LEGS: 14,
	ItemType.KEY: 0, ItemType.QUIVER: 10, ItemType.REAGENT: 6,
}
const VALUE_PER_ATTACK := 4     ## per point on the d20 (5%), so +2 is worth one old point
const VALUE_PER_DAMAGE := 8
const VALUE_PER_ARMOUR := 12
const VALUE_PER_RESISTANCE := 1
const VALUE_PER_PARRY := 3      ## d20 points, as attack
const VALUE_PER_HEAL := 2
const VALUE_PER_ARROW := 1
## Reach is worth something, but a longbow reaches 200 squares and a shortbow 60 — priced per
## point that would make the bow worth more than the armoury.
const VALUE_PER_RANGE_TILES := 10

## What a ruined weapon fetches, as a fraction. A quarter: somebody will buy the metal.
const BROKEN_VALUE_DIVISOR := 4

## What a shop pays for something it is going to have to sell again, as a percentage of what
## it would charge. The gap between buying and selling is the whole reason looting a dungeon
## is not just free money.
const SELL_PERCENT := 40


func gold_value() -> int:
	## What a merchant asks for this.
	if value > 0:
		return value
	var total: int = VALUE_BASE.get(item_type, 10)
	total += VALUE_PER_ATTACK * attack_bonus
	total += VALUE_PER_DAMAGE * damage_bonus
	total += VALUE_PER_ARMOUR * armor_bonus
	total += VALUE_PER_RESISTANCE * resistance_bonus
	total += VALUE_PER_PARRY * parry_bonus
	total += VALUE_PER_HEAL * heal_amount
	total += VALUE_PER_ARROW * ammo_amount
	total += floori(ranged_range / float(VALUE_PER_RANGE_TILES))
	if broken:
		total = floori(total / float(BROKEN_VALUE_DIVISOR))
	return maxi(1, total)


func sell_value() -> int:
	## What a merchant pays for it.
	return maxi(1, floori(gold_value() * SELL_PERCENT / 100.0))


func make_instance() -> ItemResource:
	## Stamp a real item out of a template. Every item that enters play — starting gear, a
	## ground pickup, the contents of a chest — comes through here.
	##
	## The duplicate is what makes mutation safe: durability, the "Broken " prefix and a split
	## ammo bundle all write into the item, and without a copy per character every sword in
	## the game would break at once. That was already the rule; what is new is that the copy
	## remembers where it came from (template_path), because an item with no identity cannot
	## be written to a save file.
	var copy := duplicate() as ItemResource
	if copy.template_path == "":
		# resource_path is empty when this is itself an instance rather than a template, in
		# which case duplicate() has already carried the original's template_path across.
		copy.template_path = resource_path
	return copy


func has_model() -> bool:
	return model_path != ""


func instantiate_model() -> Node3D:
	## Build the display node for this item's model: instantiate (PackedScene) or
	## wrap (Mesh), assign the material override if set, recenter on origin and
	## normalize scale. The caller positions/rotates it (hand vs ground). Returns
	## null if model_path is unset or fails to load.
	if model_path == "" or not ResourceLoader.exists(model_path):
		return null
	var loaded: Resource = ResourceLoader.load(model_path, "", ResourceLoader.CACHE_MODE_REUSE)
	var node: Node3D = null
	if loaded is PackedScene:
		node = (loaded as PackedScene).instantiate() as Node3D
	elif loaded is Mesh:
		var mi := MeshInstance3D.new()
		mi.mesh = loaded as Mesh
		node = mi
	if node == null:
		return null

	var meshes: Array = []
	_collect_model_meshes(node, meshes)

	if model_material_path != "":
		var mat: Material = load(model_material_path)
		if mat:
			var tinted: Material = _tinted(mat)
			for m in meshes:
				(m as MeshInstance3D).material_override = tinted

	_center_and_scale_model(node, meshes)

	if is_glowing():
		_add_glow(node, meshes)
	return node


func is_glowing() -> bool:
	## True when this item should read as lit from within — see model_glow.
	return model_glow.a > 0.0


func _add_glow(node: Node3D, meshes: Array) -> void:
	## Make the item look lit rather than merely lit up.
	##
	## Three pieces, because one alone does not read at this size:
	##
	##  1. EMISSION on the item's own material, so the thing itself is not a dark silhouette
	##     sitting inside its own light.
	##  2. A HALO billboard — an additive soft spot grown from the model's own measured size,
	##     which is what the eye actually reads as "glowing". Additive, so it brightens the
	##     floor behind it instead of drawing a grey disc.
	##  3. A small OmniLight3D, so the glow lights the ground it is dropped on. This is the
	##     part that makes it read at a glance in a bag or on a dark floor.
	##
	## Deliberately no WorldEnvironment.bloom anywhere: enabling screen glow would change how
	## every fire, heal burst and firebolt in the game renders, which is not this item's call
	## to make. Halo plus lamp needs no bloom at all.
	if not is_glowing():
		return
	var glow_colour := Color(model_glow.r, model_glow.g, model_glow.b, 1.0)

	# 1. Emission. Built on a COPY, for the same reason _tinted copies: the atlas is shared.
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi == null:
			continue
		var src: Material = mi.material_override
		if src == null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
			src = mi.mesh.surface_get_material(0)
		var base := src as BaseMaterial3D
		if base == null:
			continue
		var lit := base.duplicate() as BaseMaterial3D
		lit.emission_enabled = true
		lit.emission = glow_colour
		# The atlas already carries an emissive texture page. Left on, it masks the emission
		# to whatever that page paints at these UVs — which for a gem is nothing at all, so
		# the glow would silently do zero. Clearing it makes the emission flood the surface.
		lit.emission_texture = null
		# The atlas sets emission_operator = MULTIPLY, which multiplies the emission colour by
		# the emissive texture page. Having just cleared that texture, a multiply op leaves
		# nothing behind — the surface stayed as dark as it was and the "glow" was carried
		# entirely by the halo and lamp. On the floor that looked fine, because the lamp lights
		# the ground under the item; in a catalogue photograph against a transparent
		# background there is no ground to light, so the item itself has to be bright. ADD is
		# what makes emission actually flood the surface.
		lit.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
		# ADD lands on top of the atlas albedo, so anything at 1.0 or above clips every channel
		# to white and the item becomes a bright silhouette instead of a lit object. Capped
		# below full so the glow colour still reads as a colour — the Glowcap has to look
		# green, not white — and the mesh keeps its shading.
		lit.emission_energy_multiplier = clampf(
			model_glow_energy * EMISSION_PER_ENERGY, 0.0, EMISSION_MAX)
		mi.material_override = lit

	# Measured, not guessed: halo and lamp are placed at the model's own CENTRE and sized from
	# its own bounding box, so they fit a small gem and a large mushroom alike.
	#
	# The bounds are taken in NODE-LOCAL space on purpose. A PackedScene model arrives as a
	# wrapper node whose child meshes get shifted onto its centre, but a bare Mesh IS the node,
	# so _center_and_scale_model has to move the node itself — which leaves the node's origin
	# sitting wherever the artist authored it (for the gem, its bottom tip). Reading the bounds
	# WITHOUT the node's own transform is what puts the glow on the item's middle in both cases,
	# and is also what keeps the halo the same size relative to the model either way.
	var aabb := _model_bounds_local(node, meshes)
	if aabb.size == Vector3.ZERO:
		return
	var span: float = maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z))
	var centre: Vector3 = aabb.get_center()

	# 2. Halo.
	#
	# A Sprite3D with an explicit additive material: the default sprite material blends
	# normally, which draws a grey disc over whatever is behind it instead of brightening it.
	# Additive is the whole reason this reads as light rather than as a decal.
	# The generated RING, not the filled soft-spot disc - see HALO_RING_INNER.
	var halo_tex: Texture2D = _halo_ring_texture()
	if halo_tex == null:
		halo_tex = load(SOFT_SPOT_TEXTURE)
	if halo_tex != null:
		var halo_mat := StandardMaterial3D.new()
		halo_mat.albedo_texture = halo_tex
		# NORMALISED, not merely scaled. Dividing by the colour's own luminance gives a
		# direction of unit brightness with the hue intact; multiplying that so the
		# post-alpha peak lands on HALO_PEAK_LUM makes the halo equally bright for every
		# colour. See HALO_PEAK_LUM for why a plain multiply was wrong.
		var halo_alpha: float = clampf(
			HALO_ALPHA * model_glow_energy, 0.15, HALO_ALPHA_MAX)
		var halo_lum: float = maxf(0.001,
			0.299 * glow_colour.r + 0.587 * glow_colour.g + 0.114 * glow_colour.b)
		var halo_gain: float = HALO_PEAK_LUM / (halo_lum * halo_alpha)
		halo_mat.albedo_color = Color(
			glow_colour.r * halo_gain,
			glow_colour.g * halo_gain,
			glow_colour.b * halo_gain,
			halo_alpha)
		halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		halo_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		# Stops the halo writing depth, so it cannot occlude the item sitting inside it.
		halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		# Still depth-TESTED, so a wall or a body standing in front of the item hides its halo.
		halo_mat.no_depth_test = false

		var halo := Sprite3D.new()
		halo.name = "Glow"
		halo.texture = halo_tex
		halo.material_override = halo_mat
		halo.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		halo.shaded = false
		# Sized from the model's own measured span so a small gem and a large mushroom both
		# get spill that fits them. span is in node-LOCAL units and this sprite is a child of
		# `node`, so the parent's model_scale applies to it too — which is what keeps the halo
		# proportional to the item rather than to the scale the item happens to use.
		var tex_px: float = float(maxi(halo_tex.get_width(), 1))
		halo.pixel_size = (span * HALO_SPAN) / tex_px
		halo.render_priority = 1
		# At the model's middle, not the node's origin — see the note on aabb above.
		halo.position = centre
		node.add_child(halo)

	# 3. Lamp, so the glow actually lights the floor it was dropped on — the part that reads
	# at a glance. Sits at the model's middle so the spill comes off the whole item rather
	# than off whichever end the artist happened to put the origin on.
	var lamp := OmniLight3D.new()
	lamp.name = "GlowLight"
	lamp.light_color = glow_colour
	lamp.light_energy = LAMP_ENERGY * model_glow_energy
	lamp.omni_range = span * HALO_SPAN * 1.6
	lamp.shadow_enabled = false
	lamp.position = centre
	node.add_child(lamp)


## Shared once per process: the ring is a fixed gradient, identical for every item.
static var _ring_cache: Texture2D = null


static func _halo_ring_texture() -> Texture2D:
	## Build the halo's radial ring once and hand the same texture to every item.
	##
	## A GradientTexture2D in radial fill mode: transparent at the centre, brightest at
	## HALO_RING_PEAK, gone by HALO_RING_OUTER. White, with the ALPHA carrying the shape, so
	## the halo's albedo_color tints it to whatever the item's glow colour happens to be.
	if _ring_cache != null:
		return _ring_cache

	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, HALO_RING_INNER, HALO_RING_PEAK, HALO_RING_OUTER])
	g.colors = PackedColorArray([
		Color(1, 1, 1, 0),
		Color(1, 1, 1, 0.06),
		Color(1, 1, 1, 1),
		Color(1, 1, 1, 0),
	])

	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = HALO_RING_PX
	tex.height = HALO_RING_PX
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	_ring_cache = tex
	return _ring_cache


func _model_bounds_local(node: Node3D, meshes: Array) -> AABB:
	## The model's bounding box in the space its CHILDREN live in — i.e. the space
	## halo.position is expressed in.
	##
	## Each mesh is measured relative to `node`, deliberately EXCLUDING the node's own
	## transform. That matters because a bare-Mesh model IS the node: _center_and_scale_model
	## then offsets and scales the node itself, so folding its transform in would report the
	## model already centred and hide the fact that its origin sits at the bottom tip. Measured
	## this way, the box says where the model really lies around that origin, for a wrapper
	## node and a bare mesh alike.
	var aabb := AABB()
	var first := true
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi.mesh:
			var box: AABB = _xform_within(mi, node) * mi.mesh.get_aabb()
			aabb = box if first else aabb.merge(box)
			first = false
	return aabb


func _xform_within(mi: Node3D, root: Node3D) -> Transform3D:
	## `mi`'s transform relative to `root`, excluding root's own — identity when they are the
	## same node.
	var t := Transform3D.IDENTITY
	var n: Node3D = mi
	while n != null and n != root:
		t = n.transform * t
		n = n.get_parent() as Node3D
	return t


func _tinted(mat: Material) -> Material:
	## A per-item COPY of `mat` carrying `model_tint`, or `mat` itself when there is no tint.
	##
	## The copy is the point. model_material_path names a shared atlas — the same .tres every
	## dungeon prop draws from — so writing a colour into it would repaint every item in the
	## game at once, and the change would persist in the .tres on disk. A duplicate keeps the
	## tint to the one item that asked for it.
	if model_tint == Color(1, 1, 1):
		return mat
	var copy := mat.duplicate() as BaseMaterial3D
	if copy == null:
		# Not a BaseMaterial3D (a shader material, say): nothing to tint, and inventing one
		# would lose whatever made it special. Leave it alone.
		return mat
	copy.albedo_color = copy.albedo_color * model_tint
	return copy


func _collect_model_meshes(node: Node, out: Array) -> void:
	if node is MeshInstance3D:
		out.append(node)
	for child in node.get_children():
		_collect_model_meshes(child, out)


func _center_and_scale_model(node: Node3D, meshes: Array) -> void:
	var aabb := AABB()
	var first := true
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi.mesh:
			var maabb: AABB = mi.transform * mi.mesh.get_aabb()
			aabb = maabb if first else aabb.merge(maabb)
			first = false
	if first:
		return
	var offset: Vector3 = aabb.get_center()
	for m in meshes:
		(m as MeshInstance3D).position -= offset
	if model_scale > 0.0:
		var max_dim: float = max(aabb.size.x, max(aabb.size.y, aabb.size.z))
		if max_dim > 0.001:
			var s: float = model_scale / max_dim
			node.scale = Vector3(s, s, s)


func type_name() -> String:
	## "Helmet", "Two-Handed Weapon", "Shield" — the line under an item's name on its card.
	var kind := ""
	match item_type:
		ItemType.WEAPON:
			kind = "Weapon"
		ItemType.THROWABLE:
			kind = "Throwing Weapon"
		ItemType.CONSUMABLE:
			kind = "Consumable"
		ItemType.AMMO:
			kind = "Ammunition"
		ItemType.SHIELD:
			kind = "Shield"
		ItemType.ARMOR:
			kind = "Body Armour"
		ItemType.HELMET:
			kind = "Helmet"
		ItemType.LEGS:
			kind = "Leg Armour"
		ItemType.KEY:
			kind = "Key"
		ItemType.QUIVER:
			kind = "Quiver"
		ItemType.REAGENT:
			kind = "Reagent"
	if item_type == ItemType.WEAPON and handedness == Handedness.TWO_HANDED:
		kind = "Two-Handed " + kind
	return kind


func headline_stat() -> Array:
	## The one number an item leads with, as [value, label], or [] for something that leads with
	## nothing. Weapons show damage, armour shows armour — the same split the character sheet
	## makes between what you hit with and what you are wearing.
	if item_type == ItemType.WEAPON or item_type == ItemType.THROWABLE:
		return [damage_bonus, "Damage"] if damage_bonus != 0 else [attack_bonus, "Attack"]
	if armor_bonus != 0:
		return [armor_bonus, "Armour"]
	if heal_amount > 0:
		return [heal_amount, "Healing"]
	if ammo_amount > 0:
		return [ammo_amount, "Arrows"]
	return []


func stat_lines() -> Array:
	## Everything else worth a line, as [label, text] pairs, in the order the card lists them.
	##
	## Structured rather than the one long string get_description() builds: the card needs each
	## stat on its own row with its own colour, and picking a string back apart to get there
	## would be absurd. get_description stays for the plain tooltip and for debug printing.
	var out: Array = []
	var head: Array = headline_stat()
	var skip_attack: bool = head.size() > 0 and head[1] == "Attack"
	var skip_damage: bool = head.size() > 0 and head[1] == "Damage"
	if attack_bonus != 0 and not skip_attack:
		out.append(["Attack", "%+d" % attack_bonus])
	if damage_bonus != 0 and not skip_damage:
		out.append(["Damage", "%+d" % damage_bonus])
	if parry_bonus != 0:
		out.append(["Parry", "%+d" % parry_bonus])
	if resistance_bonus != 0:
		out.append(["Resistance", "%+d%%" % resistance_bonus])
	if shove_bonus != 0:
		out.append(["Shove", "%+d" % shove_bonus])
	if trip_bonus != 0:
		out.append(["Trip", "%+d" % trip_bonus])
	if ranged_range > 0:
		out.append(["Range", "%d tiles" % ranged_range])
	# Only when it is actually a property of THIS item. Every item in the game carries a throw
	# range of 2 by default (see DEFAULT_THROW_RANGE), so listing it unconditionally printed
	# "Throw range 2 tiles" on potions, shields and breastplates alike — a default dressed up
	# as a feature, which is worse than saying nothing.
	if throw_range > DEFAULT_THROW_RANGE or item_type == ItemType.THROWABLE:
		out.append(["Throw range", "%d tiles" % throw_range])
	if is_shield or parry_ranged:
		out.append(["Parries arrows", "yes"])
	if dodge_ranged:
		out.append(["Dodges arrows", "yes"])
	if item_type == ItemType.QUIVER:
		out.append(["Holds", "%d arrows" % ammo_capacity])
	if item_type == ItemType.REAGENT and reagent_use != "":
		# A reagent has no number to lead with, so its card would otherwise be a name and a
		# colour. This is what it is for, in the item's own words.
		out.append(["Used for", reagent_use])
	if item_type == ItemType.WEAPON or item_type == ItemType.THROWABLE 			or item_type == ItemType.SHIELD:
		out.append(["Durability", "broken" if broken else str(durability)])
	return out


func get_description() -> String:
	var desc := item_name
	match item_type:
		ItemType.WEAPON:
			desc += " (Weapon)"
		ItemType.THROWABLE:
			desc += " (Throwable)"
		ItemType.CONSUMABLE:
			desc += " (Consumable)"
		ItemType.AMMO:
			desc += " (Ammo)"
		ItemType.QUIVER:
			desc += " (Quiver)"
		ItemType.SHIELD:
			desc += " (Shield)"
		ItemType.ARMOR:
			desc += " (Armor)"
		ItemType.HELMET:
			desc += " (Helmet)"

	match handedness:
		Handedness.TWO_HANDED:
			desc += " 2H"
		Handedness.ONE_HANDED:
			if item_type == ItemType.WEAPON:
				desc += " 1H"

	if attack_bonus != 0:
		desc += " ATK+" + str(attack_bonus)
	if damage_bonus != 0:
		desc += " DMG+" + str(damage_bonus)
	if parry_bonus != 0:
		desc += " Parry+" + str(parry_bonus)
	if armor_bonus != 0:
		desc += " Armor+" + str(armor_bonus)
	if resistance_bonus != 0:
		desc += " Res+" + str(resistance_bonus) + "%"
	if heal_amount > 0:
		desc += " Heal:" + str(heal_amount)
	if ammo_amount > 0:
		desc += " Ammo:" + str(ammo_amount)
	if ranged_range > 0:
		desc += " RngRange:" + str(ranged_range)
	if throw_range > 0:
		desc += " ThrowRange:" + str(throw_range)
	if item_type == ItemType.WEAPON or item_type == ItemType.THROWABLE or item_type == ItemType.SHIELD:
		desc += " Dur:" + str(durability)
	if is_shield:
		desc += " [Shield]"
	if parry_ranged:
		desc += " [ParryRanged]"
	if dodge_ranged:
		desc += " [DodgeRanged]"
	return desc


func get_equip_time() -> int:
	## See EQUIP_QUICK / EQUIP_STRAP / EQUIP_DON. An explicit equip_time on the resource wins,
	## so a cursed helmet or a quick-release buckle can break the pattern without a code change.
	if equip_time > 0:
		return equip_time
	match item_type:
		ItemType.ARMOR:
			return EQUIP_DON
		ItemType.SHIELD, ItemType.HELMET, ItemType.LEGS, ItemType.AMMO, ItemType.QUIVER:
			return EQUIP_STRAP
		_:
			return EQUIP_QUICK


func get_unequip_time() -> int:
	## Getting something off is usually quicker than getting it on: a helmet lifts away with one
	## hand, a shield's strap slips, a blade is simply dropped in the belt.
	##
	## Body armour is the exception, and it is not symmetry for its own sake — the buckles and
	## straps have to come undone in order, so shedding it costs what donning it did. That is
	## what stops armour being something you drop for free the moment it stops being convenient.
	if item_type == ItemType.ARMOR:
		return get_equip_time()
	return EQUIP_QUICK


func is_quick_to_equip() -> bool:
	return get_equip_time() <= EQUIP_QUICK


func weapon_kind() -> String:
	## "bow" | "hammer" | "axe" | "shield" | "blade" | "" (no shared model known).
	##
	## Lives here rather than on whatever happens to be drawing the item, because the floor,
	## the hand and the inventory cell all have to answer it the same way — see
	## display_model_path.
	if item_type == ItemType.SHIELD or is_shield:
		return "shield"
	if item_type != ItemType.WEAPON and item_type != ItemType.THROWABLE:
		return ""
	var n := item_name.to_lower()
	if n.find("bow") >= 0:
		return "bow"
	if n.find("hammer") >= 0:
		return "hammer"
	if n.find("axe") >= 0 or n.find("cleaver") >= 0:
		return "axe"
	# Anything else edged (sword, dagger, ...) shares the one blade model.
	return "blade"


func display_model_path() -> String:
	## The art to show for this item, wherever it is being shown: the item's own model if it
	## names one, otherwise the shared model for its kind of weapon. "" when neither applies and
	## the caller should fall back to a flat icon.
	if model_path != "":
		return model_path
	# Ammo names no model of its own ON PURPOSE. GroundItem builds a loose pile of one arrow
	# per unit for a bundle lying on the floor, and it only reaches that branch while
	# has_model() is false — setting model_path on the .tres would swap that pile for a single
	# arrow. So the single arrow is named here instead, where the inventory cell can photograph
	# it and the floor never sees it.
	if item_type == ItemType.AMMO:
		return "res://assets/PolygonDungeon/Models/SM_Arrow_01.res"
	match weapon_kind():
		"bow":
			return "res://assets/weapons/bow.fbx"
		"hammer":
			return "res://assets/PolygonDungeon/Models/SM_Wep_Hammer_Small_01.res"
		"axe":
			return "res://assets/PolygonDungeon/Models/SM_Wep_Goblin_Axe_Large_01.res"
		"shield":
			return "res://assets/weapons/Shield_1.obj"
		"blade":
			return "res://assets/models/kenney/mini-arena/weapon-sword.glb"
	return ""


func is_hand_item() -> bool:
	return item_type == ItemType.WEAPON or item_type == ItemType.THROWABLE or item_type == ItemType.SHIELD


func can_equip_in(slot: int) -> bool:
	match slot:
		EquipSlot.RIGHT_HAND:
			return is_hand_item() and equip_slot != EquipSlot.LEFT_HAND and equip_slot != EquipSlot.ARMOR
		EquipSlot.LEFT_HAND:
			return is_hand_item() and equip_slot != EquipSlot.RIGHT_HAND and equip_slot != EquipSlot.ARMOR
		EquipSlot.ARMOR:
			return item_type == ItemType.ARMOR or equip_slot == EquipSlot.ARMOR
		EquipSlot.HELMET:
			return item_type == ItemType.HELMET or equip_slot == EquipSlot.HELMET
		EquipSlot.LEGS:
			return item_type == ItemType.LEGS or equip_slot == EquipSlot.LEGS
		EquipSlot.BACK:
			return item_type == ItemType.QUIVER or equip_slot == EquipSlot.BACK
	return false
