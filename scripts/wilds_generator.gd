@tool
extends RefCounted
## Makes an OUTDOOR quest site out of a quest's seed and tier: one open area instead of rooms.
## Pure data in, pure data out, and the same DungeonLayout DungeonGenerator makes — so the rest
## of the game (movement, sight, the alarm, idle behaviour, spawning) needs no idea which of the
## two it is playing on.
##
## THE SHAPE: a rectangle of tiles with its edges bitten into, so the rim reads as a tree line
## or a cliff foot rather than as a fence. Whatever is not ground is out of bounds
## (Combatant._is_in_arena asks DungeonRoom.is_floor_at), so the rim is blocked by construction;
## RoomBuilder only dresses it to say so.
##
## THE ZONES: the field is cut into rectangles — the entrance strip the party comes in on, the
## boss's strip at the far end, and two to six fight zones between — and each is a REGION, the
## way a room is, but with no wall round it. That keeps the alarm scoped (CombatManager wakes one
## region at a time), so an open field is still a run of encounters and not one brawl, while
## sight lines across it are whatever the trees and rocks leave.
##
## THE BUILDINGS (layout "homestead"): one or two houses stood on the field, each a region of its
## own marked `indoor` — the only regions RoomBuilder walls — with one door, on the side facing
## the way the party comes, that opens like any dungeon door. A house always has a tile of open
## ground along its front and sides, so the field still goes round it.
##
## THE COVER: trees, bushes, small rocks and boulders, scattered in clumps by the biome's
## density. Every one is checked as it goes down: if it would cut any open square off from the
## party's, it comes back out. So no scatter can wall a goblin into a pocket.
##
## DETERMINISM: as DungeonGenerator — one generator seeded once, draws in a fixed order, new
## rolls at the end of a pass.

const LayoutScript := preload("res://scripts/dungeon_layout.gd")
const RosterScript := preload("res://scripts/enemy_roster.gd")
const DungeonGeneratorScript := preload("res://scripts/dungeon_generator.gd")

const TILE := 4.0
const GRID := 2.0

## The field in tiles: BASE + tier each way. Tier 1 is 9 x 13 tiles, 18 x 26 squares; tier 5 is
## 13 x 17. Deep rather than square, because the far end has to be out of an enemy's sight from
## where the party comes in (see AMBUSH_CLEAR).
const WIDTH_BASE := 8
const DEPTH_BASE := 12
const ENTRANCE_ROWS := 3
const BOSS_ROWS := 4
## How deep the rim may bite into the field, in tiles.
const BITE_MAX := 2

## Cover by biome: what share of a zone's squares it takes, and the mix. Only the gameplay half
## of a biome — what each type LOOKS like is RoomBuilder's (WILDS_KITS).
const BIOMES := {
	"woods": {"density": 0.11, "mix": {"tree": 4.0, "bush": 3.0, "rock": 1.5, "boulder": 1.0}},
	# Open ground: less of it, and what there is is stone, so a sight line is long and a boulder
	# is worth running for.
	"plain": {"density": 0.07, "mix": {"rock": 3.0, "boulder": 2.0, "bush": 2.0, "tree": 0.8}},
	# Snow and stone: pines thinner than the woods, more rock to hide behind.
	"winter": {"density": 0.1, "mix": {"tree": 3.0, "bush": 2.0, "rock": 1.5, "boulder": 1.5}},
	# The thickest cover there is: trees everywhere, sight lines short.
	"deepwood": {"density": 0.16, "mix": {"tree": 6.0, "bush": 3.0, "rock": 1.0, "boulder": 0.8}},
}
## How often a placed piece of cover gets a neighbour, and that one another: clumps, not salt.
const CLUMP_CHANCE := 0.55
## Nothing grows within this many world units of where the party arrives.
const ARRIVAL_CLEAR := 5.0
## Nobody but the overflow starts within this many world units of where the party arrives. An
## enemy sees ten squares (Enemy.sight_tiles, 20 units) and indoors a door stands between; out
## here only distance and cover do, and a fight that starts on the first turn is no approach.
## Six more than that, for the party standing a few squares round the point it is measured from.
const AMBUSH_CLEAR := 26.0

const DIRS := [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]


