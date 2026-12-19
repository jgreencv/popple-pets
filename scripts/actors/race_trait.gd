class_name RaceTrait
extends SocketOverlay
## The race's silhouette pieces on the shared hero sheet (v06): Sagiri crown plumes and eye stripe, Rillkin ears,
## whiskers and tail, Iwabe moss and rope belt, Yomayu antennae, ruff and wing-cloak. Hunfolk has none.
## Art: assets/sprites/v06/race_traits.png (assets_src/v06/gen_race_traits.py). Placement: body sockets.
## Height and build differences (tall Sagiri, small Rillkin, wide Iwabe) are NOT possible as overlays.

const ATLAS := "res://data/visuals/race_traits.json"


## True if `race_id` has trait art for this hero on this sprite set.
static func available(set_id: String, hero: String, race_id: String) -> bool:
	if not SocketOverlay.has_sockets(set_id):
		return false
	var kit: Variant = (SocketOverlay.read_json(ATLAS).get("kits", {}) as Dictionary).get(race_id)
	return kit is Dictionary and (kit as Dictionary).has(hero)


## v0.6.1 races: true if this set shows the race at all, drawn into a baked race sheet (SpriteSet.traits_baked, no
## overlay needed) or by this overlay. HeroLook.has_trait uses it to hide the floating race tag.
static func shows_race(sv: SpriteSet, hero: String, race_id: String) -> bool:
	if sv == null:
		return false
	return sv.traits_baked or available(String(sv.id), hero, race_id)


func show_race(p_body: AnimatedSprite2D, set_id: String, hero: String, race_id: String) -> void:
	bind(p_body, set_id, hero, ATLAS, race_id, 3)
