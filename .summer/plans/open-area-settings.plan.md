---
name: open-area-settings
overview: >-
  Outdoor quest sites: one open play area per quest, bounded by dense forest,
  cliffs or slopes instead of walls, in several biomes (light woods, deep rainy
  forest, winter, open plain), with two layouts (scattered nature obstacles, and
  a homestead with enterable buildings whose doors open).
createdAt: '2026-10-24T00:00:00.000Z'
todos:
  - id: site-on-questdef
    content: >-
      QuestDef gets a `site` ("indoor" or a biome id), drawn at the END of
      generate() so existing quests keep every earlier roll. Outdoor quests get
      biome-flavoured names and a danger line that says "out there".
    status: completed
  - id: wilds-generator
    content: >-
      scripts/wilds_generator.gd: an organic open field of tiles (edges bitten
      in, always connected), split into encounter zones (entrance, fights,
      boss) that are regions WITHOUT walls, obstacles scattered with a
      connectivity check, enemies/party/pickups placed per zone. Output is a
      plain DungeonLayout with outdoor = true and biome set.
    status: completed
  - id: outdoor-builder
    content: >-
      RoomBuilder builds an outdoor layout: no walls between outdoor regions or
      against the rim, a ground plane, sky/fog/sun per biome, blocking scenery
      round the rim (dense trees / rocks / cliffs), a horizon band, and the
      obstacles (trees and bushes = cover like pillars, big rocks = solid).
    status: completed
  - id: biome-woods
    content: First biome, light woods, from the Meadow pack (already imported).
    status: completed
  - id: verify-woods
    content: Run a woods quest end to end; check spawn, movement bounds, LOS, alarm.
    status: completed
  - id: biome-plain
    content: Open plain (grass, flowers, few trees, rock outcrops; rim of rocks and slopes).
    status: completed
  - id: alpine-import
    content: >-
      Extract and import the Alpine Mountain pack (pines, cliffs, snow mounds,
      rocks, cabin) via the editor bridge, with a SyntyModel painter for it.
    status: completed
  - id: biome-winter
    content: Winter biome from the Alpine pack; cliff rim; snowfall.
    status: completed
  - id: biome-deepwood
    content: Rainy dense forest: dense pines/meadow trees, dark sky, fog, rain particles.
    status: completed
  - id: homestead-layout
    content: >-
      Layout variant with 1-3 buildings: indoor regions inside the field, walled
      with an existing kit (viking logs) and a door with a leaf on the side
      facing the field; loot and a boss inside.
    status: completed
---
## Shape of it

A quest is still (seed, tier). `site` is derived from them like everything else.
DungeonGenerator stays the indoor generator; WildsGenerator is the outdoor one; both emit a
DungeonLayout, so CombatManager, Enemy, QuestScene, Grid and Combatant need no changes: they
already only ask DungeonRoom is_floor_at / region_at / spawns / idle_spots / patrol_ring.

- Non-floor tiles are impassable (Combatant._is_in_arena), so the rim is blocked by
  construction; the scenery round it is what SAYS so.
- Zones are regions so the alarm stays scoped (an open field of 5 groups is 5 encounters),
  but RoomBuilder only walls an edge when one side is an indoor region.
- Trees and bushes reuse column_obstacle.gd semantics: they own their square, give partial
  cover, do not seal diagonals. Big rocks fill their square and block sight.

## Where it stands (2026-10-24)

Woods and plain are live, each with "scatter" and "homestead" layouts (QuestDef.SITES), and
quests of the themes they list go outdoors half the time. Houses use the Viking kit (log walls,
plank floor, door leaf, roof that lifts). Dev tools: tools/capture_wilds.tscn,
tools/capture_homestead.tscn (screens to .summer/local), tools/probe_wilds.tscn (who starts in
sight of the arrival), and the "Out of doors" block in tools/test_meta_roundtrip.gd.

All four biomes are live (2026-10-24). The Alpine pack's NATURE was imported into
assets/Synty/PolygonAlpine (pines, rocks, cliffs, snow mounds, mountains, bushes, grass,
branches, plus the campfire ring and log piles); its modern pieces (dome tent, A-frame cabin,
ice hut, sleeping bags, thermos, folding/lounge chairs, ice auger, fishing gear, canoe) were
left in the zip. SyntyModel.alpine(name, lod, season) paints it: pines via
alpine_tree.gdshader (vertex colour blue = needle card; last LOD is a billboard card),
cliffs/mounds/mountains via alpine_rock.gdshader (world triplanar, snow top in winter).
Kit model names prefixed "A:" are Alpine. Dev tools: tools/preview_alpine*.tscn,
tools/inspect_alpine.tscn, tools/probe_alpine_pine.tscn, tools/capture_winter.tscn,
tools/capture_deepwood.tscn.

Ground (2026-10-25): each kit's "ground_layers" drives assets/shaders/ground_blend.gdshader:
a base texture plus up to three overlays laid in noise patches seeded off the quest (Meadow
terrain textures in assets/Synty/PolygonMeadow/Textures/Terrain, Alpine pine/snow grounds).
Clutter entries take an optional 4th number, the most of that item in one clump; clutter also
runs along the inside of the tree line.

## Biomes

| biome    | pack            | rim                      | inside                          | weather          |
|----------|-----------------|--------------------------|---------------------------------|------------------|
| woods    | Meadow          | dense birch + meadow trees| birches, bushes, rocks, logs   | clear, light fog |
| plain    | Meadow          | rocks, hills, few trees  | grass, flowers, a few trees     | bright           |
| deepwood | Alpine + Meadow | pines, packed            | pines, bushes, moss             | rain, dark, fog  |
| winter   | Alpine          | cliffs + pines           | pines, rocks, snow mounds       | snowfall         |