static func generate(quest_seed: int, tier: int, enemy_budget: int, theme: String,
		biome: String, kind: String = "scatter") -> RefCounted:
	var layout = LayoutScript.new()
	layout.quest_seed = quest_seed
	layout.tier = tier
	layout.theme = theme
	layout.outdoor = true
	layout.biome = biome
	var rng := RandomNumberGenerator.new()
	rng.seed = quest_seed ^ 0x0D00F5

	var w := WIDTH_BASE + clampi(tier, 1, 5)
	var h := DEPTH_BASE + clampi(tier, 1, 5)
	# Centred on the origin, near enough, so the field and its scenery sit where the camera
	# expects a level to be.
	var origin := Vector2i(-w / 2, -h / 2)
	var field := _carve(rng, w, h)
	_zone(layout, field, w, h, origin)
	_assign_roles(layout, rng)
	if kind == "homestead":
		for i in range(1 if tier < 3 else 2):
			_raise_building(layout, rng, i)

	# `taken`: squares something stands on. `solid`: the ones of those that will never move —
	# cover and furniture — which is what the connectivity check walks round. `keep`: squares
	# cover may not go on (the arrival, round a fire, in front of a crate).
	var taken := {}
	var solid := {}
	var keep := {}
	_place_party(layout, taken, keep)
	_furnish(layout, rng, taken, solid, keep)
	_scatter_cover(layout, rng, taken, solid, keep)
	_place_enemies(layout, rng,
		DungeonGeneratorScript.roster(quest_seed, tier, enemy_budget, theme), taken)
	_place_pickups(layout, rng, taken)
	var near_door: Dictionary = DungeonGeneratorScript._door_zone(layout)
	for room in layout.rooms():
		if room.get("indoor", false):
			room["corners"] = DungeonGeneratorScript._free_corners(room["rect"], taken, near_door)
		else:
			room["corners"] = _rest_spots(layout, rng, room, taken)
		room["patrol"] = _patrol_ring(layout, room, taken)
	return layout


# --- The field -------------------------------------------------------------

