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
