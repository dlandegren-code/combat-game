extends Resource
class_name QuestDef
## One quest, described before anybody goes on it.
##
## A quest is a SEED and a TIER. Everything else — what it is called, where it claims to be,
## how many enemies are down there, what it pays — is DERIVED from those two numbers, so the
## only thing that has to be stored, shown on a board, saved, or handed to a generator is a
## pair of integers. Two quests with the same seed and tier are the same quest, on this
## machine and on anybody else's, today and after a rebalance of the tables below.
##
## That is the property Phase 4's verification is written against: "the same seed reproduces
## the same quest". It is also what makes a quest board cheap — the board stores its own seed
## and re-derives its offers, rather than keeping five resources alive between screens.
##
## WHAT IS AND IS NOT HOOKED UP YET
## `reward_gold` and `reward_xp` are paid by QuestScene when a quest is cleared. The seed, the
## tier, `theme` and `enemy_budget` build the dungeon: DungeonGenerator lays out the rooms from
## the seed, sizes the place from the tier, and spends the budget on the theme's enemies
## (EnemyRoster). `loot_budget` is still derived but not spent, and the theme does not yet
## reach the tile set — the loot tables and themed dressing are the pieces still to come.

## The hardest quest the board will ever put up. Tiers are meant to be few and to mean
## something: five steps between "a job for a beginner" and "this will probably kill you"
## leaves each one a recognisable change, where fifteen would leave the player unable to tell
## tier 7 from tier 8.
const MAX_TIER := 5

## --- What a tier is worth ---
## Paid ON CLEARING, on top of what the bodies themselves are worth (QuestScene's per-kill
## rates). The split is deliberate: kills pay for the fighting, the contract pays for
## finishing the job, and a party that retreats halfway keeps the first and forfeits the
## second. Tier 1 is sized to roughly match the five-enemy dungeon's kill income, so taking a
## contract for a room you were going to clear anyway about doubles what the trip is worth.
const REWARD_GOLD_BASE := 60
const REWARD_GOLD_STEP := 40
const REWARD_XP_BASE := 80
const REWARD_XP_STEP := 60

## --- What a tier costs to survive ---
## Difficulty points for the spawner to spend, in the same currency enemy templates will be
## priced in. Ten is the authored dungeon: five goblins at two points each.
const ENEMY_BUDGET_BASE := 10

const GeneratorScript := preload("res://scripts/dungeon_generator.gd")
const ENEMY_BUDGET_STEP := 6

## Gold-value of the loot the generator is to place. Loot is NOT scaled as steeply as the
## danger, on purpose — a deeper dungeon should be worth going into for the contract and the
## fight, not because the chests get proportionally fatter with every tier.
const LOOT_BUDGET_BASE := 60
const LOOT_BUDGET_STEP := 40

## How far either reward may drift from its tier's flat rate, so two tier-3 contracts on the
## same board are not obviously the same contract twice. Small enough that it never reorders
## the tiers: a lucky tier 2 must not out-pay an unlucky tier 3.
const REWARD_VARIANCE := 0.15

## What a tier is called on a board. A number tells a player nothing on their first visit.
const TIER_LABELS := ["", "Simple", "Steady", "Hard", "Grim", "Deadly"]

## The places a quest can claim to be, with the words each one is named out of.
##
## Theme decides the name and who lives there: each EnemyTemplate lists the theme ids it turns
## up in (resources/enemies/). The tile set does not follow it yet.
const THEMES := [
	{
		"id": "dungeon",
		"label": "dungeon",
		"task": ["Clear", "Sweep", "Take back"],
		"adjective": ["Old", "Sunken", "Iron", "Broken", "Quiet"],
		"place": ["Dungeon", "Undercroft", "Keep", "Cells", "Guardroom"],
	},
	{
		"id": "crypt",
		"label": "crypt",
		"task": ["Clear", "Sanctify", "Search"],
		"adjective": ["Flooded", "Sealed", "Cold", "Forgotten", "Hollow"],
		"place": ["Crypt", "Ossuary", "Tombs", "Vault", "Barrow"],
	},
	{
		"id": "warren",
		"label": "warren",
		"task": ["Clear", "Smoke out", "Break up"],
		"adjective": ["Stinking", "Deep", "Crowded", "Rotten", "Low"],
		"place": ["Warren", "Burrows", "Nest", "Den", "Tunnels"],
	},
	{
		"id": "raiders",
		"label": "raider hold",
		"task": ["Drive out", "Raid", "Break"],
		"adjective": ["Frozen", "Burnt", "Northern", "Smoky", "Grim"],
		"place": ["Longhouse", "Mead Hall", "Hold", "Camp", "Stronghold"],
	},
]

## WHERE the job is, as against who is there (the theme). "indoor" is the rooms-and-corridors
## dungeon; anything else is one open area out of doors, a SITES id, which decides the biome it
## is built in and what it is called. Built by WildsGenerator rather than DungeonGenerator.
const INDOOR := "indoor"

