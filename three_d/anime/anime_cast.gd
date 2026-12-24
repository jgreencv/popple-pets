class_name AnimeCast
extends RefCounted
## Dec 21 (Jerome, Dec 20: "full animations of every one of the characters ... when we have cutscenes, we want to use
## that picture for talking"): the anime talking portraits. Each speaker has a set of 480x480 busts cut from one
## expression sheet and one mouth sheet (assets/anime/busts/<who>_<frame>.webp):
##   expressions: neutral smile laugh surprised serious worried determined sad
##   talking:     m_closed m_half m_open m_blink (calm)   s_closed s_half s_open s_blink (smiling)
## A line can name a mood as its third field: ["Taiga", "...", "smile"]. Calm and smile moods flap the mouth while
## the line types (closed, half, open, on twos) and blink now and then; any other mood holds its expression drawing.
## Lip movement only, no lip sync: full lip sync is kept for the big story beats (data/story/hunto/anime_cuts.json).

const DIR := "res://assets/anime/busts/"
## Story speaker names (any case) to bust sets. "You" is the hero: the boy or girl default until the layered
## creator bust lands (docs: ALIGNMENT PP-S30).
const WHO := {
	"suzu": "suzu", "taiga": "taiga", "lyra": "lyra", "lantern keeper": "lk", "zeke": "zeke",
	"ollo": "ollo", "bram": "bram", "sora": "sora", "mika": "girl", "ren": "ren",
}
## An outfit the busts wear for a stretch of story, e.g. "school" in Kaiolu Bay before the crossing (PP-S137):
## <key>_school_<frame>.webp is used where it exists, and the usual bust everywhere else.
static var outfit := ""
const MOODS := ["neutral", "smile", "laugh", "surprised", "serious", "worried", "determined", "sad"]

static var _cache := {}


## The bust set key for a speaker, or "" when the speaker has none (narration, side characters without art yet).
static func key_for(speaker: String, hero_girl := false) -> String:
	var s := speaker.strip_edges().to_lower()
	var k := ("girl" if hero_girl else "sora") if (s == "you" or s == "{hero}") else String(WHO.get(s, ""))
	if k != "" and outfit != "" and has_set(k + "_" + outfit):
		return k + "_" + outfit
	return k


static func has_set(key: String) -> bool:
	return key != "" and ResourceLoader.exists(DIR + key + "_m_closed.webp")


static func frame(key: String, name: String) -> Texture2D:
	var p := DIR + key + "_" + name + ".webp"
	if _cache.has(p):
		return _cache[p]
	var t: Texture2D = null
	if ResourceLoader.exists(p):
		t = load(p)
	_cache[p] = t
	return t