static func _carve(rng: RandomNumberGenerator, w: int, h: int) -> Dictionary:
	## Which tiles of the w x h rectangle are ground, in field-local coordinates. Each side gets a
	## wandering bite depth; the middle of the near side (where the party comes in) and of the far
	## side (the boss's ground) are left whole. Then anything the bites cut off is dropped.
	var south := _bites(rng, w, BITE_MAX - 1, true)
	var north := _bites(rng, w, BITE_MAX, true)
	var west := _bites(rng, h, BITE_MAX, false)
	var east := _bites(rng, h, BITE_MAX, false)
	var out := {}
	for z in range(h):
		for x in range(w):
			if x < west[z] or x >= w - east[z] or z < south[x] or z >= h - north[x]:
				continue
			out[Vector2i(x, z)] = true
	# Connected to the party's ground, 4-way.
	var start := Vector2i(w / 2, 1)
	var seen := {start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var t: Vector2i = queue.pop_back()
		for d in DIRS:
			var n: Vector2i = t + d
			if out.has(n) and not seen.has(n):
				seen[n] = true
				queue.append(n)
	return seen


static func _bites(rng: RandomNumberGenerator, n: int, deepest: int, spare_middle: bool) -> Array:
	## A depth per tile along one side, wandering by at most one from its neighbour. Deepest at
	## the ends, by a nudge: a field with square corners reads as a field somebody fenced.
	var out: Array = []
	var d := rng.randi_range(0, deepest)
	for i in range(n):
		d = clampi(d + rng.randi_range(-1, 1), 0, deepest)
		var v := d
		if i == 0 or i == n - 1:
			v = deepest
		if spare_middle and absi(i - n / 2) <= 1:
			v = 0
		out.append(v)
	return out


static func _zone(layout, field: Dictionary, w: int, h: int, origin: Vector2i) -> void:
	## The entrance strip, the fight zones between, the boss's strip: regions, in that order.
	var rects: Array = [[Rect2i(0, 0, w, ENTRANCE_ROWS), "entrance", 0]]
	var mid := h - ENTRANCE_ROWS - BOSS_ROWS
	var bands := 1 if mid < 6 else 2
	var cols := 2 if w < 12 else 3
	var z := ENTRANCE_ROWS
	for b in range(bands):
		var rows := mid / bands if b < bands - 1 else mid - (mid / bands) * (bands - 1)
		var x := 0
		for c in range(cols):
			var span := w / cols if c < cols - 1 else w - (w / cols) * (cols - 1)
			rects.append([Rect2i(x, z, span, rows), "fight", 1 + b])
			x += span
		z += rows
	rects.append([Rect2i(0, h - BOSS_ROWS, w, BOSS_ROWS), "boss", bands + 1])

	for entry in rects:
		var local: Rect2i = entry[0]
		var id: int = layout.regions.size()
		var count := 0
		for y in range(local.position.y, local.end.y):
			for x in range(local.position.x, local.end.x):
				if field.has(Vector2i(x, y)):
					layout.tiles[Vector2i(x, y) + origin] = id
					count += 1
		if count == 0:
			continue
		layout.regions.append({
			"id": id, "kind": "room", "rect": Rect2i(local.position + origin, local.size),
			"role": entry[1], "depth": entry[2], "parent": 0 if id > 0 else -1,
			# Everybody comes in from the south, so a zone's "back" is its north side.
			"entry_dir": Vector2i(0, 1), "outdoor": true,
		})


static func _assign_roles(layout, rng: RandomNumberGenerator) -> void:
	## One fight zone is the camp's stores, as indoors.
	var middle: Array = []
	for r in layout.rooms():
		if r["role"] == "fight":
			middle.append(r)
	if not middle.is_empty():
		middle[rng.randi() % middle.size()]["role"] = "stores"


# --- Buildings -------------------------------------------------------------

## House footprints, in tiles: three squares deep inside at the least, so a fight in one moves.
const HOUSE_SIZES := [Vector2i(3, 3), Vector2i(4, 3)]


static func _raise_building(layout, rng: RandomNumberGenerator, index: int) -> bool:
	## Stand a house somewhere on the field past the entrance strip, door facing south. False when
	## there is nowhere it fits, which leaves the site a plain scatter rather than a broken one.
	var size: Vector2i = HOUSE_SIZES[rng.randi() % HOUSE_SIZES.size()]
	var keys: Array = layout.tiles.keys()
	keys.sort()
	var fits: Array = []
	for t in keys:
		var rect := Rect2i(t, size)
		if _fits_house(layout, rect):
			fits.append(rect)
	if fits.is_empty():
		return false
	var rect: Rect2i = fits[rng.randi() % fits.size()]
	var door_tile := Vector2i(rect.position.x + size.x / 2, rect.position.y)
	var outside := door_tile + Vector2i(0, -1)
	var parent: int = layout.tiles[outside]
	var id: int = layout.regions.size()
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			layout.tiles[Vector2i(x, y)] = id
	layout.regions.append({
		"id": id, "kind": "room", "rect": rect, "role": "stores" if index == 0 else "fight",
		"depth": int(layout.regions[parent]["depth"]), "parent": parent,
		"entry_dir": Vector2i(0, 1), "outdoor": true, "indoor": true,
	})
	layout.doors.append({"a": outside, "b": door_tile, "leaf": true})
	return true


static func _fits_house(layout, rect: Rect2i) -> bool:
	## Every tile of it open ground, and so is a ring of one tile along its front and both sides;
	## the back may stand against the rim. None of it on the entrance strip, which is the party's.
	for y in range(rect.position.y - 1, rect.end.y):
		for x in range(rect.position.x - 1, rect.end.x + 1):
			var t := Vector2i(x, y)
			if not layout.tiles.has(t):
				return false
			var r: Dictionary = layout.regions[layout.tiles[t]]
			if r.get("indoor", false) or r["role"] == "entrance":
				return false
	return true


static func _furnish_house(layout, rng: RandomNumberGenerator, room: Dictionary,
		taken: Dictionary, solid: Dictionary, keep: Dictionary) -> void:
	## What a house has in it: the first is the camp's larder, casks along a wall and crates; a
	## second gets a crate. Laid by the dungeon's own wall-hugging helpers, which keep everything
	## off the doorway.
	var near_door: Dictionary = DungeonGeneratorScript._door_zone(layout)
	for k in near_door:
		keep[k] = true
	var before: int = layout.features.size()
	if String(room["role"]) == "stores":
		DungeonGeneratorScript._place_run(layout, room, "barrel", 2, taken, near_door)
		DungeonGeneratorScript._place_along_wall(layout, rng, room, "crate", rng.randi_range(1, 2),
			taken, near_door)
	else:
		DungeonGeneratorScript._place_along_wall(layout, rng, room, "crate", 1, taken, near_door)
	# Those helpers know nothing of the walk round; anything of theirs that seals a square off
	# is taken back out.
	var i := before
	while i < layout.features.size():
		var f: Dictionary = layout.features[i]
		if _stays_open(layout, solid, f["squares"]):
			_take(solid, f["squares"])
			i += 1
		else:
			for sq in f["squares"]:
				taken.erase(_key(sq))
			layout.features.remove_at(i)


# --- Squares ---------------------------------------------------------------

static func _key(v: Vector3) -> Vector2i:
	return Vector2i(roundi(v.x), roundi(v.z))


static func _zone_squares(layout, room: Dictionary) -> Array:
	## Every square of a zone that is ground, row by row.
	var out: Array = []
	for s in LayoutScript.squares_in(room["rect"]):
		if layout.region_at(s.x, s.z) == room["id"]:
			out.append(s)
	return out


static func _all_squares(layout) -> Array:
	var out: Array = []
	for r in layout.regions:
		out.append_array(_zone_squares(layout, r))
	return out


static func _free(s: Vector3, taken: Dictionary) -> bool:
	return not taken.has(_key(s))


static func _take(taken: Dictionary, squares: Array) -> void:
	for s in squares:
		taken[_key(s)] = true


static func _axis_towards(from: Vector3, to: Vector3) -> Vector3:
	## The one of the four grid directions that points most nearly from `from` to `to`.
	var d := to - from
	if absf(d.x) >= absf(d.z):
		return Vector3(signf(d.x) if d.x != 0.0 else 1.0, 0.0, 0.0)
	return Vector3(0.0, 0.0, signf(d.z))


# --- The party -------------------------------------------------------------

static func _place_party(layout, taken: Dictionary, keep: Dictionary) -> void:
	## Middle of the entrance strip, a row in from the rim, nearest first.
	var entrance: Dictionary = layout.room_with_role("entrance")
	if entrance.is_empty():
		return
	var rect: Rect2i = entrance["rect"]
	var c := Vector3((rect.position.x + rect.size.x / 2.0) * TILE, 0.0,
		(rect.position.y + 1.5) * TILE)
	var pool: Array = _zone_squares(layout, entrance)
	pool.sort_custom(func(a, b):
		var da: float = a.distance_squared_to(c)
		var db: float = b.distance_squared_to(c)
		if not is_equal_approx(da, db):
			return da < db
		if a.z != b.z:
			return a.z < b.z
		return a.x < b.x)
	for i in range(mini(8, pool.size())):
		layout.party_spawns.append(pool[i])
	_take(taken, layout.party_spawns)
	for s in pool:
		if s.distance_to(c) <= ARRIVAL_CLEAR:
			keep[_key(s)] = true


# --- The camp --------------------------------------------------------------

static func _furnish(layout, rng: RandomNumberGenerator, taken: Dictionary, solid: Dictionary,
		keep: Dictionary) -> void:
	## The boss's fire and his locked chest; the stores zone's fire and its casks and crates.
	for room in layout.rooms():
		if room.get("indoor", false):
			_furnish_house(layout, rng, room, taken, solid, keep)
			continue
		match String(room["role"]):
			"boss":
				var fire := _place_fire(layout, room, keep)
				if fire != Vector3.INF:
					_place_by_fire(layout, rng, room, fire, "chest", 1, taken, solid, keep)
			"stores":
				var fire := _place_fire(layout, room, keep)
				if fire != Vector3.INF:
					_place_by_fire(layout, rng, room, fire, "barrel", 2, taken, solid, keep)
					_place_by_fire(layout, rng, room, fire, "crate", rng.randi_range(1, 2), taken, solid,
						keep)


static func _place_fire(layout, room: Dictionary, keep: Dictionary) -> Vector3:
	## On the grid crossing nearest the middle of the zone whose four squares are all ground.
	## Like the dungeon's vessel it takes no square — the four round it stay walkable — and those
	## four are kept clear of cover so the fire has somewhere to sit round.
	var c := LayoutScript.centre_of(room["rect"])
	var best := Vector3.INF
	for s in _zone_squares(layout, room):
		for corner in [Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, -1)]:
			var p: Vector3 = s + corner
			if best != Vector3.INF and p.distance_squared_to(c) >= best.distance_squared_to(c):
				continue
			var ok := true
			for q in _round(p):
				if layout.region_at(q.x, q.z) != room["id"]:
					ok = false
					break
			if ok:
				best = p
	if best == Vector3.INF:
		return best
	layout.features.append({"type": "campfire", "room": room["id"], "at": best,
		"normal": Vector3.ZERO, "squares": []})
	for q in _round(best):
		keep[_key(q)] = true
	return best


