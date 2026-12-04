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