## The outdoor sites, with the themes that can be met there, how often a quest of one of those
## themes is out of doors, and the words an outdoor job is named out of (the TASK still comes
## from the theme: you smoke out goblins and drive out raiders wherever they are).
##
## `layouts` are WildsGenerator layout ids and how often each is drawn: "scatter" is open ground
## with rocks, trees and bushes; "homestead" puts buildings on it that can be entered.
const SITES := [
	{
		"id": "woods",
		"label": "woodland camp",
		"themes": ["dungeon", "warren"],
		"adjective": ["Whispering", "Green", "Tangled", "Mossy", "Quiet"],
		"place": ["Wood", "Glade", "Copse", "Thicket", "Hollow"],
		"layouts": {"scatter": 0.6, "homestead": 0.4},
	},
	{
		"id": "plain",
		"label": "camp on the open plain",
		"themes": ["dungeon", "raiders"],
		"adjective": ["Windswept", "Open", "Broken", "Long", "Golden"],
		"place": ["Fields", "Downs", "Heath", "Moor", "Steading"],
		"layouts": {"scatter": 0.5, "homestead": 0.5},
	},
	{
		"id": "winter",
		"label": "camp in the snow",
		"themes": ["raiders", "warren"],
		"adjective": ["Frozen", "White", "Bitter", "Silent", "Frostbitten"],
		"place": ["Pass", "Pinewood", "Crag", "Hollow", "Ridge"],
		"layouts": {"scatter": 0.6, "homestead": 0.4},
	},
	{
		"id": "deepwood",
		"label": "camp in the deep wood",
		"themes": ["warren", "dungeon", "crypt"],
		"adjective": ["Drowned", "Black", "Weeping", "Rotting", "Shadowed"],
		"place": ["Wood", "Pines", "Mire", "Thicket", "Weald"],
		"layouts": {"scatter": 0.7, "homestead": 0.3},
	},
]
## How often a theme that has an outdoor site to go to is sent out to it.
const OUTDOOR_CHANCE := 0.5

@export var quest_seed: int = 0
@export var tier: int = 1
@export var theme: String = "dungeon"
@export var site: String = INDOOR
## WildsGenerator layout id, for an outdoor site; "" indoors.
@export var site_layout: String = ""
@export var title: String = ""
@export var enemy_budget: int = 0
@export var loot_budget: int = 0
@export var reward_gold: int = 0
@export var reward_xp: int = 0


# --- Making one ------------------------------------------------------------

static func generate(from_seed: int, at_tier: int) -> QuestDef:
	## The one way a quest comes into existence. Same two numbers in, same quest out.
	##
	## Every draw comes off ONE generator seeded once, so the order of the draws below is part
	## of the contract: inserting a new roll in the middle changes every quest that has ever
	## been generated. New rolls go at the END, which is the same discipline the item enums
	## are kept under (ItemResource.ItemType) and for the same reason.
	var def := QuestDef.new()
	def.quest_seed = from_seed
	def.tier = clampi(at_tier, 1, MAX_TIER)

	var rng := RandomNumberGenerator.new()
	rng.seed = from_seed

	var theme_entry: Dictionary = THEMES[rng.randi() % THEMES.size()]
	def.theme = String(theme_entry["id"])
	def.title = _name_from(rng, theme_entry)

	var step := def.tier - 1
	def.enemy_budget = ENEMY_BUDGET_BASE + ENEMY_BUDGET_STEP * step
	def.loot_budget = LOOT_BUDGET_BASE + LOOT_BUDGET_STEP * step
	def.reward_gold = _varied(rng, REWARD_GOLD_BASE + REWARD_GOLD_STEP * step)
	def.reward_xp = _varied(rng, REWARD_XP_BASE + REWARD_XP_STEP * step)

	# Out of doors or in. Drawn LAST, so every roll above is the one it always was: a quest that
	# stays indoors is the quest it was before there were outdoor sites.
	var sites: Array = sites_for(def.theme)
	if not sites.is_empty() and rng.randf() < OUTDOOR_CHANCE:
		var entry: Dictionary = sites[rng.randi() % sites.size()]
		def.site = String(entry["id"])
		def.site_layout = _weighted(rng, entry["layouts"])
		def.title = _outdoor_name_from(rng, theme_entry, entry)
	return def


static func sites_for(theme_id: String) -> Array:
	## The outdoor sites a theme can be met at, in SITES order.
	var out: Array = []
	for entry in SITES:
		if (entry["themes"] as Array).has(theme_id):
			out.append(entry)
	return out


static func site_entry(site_id: String) -> Dictionary:
	for entry in SITES:
		if String(entry["id"]) == site_id:
			return entry
	return {}


static func _weighted(rng: RandomNumberGenerator, weights: Dictionary) -> String:
	## One key of `weights`, by weight, in the dictionary's own (written) order.
	var total := 0.0
	for k in weights:
		total += float(weights[k])
	var roll := rng.randf() * total
	var last := ""
	for k in weights:
		last = String(k)
		roll -= float(weights[k])
		if roll < 0.0:
			return last
	return last


