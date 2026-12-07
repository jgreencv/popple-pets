class_name CalmChoice
extends RefCounted
## v0.6.1 patch (Jerome's note 1): a weakened wild Popple is READY for a Light Contract, and the player chooses:
##   offer   - Space / ACT / tap, the normal timed contract (ContractWindow rules, untouched);
##   walk    - walk away: past walk_away_px for walk_away_time seconds the window closes early and it recovers;
##   finish  - attack it again (after a short grace so a combo already in flight doesn't do it by accident): it
##             faints and slips away, and the area respawns it later (the Froggle tutorial brings its Froggle back).
## Pure rules; numbers in data/combat_feel.json "calm"; tests in tests/core/test_live_combat_dash.gd.

const GROUP := &"calm_wilds"


static func cfg() -> Dictionary:
	return CombatFeel.section("calm")


## A hit can finish a calm Popple once the grace has passed and no contract is being drawn.
static func can_finish(down_t: float, in_contract: bool) -> bool:
	return not in_contract and down_t >= CombatFeel.num(cfg(), "finish_grace", 0.8)


## Walk-away timer: returns the new timer, or -1.0 once the player has been far enough for long enough.
static func walk_step(t: float, dist: float, delta: float) -> float:
	var c := cfg()
	if dist < CombatFeel.num(c, "walk_away_px", 220.0):
		return 0.0
	t += delta
	return -1.0 if t >= CombatFeel.num(c, "walk_away_time", 1.5) else t


## The READY cue's vertical bob (pixels) at time t.
static func bob(t: float) -> float:
	return roundf(sin(t * 4.0) * CombatFeel.num(cfg(), "cue_bob_px", 2.0))
