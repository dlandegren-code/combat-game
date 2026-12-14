extends "res://scripts/abilities/ability.gd"
## Heal: the wizard's second spell, and the first friendly action in the game. Closes a wound on
## a party member at a touch, paid for in mana the same way Firebolt is.
##
## Aimed like an attack rather than fired on the click: the slot is pinned, a hero is clicked and
## the spell goes off. That is what TargetKind.ALLY is for — it is TargetKind.ENEMY with the side
## flipped, so the whole targeting apparatus (the pointer, the forbidden cursor, the click
## resolver) works on it without knowing spells exist. See Player._resolve_at.
##
## Reading the wound rather than the caster: what it restores comes off the CASTER's spell power
## (willpower / 3), so a wizard with a stronger will mends more, exactly as one with a stronger
## will burns hotter. Healing is not a weapon and takes no equipment bonus.
##
## Range is deliberately half a Firebolt's. The wizard is the frailest character in the party,
## so a heal that reached as far as the bolt would let them stand at the back and be a medic at
## no risk; four tiles puts them within a goblin's charge and makes the decision to go and fetch
## somebody a real one.

## Mana per cast. A point more than the Firebolt's 5: a 25-point pool is four heals, which means
## spending the whole pool on mending is a choice rather than a routine.
const MANA_COST := 6
## Tiles. Half the Firebolt's reach — see the header.
const RANGE_TILES := 4
## Added to the caster's spell power (willpower / 3) to get hit points restored. A wizard's
## willpower 15 makes it 8, a little more than the 7-point bolt it is meant to answer.
const HEAL_BONUS := 3


func _init() -> void:
	display_name = "Heal"
	target_kind = TargetKind.ALLY


func get_cost(actor) -> int:
	return actor.spell_cost


func get_range(_actor) -> int:
	return RANGE_TILES


func can_use(actor) -> bool:
	return actor.can_cast and actor.mana >= MANA_COST


func can_target(actor, target) -> bool:
	## A body on our own side, hurt, in reach and in sight. Written as a list of refusals rather
	## than one expression because each one is a different thing the pointer has to be able to
	## say — see unavailable_reason.
	if target == null or not can_use(actor):
		return false
	if not (target is Node3D) or not ("hp" in target) or not ("max_hp" in target):
		return false
	if not target.is_alive or actor._is_hostile(target):
		return false
	# Nobody to mend. Refused rather than allowed-and-wasted: casting on a whole hero would
	# spend the mana and show "Already whole", which is a turn and six mana for a lesson the
	# pointer could have taught for free.
	if target.hp >= target.max_hp:
		return false
	var dist: float = abs(target.position.x - actor.position.x) \
		+ abs(target.position.z - actor.position.z)
	if dist > RANGE_TILES * actor.GRID_SIZE:
		return false
	# A heal on yourself needs no line: the ray would start and end inside the same body and
	# never report a hit at all. There is nothing between you and your own arm.
	if target == actor:
		return true
	return actor._has_line_of_sight(target)


func unavailable_reason(actor) -> String:
	## "resource" gets the help cursor — the spell fits this target but something is missing —
	## and everything else the forbidden one. Not being a caster, being out of mana and having
	## nobody to mend are all "not like this"; only geometry is out of reach.
	if not actor.can_cast or actor.mana < MANA_COST:
		return "resource"
	return "range"


func is_spell() -> bool:
	return true


func get_mana_cost(_actor) -> int:
	return MANA_COST


func get_icon_path() -> String:
	## A bandaged hand, the same picture the Healing potion and the cursor use: one image for
	## "this makes somebody better" across the whole interface.
	return "res://assets/UI/icons/ICON_FantasyWarrior_Inventory_Healing01_Clean.png"


func get_description(_actor) -> String:
	## Deliberately not quoting a number: the party sheet and the spell sheet both ask this with
	## no body to read spell power off, and the figure is already on the line above.
	return "Closes a friend's wounds at a touch. Needs the caster standing near the fight."


func get_damage_text(actor) -> String:
	## The numbers slot on the spell sheet, which for a heal is what it puts BACK rather than
	## what it takes off. Null actor is answered in the spell's own terms for the same reason
	## the Firebolt does — the spell is described in town, where there is nobody to measure.
	if actor == null:
		return "power + %d HP" % HEAL_BONUS
	return "%d HP" % [actor.get_spell_power() + HEAL_BONUS]


func execute(actor, target) -> void:
	## The caster gestures; the RECIPIENT blooms and makes the noise. Not awaited, unlike the
	## Firebolt: there is nothing to fly, and Combatant.heal has already put the hit points back
	## by the time this returns — the animation and the motes are the receipt, not the deed.
	if target == null or not is_instance_valid(target):
		return
	# Checked before the mana goes, so a cast that could not do anything costs nothing.
	if target.hp >= target.max_hp:
		actor._show_action_text("Already whole")
		return
	# spend_mana is the affordability check and the payment in one, so this cannot fire on an
	# empty pool even if something reached execute without asking can_use.
	if not actor.spend_mana(MANA_COST):
		actor._show_action_text("Not enough mana!")
		return
	var amount: int = actor.get_spell_power() + HEAL_BONUS
	actor._play_attack_anim("cast", "holding-both-shoot")
	actor._show_action_text("Heal!  %d mana left" % actor.mana)
	# gesture = false: the recipient does not mime drinking a potion. A mended ally stands there
	# while the light gathers on them, and the cast above is the only gesture the spell needs.
	target.heal(amount, false)


func get_cursor_icon(_actor, _target) -> String:
	return CURSOR_HEAL