static func _outdoor_name_from(rng: RandomNumberGenerator, theme_entry: Dictionary,
		site_def: Dictionary) -> String:
	var task: Array = theme_entry["task"]
	var adjective: Array = site_def["adjective"]
	var place: Array = site_def["place"]
	return "%s the %s %s" % [
		task[rng.randi() % task.size()],
		adjective[rng.randi() % adjective.size()],
		place[rng.randi() % place.size()],
	]


func is_outdoor() -> bool:
	return site != INDOOR


static func offer(from_seed: int, party_level: int) -> QuestDef:
	## One job for a board, its tier drawn around the party's level the way offers() draws a
	## board's worth: one step below so there is always something safe, two above so there is
	## always something they are not ready for.
	##
	## The tier is drawn off its OWN generator, not off generate()'s — so the quest a seed makes
	## at a given tier is the same quest whichever way that tier was arrived at.
	var rng := RandomNumberGenerator.new()
	rng.seed = from_seed ^ 0x7A3D
	var centre := clampi(party_level, 1, MAX_TIER)
	return generate(from_seed, clampi(centre + rng.randi_range(-1, 2), 1, MAX_TIER))


static func offers(board_seed: int, party_level: int, count: int) -> Array:
	## A board's worth of quests, hardest last.
	##
	## The tiers are spread AROUND the party rather than handed out at random: a board of five
	## tier-5 contracts for a fresh hero is a board with nothing on it, and one of five tier-1s
	## for a veteran is the same board in the other direction. One step below the party so
	## there is always something safe, two above so there is always something they are not
	## ready for — which is the reason to come back.
	var centre := clampi(party_level, 1, MAX_TIER)
	var rng := RandomNumberGenerator.new()
	rng.seed = board_seed

	var out: Array = []
	for i in range(maxi(1, count)):
		var tier_for_this := clampi(centre + rng.randi_range(-1, 2), 1, MAX_TIER)
		# Each offer gets a seed of its OWN, derived from the board's. Two quests on one board
		# are then independent — the same seed cannot turn up twice because the board happened
		# to roll the same tier — and an accepted quest can be carried around, saved and
		# regenerated knowing only that one number.
		out.append(generate(rng.randi(), tier_for_this))
	out.sort_custom(func(a, b): return a.tier < b.tier)
	return out


static func _name_from(rng: RandomNumberGenerator, theme_entry: Dictionary) -> String:
	var task: Array = theme_entry["task"]
	var adjective: Array = theme_entry["adjective"]
	var place: Array = theme_entry["place"]
	return "%s the %s %s" % [
		task[rng.randi() % task.size()],
		adjective[rng.randi() % adjective.size()],
		place[rng.randi() % place.size()],
	]


static func _varied(rng: RandomNumberGenerator, flat: int) -> int:
	## A tier's flat rate, nudged. Rounded to 5 so a board reads as prices somebody quoted
	## rather than as the output of a formula.
	var swing := 1.0 + rng.randf_range(-REWARD_VARIANCE, REWARD_VARIANCE)
	return maxi(5, roundi(flat * swing / 5.0) * 5)


# --- Describing one --------------------------------------------------------

func tier_label() -> String:
	var at := clampi(tier, 1, TIER_LABELS.size() - 1)
	return String(TIER_LABELS[at])


func theme_label() -> String:
	if is_outdoor():
		return String(site_entry(site).get("label", site))
	for entry in THEMES:
		if String(entry["id"]) == theme:
			return String(entry["label"])
	return theme


func reward_line() -> String:
	return "%d gold and %d xp for clearing it" % [reward_gold, reward_xp]


func danger_line() -> String:
	## What the party is walking into: a tier, and how many are down there. The count is the
	## real one — the generator's roster for this seed (DungeonGenerator.roster), which is
	## worked out without building the floor plan — but the board still says "about", because
	## a full dungeon can run out of room to stand somebody in.
	return "%s — a %s, about %d of them %s" % [
		tier_label(), theme_label(), enemy_count(), "out there" if is_outdoor() else "down there"]


func enemy_count() -> int:
	return GeneratorScript.roster(quest_seed, tier, enemy_budget, theme).size()


# --- Carrying one around ---------------------------------------------------
# An accepted quest travels in GameState.current_quest and has to survive a save, so it goes
# to JSON as the two numbers it is made of. Everything else is regenerated, which means an
# in-flight quest written by an older build comes back re-costed by the current tables rather
# than paying yesterday's rates out of a file.

func to_dict() -> Dictionary:
	return {"seed": quest_seed, "tier": tier}


static func from_dict(d: Dictionary) -> QuestDef:
	if d.is_empty() or not d.has("seed"):
		return null
	return generate(int(d.get("seed", 0)), int(d.get("tier", 1)))
