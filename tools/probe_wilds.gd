extends Node
## Dev tool: generates a run of outdoor sites and writes, per site, how many enemies start inside
## an enemy's sight of the arrival — the ones that would start a fight on turn one if the line
## is open. Writes .summer/local/wilds_probe.txt and quits.

const WildsScript := preload("res://scripts/wilds_generator.gd")
const QuestDefScript := preload("res://scripts/quest_def.gd")


func _ready() -> void:
	var lines: Array[String] = []
	for site in QuestDefScript.SITES:
		for kind in ["scatter", "homestead"]:
			for tier in range(1, 6):
				var near_total := 0
				var houses := 0
				for i in range(6):
					var budget: int = QuestDefScript.ENEMY_BUDGET_BASE + QuestDefScript.ENEMY_BUDGET_STEP * (tier - 1)
					var theme: String = site["themes"][i % site["themes"].size()]
					var L = WildsScript.generate(5000 + tier * 31 + i, tier, budget, theme, site["id"], kind)
					houses += L.doors.size()
					for e in L.enemies:
						if e["at"].distance_to(L.party_spawns[0]) < 20.0:
							near_total += 1
				lines.append("%s %s tier %d: %d enemies within 20 of arrival over 6 sites, %d houses" % [
					site["id"], kind, tier, near_total, houses])
	var f := FileAccess.open("res://.summer/local/wilds_probe.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	get_tree().quit()
