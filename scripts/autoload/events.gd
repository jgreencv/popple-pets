extends Node
## Global signal bus. Emit from anywhere, listen from anywhere; keeps scenes decoupled.

signal hero_chosen(hero: String)
signal battle_requested(encounter_id: StringName)
signal battle_finished(won: bool)
## Spawn a floating damage number in the current scene (world position).
signal damage_number(world_pos: Vector2, amount: int, color: Color)
signal enemy_defeated(species_id: StringName, world_pos: Vector2)
signal player_hurt(amount: int)
signal toast(text: String)
signal saved
## A hero skill fired in the field: slot 0..2, its cooldown in seconds.
signal skill_used(slot: int, cooldown: float)
## Show any queued level-up cards (Game.pending_levelups).
signal levelups_ready
## Resonance Gear: an element's Resonance changed (new total), a stage was reached, the equipped set changed.
signal resonance_gained(element: int, total: float)
signal resonance_stage_up(element: int, stage: int)
signal gear_changed
## v0.4: a skill became ready to evolve (Scroll > Skills), a skill evolved, the active loadout changed.
signal skill_ready(id: StringName)
signal skill_evolved(id: StringName, stage: int)
signal loadout_changed
## v0.4a: a combo fired (Combo table id), the camera should shake (strength in px).
signal combo(id: String, name: String)
signal shake(strength: float)
## v0.4 mounts: mounted (mount id) / dismounted (mount id).
signal mounted(id: String)
signal dismounted(id: String)
## v0.5 lane C: a Popple evolved (uid, old species id, new species id).
signal popple_evolved(uid: int, from_id: StringName, to_id: StringName)
# --- v0.6 environment ---
## The hero arrived in an area (area id, the area they came from or "").
signal area_entered(area_id: String, from_id: String)
# v0.6 nav: the hero's worn equipment changed (Menu > Hero > Showcase, or a Lv 36 / 60 grant).
signal equipment_changed
