# v0.6.1 patch: live combat lane (Jerome's patch notes 1 and 4)

## Note 1: the choice at a calm wild Popple
A weakened wild Popple no longer just waits out the window. It shows a bobbing **READY** tag (with a sparkle)
over the contract ring, and the toast and the contract card say the three choices:
- **Offer**: Space / ACT / tap, the normal timed Light Contract (ContractWindow rules and Game.complete_contract
  untouched).
- **Walk away**: go about 220 px away for about 1.5 s and the window closes early. It recovers and keeps its
  distance for a moment ("You let the wild X be").
- **Finish it**: attack it again. After a 0.8 s grace (so a combo already swinging doesn't finish it by accident)
  it faints and slips away; the area respawns it later. In the Froggle tutorial the tutorial already brings its
  Froggle back, and a successful contract still fires world.contract.finished.

Files: scripts/core/calm_choice.gd (rules), scripts/actors/wild_popple.gd (finish_off, walk away, READY cue, group
`calm_wilds`), scripts/actors/hero.gd hit_area, scripts/ui/contract_prompt.gd (one line), data/combat_feel.json
`calm` (walk_away_px, walk_away_time, finish_grace, cue_bob_px).

## Note 4: the dash has its own key
- Every class has a dash on **R** (new input action `dash_skill`; no pad button yet, every pad button is taken).
  It is the class's movement skill from its starting kit (Blade Master Red Line, Sword Master sword Iron Lunge,
  spear Vault Step, bow Roll Shot, Light Bearer Propulse...), or the shared **Quick Dash** for classes without one
  (Wizard, Beast Tamer, Banner Knight, Ferrywright, Ink Sage, Lantern Warden, Spring Monk, Tender, Tinker).
- The dash leaves the Q / E / F loadout, so **E goes back to a normal class skill**. Old saves with the dash on E
  drop it and refill the slot (usually the race skill). The dash can't be dragged into Q / E / F.
- **Cooldown shortens every level**: dash cooldown x max(0.45, 1 - 0.015 x (level - 1)), so it is a little faster
  each level up and reaches the floor (45%) around Lv 38.
- On screen: a smaller R tile left of the Q / E / F strip; on touch a smaller DASH button just outside the arc,
  left of DODGE and Q. Both show the cooldown. The Controls overlay (H) lists it.
- The dash also cancels an attack chain like a skill does. In dojo (turn-based) battles the loadout is still
  Q / E / F only.

Files: scripts/core/dash_slot.gd, data/skills/quick_dash.tres, data/combat_feel.json `dash`, scripts/autoload/
game_state.gd (default_loadout, slot_skills, dash_cooldown, skill(3)), scripts/actors/hero.gd (skill_cd has 4
entries, slot 3 = dash), scripts/ui/hud.gd, scripts/ui/touch_controls.gd, scripts/ui/controls_overlay.gd,
project.godot + tools/setup_input.gd.

## Tests
tests/core/test_live_combat_dash.gd (every class has a dash that isn't in Q / E / F, cooldown curve, calm
choice rules), tests/save/test_save.gd `_v061_dash_tests` (old save drops the E dash, Quick Dash fallback, level
cooldown). Ran: core, save, lc_hero, lc_world, lc_mobile, froggle, froggle_touch.
