# v0.4b structure change: class paths

Source: Jerome's voice memo "Images Aesthetic" (Dec 4, 2026). The transcript is in `/mnt/project-files/make-believe/transcripts/2026-12-04-popple-class-structure.md` and `ledger/FEEDBACK.md` in the Popple Pets project folder.

## What changed

| Before (v0.3 / v0.4a) | Now (v0.4b) |
|---|---|
| Creation: race, then a class from the race's list (15 classes, tiers "base" / "advanced") | Creation: race, then one of **3 paths**, then (Sword Master only) a **main weapon**. Every race can take every path. |
| 6 base classes were start choices | The 6 v0.3 base classes are now **branch** classes (`tier = "branch"`). The 9 advanced classes stay `advanced`. Each class now has `path`. |
| `ClassData.tier`: base, advanced | adds `path` and `branch`. New fields: `path`, `weapon`. |
| Class affinity: race list only | Path classes (and new branches with no race list) are open to all races. Their affinity is `ClassRules.path_affinity()`: strong if the race is strong on any class under that path, normal if it can take one, otherwise flex (0.90 output). |
| Skill board: 5 cards (3 + Lv 6 + Lv 9) | Six cards: Covenant Bloom joins every class at Lv 60. By Lv 9 the board still holds 5. |
| Save v4 | Save **v5** adds `"path"`. |
| Packs: one fixed tuning | `combat_tuning.json` gains `ai_tiers`. Tier 2 starts at hero Lv 60. |

## Mapping: v0.3 classes to paths

- **Sword Master**: Swordsman, Archer, Brawler, Tinker, Banner Knight, Wave Duelist, Reedlancer, Spring Monk, Ferrywright. New: Blade Master.
- **Light Bearer**: Wizard, Ink Sage, Storm Caller. New: Lumen Lancer.
- **Beast Tamer**: Tender, Lantern Warden, Saddle Knight.

These are proposals. Jerome may move a branch to another path.

## Save migration

- v0.3 and v0.4a saves keep their class. Every old class still exists as a branch, so skills, loadouts and evolution progress are untouched. The path is worked out from the class when the save loads, and written out on the next save.
- A save whose class id no longer exists falls back to the hero's v0.2 class (boy Swordsman, girl Wizard).
- Tested in `tests/save/test_save.tscn` (v0.4a save in, v5 save out, v0.4b round trip).

## Names to confirm (working names)

Sword Master (the memo says "we have to come up with a better name" than mechanic), Blade Master, Lumen Lancer, Covenant Bloom (from COMBAT-v0.2), Bond Stack, Sic 'Em, and the skill names.