static func _round(crossing: Vector3) -> Array:
	return [crossing + Vector3(1, 0, 1), crossing + Vector3(-1, 0, 1),
		crossing + Vector3(1, 0, -1), crossing + Vector3(-1, 0, -1)]


static func _place_by_fire(layout, rng: RandomNumberGenerator, room: Dictionary, fire: Vector3,
		type: String, count: int, taken: Dictionary, solid: Dictionary, keep: Dictionary) -> void:
	## `count` of a container a few steps from the fire, each facing it, each with the square in
	## front of it (where you stand to search it) kept clear.
	var ring: Array = []
	for s in _zone_squares(layout, room):
		var d: float = s.distance_to(fire)
		if d > 2.5 and d < 6.5:
			ring.append(s)
	for k in range(count):
		for tries in range(30):
			if ring.is_empty():
				return
			var s: Vector3 = ring[rng.randi() % ring.size()]
			var n := _axis_towards(s, fire)
			var front: Vector3 = s + n * GRID
			if not _free(s, taken) or keep.has(_key(s)) or not _free(front, taken) \
					or layout.region_at(front.x, front.z) < 0 or not _stays_open(layout, solid, [s]):
				continue
			layout.features.append({"type": type, "room": room["id"], "at": s, "normal": n,
				"squares": [s]})
			_take(taken, [s])
			_take(solid, [s])
			keep[_key(front)] = true
			break


