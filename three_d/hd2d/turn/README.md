# Popple Pets turn-based battle (HD-2D, first pass)

FFTA on the GBA for the field, Dofus for the turn, Kingdom Hearts Re:Chain of Memories for the flow (chained skills
without cards), in the HD-2D world. See `docs/changes/turn-based-hd2d.md`.

**Play:** open `three_d/hd2d/turn/tb_battle.tscn`, F6. Before the first turn press I for the team menu, any key to begin.

| Key | Does |
|---|---|
| mouse / arrows + Enter | move (blue cells), or cast on a target |
| 1-4 | pick a skill (its range shows; hover shows the damage) |
| Esc | back to moving |
| Space | end the turn |
| Q / E | turn the camera a quarter |
| I | team menu (gear before the first turn; read-only in the fight) |
| D | Divinity, when the gauge is full and a tower is cleared |
| F2 | let the battle play itself |

Team menu: W/S row, A/D change the item, Q/E member, Tab next tab, Esc close.

**Args:** `-- --test` (rule checks, exit code), `-- --film` (captioned demo), `-- --shots=DIR`,
`-- --dojo=ironcrest --fight=hall_1 --level=8` (a dojo fight scaled to the player's level; halls 1-4 and challenges
1-6, on four boards in `data/combat/boards/`). A fast dry run of a film: `godot --headless --fixed-fps 30 ... -- --film`.

| File | Does |
|---|---|
| `tb_rules.gd` | Board, MP moves with Jump, targeting and sight, skill shapes, knockback and falls, CT order. No nodes. |
| `tb_board_view.gd` | The 3D board: terraces with the town tiles, stone steps, water, prop cards, overlay marks, picking. |
| `tb_actor.gd` | One unit: pixel sprite turned to the camera, team ring, HP bar, walk / leap / lunge / knockback / faint. |
| `tb_hud.gd` | Turn order, Dofus cast bar (AP and MP pips, skills with AP cost), chain strip, Divinity gauge, showcase, skill name plate. Drawn in the shared `HD2DUI` look (navy plates, gold hairlines, fine type), as the part one dialogue box and HUD. |
| `tb_team_menu.gd` | FFTA team menu: members, Equip / Skills / Status. Gear sets AP, MP and Jump. |
| `tb_battle.gd` | The battle: turns, input, casting, chains and fusions, Divinity, AI, film, shots and checks. |

Shared with the action lane: `scripts/core/combat/` and `data/combat/`.
