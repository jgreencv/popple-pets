class_name HeroTier
extends RefCounted
## v0.6 hero look tiers (Jerome, Dec 5): A clean-up from Lv 1, B adventure refit from Lv 36, C hero-forward from
## Lv 60. The single read point for "which look is the hero in" (NAV-SPEC section 7). Pure, no autoloads.
## The class-paths thread owns hero_visual.gd; when it exposes its own tier, look_tier forwards to it.
## Lockups: assets/ui/lockups/{zeke,mika}_{a,b,c}_{front,side,back}.png, pre-scaled by the designer on a shared
## 140x316 px canvas with the feet at (74, 306); thumbs {hero}_{tier}_thumb.png are 44x86 px, feet (23, 78).

const TIER_B_LEVEL := 36  ## mirrors HeroVisual.LOOK_TIER_LEVELS[1] (tests check they agree)
const TIER_C_LEVEL := 60  ## mirrors HeroVisual.LOOK_TIER_LEVELS[2]
const VIEWS := ["front", "side", "back"]
const LOCKUP_DIR := "res://assets/ui/lockups/"
const CANVAS := Vector2(140, 316)  ## lockup canvas, base pixels
const FEET := Vector2(74, 306)
const THUMB_CANVAS := Vector2(44, 86)
const THUMB_FEET := Vector2(23, 78)


## 0 = A clean-up (< 36), 1 = B adventure refit (36-59), 2 = C hero-forward (>= 60).
## Forwards to the class paths lane's HeroVisual.look_tier (1..3, LOOK_TIER_LEVELS), the one source of the levels.
static func look_tier(level: int) -> int:
	return clampi(HeroVisual.look_tier(level) - 1, 0, 2)


static func tier_letter(tier: int) -> String:
	return ["a", "b", "c"][clampi(tier, 0, 2)]


static func tier_name(tier: int) -> String:
	return ["Clean-up", "Adventure refit", "Hero-forward"][clampi(tier, 0, 2)]


## The level of the next look tier, or -1 at tier C.
static func next_tier_level(level: int) -> int:
	var t := look_tier(level)
	if t >= 2:
		return -1
	return HeroVisual.look_tier_min_level(t + 2)


## The tier strip caption: "Adventure refit at Lv 36", "Hero-forward at Lv 60", "Hero-forward reached".
static func caption(level: int) -> String:
	var nx := next_tier_level(level)
	if nx < 0:
		return "Hero-forward reached"
	return "%s at Lv %d" % [tier_name(look_tier(nx)), nx]


## Game hero id ("boy" / "girl") to the lockup set ("zeke" / "mika"). Shown regardless of path for now.
static func lockup_hero(hero: String) -> String:
	return "mika" if hero == "girl" or hero == "mika" else "zeke"


## "res://assets/ui/lockups/zeke_c_front.png". Views: front / side / back.
static func lockup_path(hero: String, tier: int, view: String = "front") -> String:
	var v := view if view in VIEWS else "front"
	return "%s%s_%s_%s.png" % [LOCKUP_DIR, lockup_hero(hero), tier_letter(tier), v]


static func thumb_path(hero: String, tier: int) -> String:
	return "%s%s_%s_thumb.png" % [LOCKUP_DIR, lockup_hero(hero), tier_letter(tier)]