# --- Cover -----------------------------------------------------------------

static func _stays_open(layout, solid: Dictionary, squares: Array) -> bool:
	## Whether `squares` could be made solid and still leave every open square walkable to from
	## the party's. For furniture, which goes down rarely enough to work the field out afresh.
	if layout.party_spawns.is_empty():
		return true
	var ground := {}
	for q in _all_squares(layout):
		ground[_key(q)] = q
	var trial := solid.duplicate()
	_take(trial, squares)
	return _connected(ground, trial, layout.party_spawns[0], _wall_rule(layout))


static func _scatter_cover(layout, rng: RandomNumberGenerator, taken: Dictionary,
		solid: Dictionary, keep: Dictionary) -> void:
	var spec: Dictionary = BIOMES.get(String(layout.biome), BIOMES["woods"])
	var mix: Dictionary = spec["mix"]
	var ground := {}
	for s in _all_squares(layout):
		ground[_key(s)] = s
	var start: Vector3 = layout.party_spawns[0] if not layout.party_spawns.is_empty() \
		else ground.values()[0]
	var walls := _wall_rule(layout)
	for room in layout.rooms():
		if room.get("indoor", false):
			continue
		var squares: Array = _zone_squares(layout, room)
		var want := int(round(squares.size() * float(spec["density"])))
		var placed := 0
		var tries := 0
		while placed < want and tries < want * 6:
			tries += 1
			var s: Vector3 = squares[rng.randi() % squares.size()]
			var type := _pick(rng, mix)
			# A clump: the seed, then maybe a neighbour, then maybe one of its.
			while true:
				if _try_cover(layout, s, type, taken, solid, keep, ground, start, walls):
					placed += 1
				if placed >= want or rng.randf() >= CLUMP_CHANCE:
					break
				var d: Vector2i = DIRS[rng.randi() % DIRS.size()]
				s = s + Vector3(d.x, 0, d.y) * GRID
				type = _pick(rng, mix)


static func _pick(rng: RandomNumberGenerator, mix: Dictionary) -> String:
	var total := 0.0
	for k in mix:
		total += float(mix[k])
	var roll := rng.randf() * total
	var last := ""
	for k in mix:
		last = String(k)
		roll -= float(mix[k])
		if roll < 0.0:
			break
	return last


static func _try_cover(layout, s: Vector3, type: String, taken: Dictionary, solid: Dictionary,
		keep: Dictionary, ground: Dictionary, start: Vector3, walls: Dictionary) -> bool:
	var k := _key(s)
	if not ground.has(k) or taken.has(k) or keep.has(k):
		return false
	# Never inside a house: the field's cover is for the field.
	if layout.regions[layout.region_at(s.x, s.z)].get("indoor", false):
		return false
	solid[k] = true
	if not _connected(ground, solid, start, walls):
		solid.erase(k)
		return false
	taken[k] = true
	layout.features.append({"type": type, "room": layout.region_at(s.x, s.z), "at": s,
		"normal": Vector3.ZERO, "squares": [s]})
	return true


static func _wall_rule(layout) -> Dictionary:
	## What the connectivity walk needs to know about walls: each square's region (by key), which
	## regions are indoors, and the pairs of squares a doorway joins. A step between an indoor
	## region and anything else goes through a wall unless it is one of those pairs.
	var region := {}
	for s in _all_squares(layout):
		region[_key(s)] = layout.region_at(s.x, s.z)
	var indoor := {}
	for r in layout.regions:
		if r.get("indoor", false):
			indoor[r["id"]] = true
	var through := {}
	for d in layout.doors:
		var th: Array = LayoutScript.door_geometry(d)["thresholds"]
		through[[_key(th[0]), _key(th[1])]] = true
		through[[_key(th[1]), _key(th[0])]] = true
	return {"region": region, "indoor": indoor, "through": through}


static func _connected(ground: Dictionary, solid: Dictionary, start: Vector3,
		walls: Dictionary = {}) -> bool:
	## Whether every ground square nothing stands on can still be walked to from `start`, 4-way —
	## stricter than the game, which also steps diagonally, so what passes here is walkable there.
	var blocked := solid
	var open := 0
	for k in ground:
		if not blocked.has(k):
			open += 1
	var s0 := _key(start)
	var seen := {s0: true}
	var queue: Array = [s0]
	while not queue.is_empty():
		var q: Vector2i = queue.pop_back()
		for d in DIRS:
			var n: Vector2i = q + d * 2
			if not walls.is_empty():
				var ra: int = walls["region"].get(q, -1)
				var rb: int = walls["region"].get(n, -1)
				if ra != rb and (walls["indoor"].has(ra) or walls["indoor"].has(rb)) \
						and not walls["through"].has([q, n]):
					continue
			if ground.has(n) and not seen.has(n) and not blocked.has(n):
				seen[n] = true
				queue.append(n)
	return seen.size() >= open


# --- Who and what is on the ground -----------------------------------------

static func _place_enemies(layout, rng: RandomNumberGenerator, kinds: Array,
		taken: Dictionary) -> void:
	## The boss by his fire, one of his people with him if there are enough to spare; the rest
	## round the fight zones a few at a time, as indoors.
	var boss_room: Dictionary = layout.room_with_role("boss")
	var others: Array = kinds.duplicate()
	var boss_kind := ""
	if not others.is_empty():
		var first = RosterScript.find(String(others[0]))
		if first != null and first.is_boss:
			boss_kind = String(others.pop_front())
	DungeonGeneratorScript._shuffle(rng, others)

	if not boss_room.is_empty() and boss_kind != "":
		var spot := Vector3.INF
		for f in layout.features:
			if f["type"] == "campfire" and f["room"] == boss_room["id"]:
				for q in _round(f["at"]):
					if _free(q, taken) and q.z > f["at"].z:
						spot = q
						break
		if spot == Vector3.INF:
			spot = _random_square(layout, rng, boss_room, taken)
		if spot != Vector3.INF:
			layout.enemies.append({"kind": boss_kind, "at": spot, "room": boss_room["id"]})
			_take(taken, [spot])
		if others.size() >= 3:
			_put(layout, rng, boss_room, others.pop_back(), taken)

	var rooms: Array = []
	for r in layout.rooms():
		if r["role"] == "fight" or r["role"] == "stores":
			rooms.append(r)
	if rooms.is_empty() and not boss_room.is_empty():
		rooms.append(boss_room)
	if rooms.is_empty():
		return
	var at := rng.randi() % rooms.size()
	while not others.is_empty():
		var placed := false
		for k in range(rooms.size()):
			var room: Dictionary = rooms[(at + k) % rooms.size()]
			if _put(layout, rng, room, others.back(), taken):
				others.pop_back()
				at = (at + k + 1) % rooms.size()
				placed = true
				break
		if not placed:
			# Every square out of sight of the arrival is taken: the rest stand as far from it as
			# anywhere left, so the overflow is the near edge of a fight rather than a sentry
			# watching the party arrive.
			var arrival: Vector3 = layout.party_spawns[0] if not layout.party_spawns.is_empty() \
				else Vector3.ZERO
			var best := Vector3.INF
			var best_room := -1
			for room in rooms:
				for s in _zone_squares(layout, room):
					if _free(s, taken) and (best == Vector3.INF
							or s.distance_squared_to(arrival) > best.distance_squared_to(arrival)):
						best = s
						best_room = room["id"]
			if best == Vector3.INF:
				break
			layout.enemies.append({"kind": others.pop_back(), "at": best, "room": best_room})
			_take(taken, [best])


static func _put(layout, rng: RandomNumberGenerator, room: Dictionary, kind: String,
		taken: Dictionary, clear_of_arrival: bool = true) -> bool:
	var s := _random_square(layout, rng, room, taken, clear_of_arrival)
	if s == Vector3.INF:
		return false
	layout.enemies.append({"kind": kind, "at": s, "room": room["id"]})
	_take(taken, [s])
	return true


static func _random_square(layout, rng: RandomNumberGenerator, room: Dictionary,
		taken: Dictionary, clear_of_arrival: bool = false) -> Vector3:
	var arrival: Vector3 = layout.party_spawns[0] if not layout.party_spawns.is_empty() 		else Vector3.INF
	# A house's doorway squares (inside and out) stay clear, as the dungeon's do: an enemy or a
	# pickup on the seal square ends up inside the shut door — untargetable, and the door blocked.
	var near_door: Dictionary = DungeonGeneratorScript._door_zone(layout)
	var pool: Array = []
	for s in _zone_squares(layout, room):
		if not _free(s, taken) or near_door.has(_key(s)):
			continue
		if clear_of_arrival and arrival != Vector3.INF and s.distance_to(arrival) < AMBUSH_CLEAR:
			continue
		pool.append(s)
	if pool.is_empty():
		return Vector3.INF
	return pool[rng.randi() % pool.size()]


static func _place_pickups(layout, rng: RandomNumberGenerator, taken: Dictionary) -> void:
	var rooms: Array = []
	for r in layout.rooms():
		if r["role"] != "entrance":
			rooms.append(r)
	if rooms.is_empty():
		return
	var table: Array = DungeonGeneratorScript.PICKUP_TABLE
	for i in range(DungeonGeneratorScript.PICKUPS_BASE + layout.tier):
		var room: Dictionary = rooms[rng.randi() % rooms.size()]
		var s := _random_square(layout, rng, room, taken)
		if s == Vector3.INF:
			continue
		layout.pickups.append({"path": table[rng.randi() % table.size()], "at": s})
		_take(taken, [s])


static func _rest_spots(layout, rng: RandomNumberGenerator, room: Dictionary,
		taken: Dictionary) -> Array:
	## Out-of-the-way squares to lie down on — "corners" to the idle code, which has no other
	## word for them. Here: free squares at the zone's edge, by cover or by the rim.
	var edge: Array = []
	for s in _zone_squares(layout, room):
		if not _free(s, taken):
			continue
		for d in DIRS:
			var n: Vector3 = s + Vector3(d.x, 0, d.y) * GRID
			if layout.region_at(n.x, n.z) < 0 or taken.has(_key(n)):
				edge.append(s)
				break
	var out: Array = []
	for i in range(mini(3, edge.size())):
		out.append(edge.pop_at(rng.randi() % edge.size()))
	return out


static func _patrol_ring(layout, room: Dictionary, taken: Dictionary) -> Array:
	## A beat round the zone: its rectangle's corners a step in, each moved to the nearest square
	## that is ground of this zone and has nothing on it.
	var rect: Rect2i = room["rect"]
	var x0 := rect.position.x * TILE + 3.0
	var x1 := rect.end.x * TILE - 3.0
	var z0 := rect.position.y * TILE + 3.0
	var z1 := rect.end.y * TILE - 3.0
	var free: Array = []
	for s in _zone_squares(layout, room):
		if _free(s, taken):
			free.append(s)
	var out: Array = []
	if free.is_empty():
		return out
	for p in [Vector3(x1, 0.0, z0), Vector3(x1, 0.0, z1), Vector3(x0, 0.0, z1), Vector3(x0, 0.0, z0)]:
		var best: Vector3 = free[0]
		for s in free:
			if s.distance_squared_to(p) < best.distance_squared_to(p):
				best = s
		if not out.has(best):
			out.append(best)
	return out
