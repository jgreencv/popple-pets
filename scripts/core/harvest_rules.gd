class_name HarvestRules
extends RefCounted
## v0.5 Harvest Market v1 (docs/ROADMAP-v0.5.md step 10; data/harvest.json). Pure, node-free, unit tested.
## You send up to 3 Popples to a resource site (a quarry, tea terraces, fish weirs ...). They travel, work and
## come back with goods; you sell the goods at your stall in the region's Harvest Market.
##   Affinity: each job favours some elements (fire and earth mine, plant picks, water fishes, wind and bug catch
##             insects) plus the Popple's own life skill. Fliers and horses stay mounts and never work.
##   Timers:   run on Game.play_time (saved), so an expedition survives save and load and pauses with the game.
##   Returns:  rolled at collect time from a seed stored at dispatch, so a reload never re-rolls the haul.
##   Unlock:   the region's "harvest" block in data/regions.json (Hunto: after 3 of its 4 dojos), or the debug flag.
## The live state is HarvestRules.State (Game.harvest_state); Game moves the Popples out of and back into the party.

const PATH := "res://data/harvest.json"
const DEBUG_FLAG := "harvest_debug_unlock"  ## in Game.flags: force-unlock for testing (F6 in the field)
const RARITY_COMMON := 0
const RARITY_FINE := 1
const RARITY_RARE := 2

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {}
	return _data


static func rules() -> Dictionary:
	return data().get("rules", {})


static func num(key: String, fallback: float = 0.0) -> float:
	return float(rules().get(key, fallback))


static func max_workers() -> int:
	return int(num("max_workers", 3))


static func sites(region_id: String = "") -> Array:
	var out: Array = []
	for s in data().get("sites", []):
		if region_id == "" or String(s.get("region", "")) == region_id:
			out.append(s)
	return out


static func site(id: String) -> Dictionary:
	for s in data().get("sites", []):
		if String(s.get("id", "")) == id:
			return s
	return {}


static func job(id: String) -> Dictionary:
	return data().get("jobs", {}).get(id, {})


static func good(id: String) -> Dictionary:
	return data().get("goods", {}).get(id, {})


static func good_name(id: String) -> String:
	return String(good(id).get("name", id.capitalize()))


static func rarities() -> Array:
	return data().get("rarities", [])


static func rarity_name(r: int) -> String:
	var rs := rarities()
	return String(rs[r].get("name", "")) if r >= 0 and r < rs.size() else ""


static func rarity_mult(r: int) -> float:
	var rs := rarities()
	return float(rs[r].get("mult", 1.0)) if r >= 0 and r < rs.size() else 1.0


static func market(region_id: String) -> Dictionary:
	return data().get("markets", {}).get(region_id, {})


# ---------- unlock (data/regions.json) ----------

## The region's harvest block: {unlock_dojos, unlock_town, market_town}.
static func region_rule(region_id: String) -> Dictionary:
	return Regions.get_region(region_id).get("harvest", {})


## Harvest and the Market open once the region's `unlock_dojos` badges are earned (Hunto: 3), or by the debug flag.
static func is_unlocked(region_id: String, beaten: PackedStringArray, flags: PackedStringArray = PackedStringArray()) -> bool:
	if flags.has(DEBUG_FLAG):
		return true
	var rr := region_rule(region_id)
	if rr.is_empty():
		return false
	return Regions.badges(region_id, beaten) >= int(rr.get("unlock_dojos", 3))


## "Opens after the 3rd Hunto dojo seal (1 / 3)."
static func unlock_text(region_id: String, beaten: PackedStringArray = PackedStringArray()) -> String:
	var rr := region_rule(region_id)
	if rr.is_empty():
		return "Not in this region yet."
	var n := int(rr.get("unlock_dojos", 3))
	return "Opens after the %s %s dojo seal (%d / %d)." % [_ordinal(n), String(Regions.get_region(region_id).get("name", region_id)),
		mini(n, Regions.badges(region_id, beaten)), n]


static func _ordinal(n: int) -> String:
	return {1: "1st", 2: "2nd", 3: "3rd"}.get(n, "%dth" % n)


# ---------- affinity ----------

static func _life_skill(sp: PoppleSpecies) -> String:
	return String(sp.field_skill.life_skill) if sp != null and sp.field_skill != null else ""


## Fliers and horses stay mounts (rules.no_work); everyone else can take a job.
static func can_work(sp: PoppleSpecies) -> bool:
	if sp == null:
		return false
	var nw: Dictionary = rules().get("no_work", {})
	if (nw.get("species", []) as Array).has(String(sp.id)):
		return false
	return not (nw.get("life_skills", []) as Array).has(_life_skill(sp))


static func is_bug(sp: PoppleSpecies) -> bool:
	return sp != null and (rules().get("bug_species", {}).get("species", []) as Array).has(String(sp.id))


## How well a species fits a job, 0 .. 1.25: the best of its elements (and "bug") in the job's table, plus the
## life-skill bonus when its own life skill fits.
static func affinity(sp: PoppleSpecies, job_id: String) -> float:
	if not can_work(sp):
		return 0.0
	var j := job(job_id)
	var table: Dictionary = j.get("elements", {})
	var best := 0.0
	for el in sp.elements:
		best = maxf(best, float(table.get(Elements.name_of(el).to_lower(), 0.0)))
	if is_bug(sp):
		best = maxf(best, float(table.get("bug", 0.0)))
	if (j.get("life_skills", []) as Array).has(_life_skill(sp)):
		best += num("life_skill_bonus", 0.25)
	return minf(best, 1.25)


static func affinity_label(a: float) -> String:
	if a >= 1.0:
		return "great"
	if a >= 0.6:
		return "good"
	if a > 0.0:
		return "fair"
	return "poor"


## A crew of worker snapshots [{species, bond, knowledge}] -> {affinity (avg), speed (avg work speed)}.
static func crew(site_d: Dictionary, workers: Array) -> Dictionary:
	if workers.is_empty():
		return {"affinity": 0.0, "speed": 1.0}
	var a := 0.0
	var s := 0.0
	for w in workers:
		a += affinity(w["species"], String(site_d.get("job", "")))
		s += Contract.work_speed(float(w.get("bond", 50.0)))
	return {"affinity": a / workers.size(), "speed": s / workers.size()}


## Seconds for the whole trip: out and back plus the work, faster with affinity, slower with a low bond.
static func duration(site_d: Dictionary, workers: Array) -> float:
	var c := crew(site_d, workers)
	var travel := 2.0 * float(site_d.get("distance", 1)) * num("travel_sec_per_step", 20.0)
	var work := float(site_d.get("work_sec", 60.0)) / (1.0 + num("affinity_speed", 0.5) * float(c["affinity"]))
	return (travel + work) / maxf(0.1, float(c["speed"]))


## A Popple as a worker snapshot (what the rolls read). `knowledge` 0..100 from Game.knowledge.
static func snapshot(p: Popple, knowledge: int = 0) -> Dictionary:
	return {"species": p.species, "bond": p.bond, "knowledge": knowledge}


## Items one worker brings back (before rarity).
static func worker_yield(site_d: Dictionary, w: Dictionary) -> int:
	var a := affinity(w["species"], String(site_d.get("job", "")))
	var n := float(site_d.get("base_yield", 2)) * (0.5 + a) * Contract.work_speed(float(w.get("bond", 50.0)))
	return maxi(int(num("yield_min", 1)), int(round(n)))


## Chances for one item: {fine, rare}.
static func rarity_chances(site_d: Dictionary, w: Dictionary) -> Dictionary:
	var a := affinity(w["species"], String(site_d.get("job", "")))
	var b := float(w.get("bond", 0.0)) / 100.0
	var k := float(w.get("knowledge", 0)) / 100.0
	var rare := num("rare_base") + num("rare_affinity") * a + num("rare_bond") * b + num("rare_knowledge") * k
	var fine := num("fine_base") + num("fine_affinity") * a + num("fine_bond") * b
	return {"fine": clampf(fine, 0.0, 1.0), "rare": clampf(rare, 0.0, 1.0)}


## The haul: {good_id: [common, fine, rare]}. Deterministic for a seed.
static func roll_returns(site_d: Dictionary, workers: Array, seed_v: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var out: Dictionary = {}
	var ys: Array = site_d.get("yields", [])
	var total := 0.0
	for y in ys:
		total += float(y.get("weight", 1))
	if ys.is_empty() or total <= 0.0:
		return out
	for w in workers:
		var ch := rarity_chances(site_d, w)
		for i in worker_yield(site_d, w):
			var roll := rng.randf() * total
			var g := String(ys[0]["good"])
			for y in ys:
				roll -= float(y.get("weight", 1))
				if roll <= 0.0:
					g = String(y["good"])
					break
			var r := rng.randf()
			var tier := RARITY_RARE if r < float(ch["rare"]) else (RARITY_FINE if r < float(ch["rare"]) + float(ch["fine"]) else RARITY_COMMON)
			if not out.has(g):
				out[g] = [0, 0, 0]
			out[g][tier] += 1
	return out


# ---------- market ----------

## True when any site in the region yields the good.
static func produced_in(good_id: String, region_id: String) -> bool:
	for s in sites(region_id):
		for y in s.get("yields", []):
			if String(y.get("good", "")) == good_id:
				return true
	return false


## The rare-in-region bonus: foreign goods (no site in the region) or goods the region lists as scarce.
static func scarcity_bonus(good_id: String, region_id: String) -> float:
	if not produced_in(good_id, region_id):
		return num("foreign_bonus", 0.6)
	if (market(region_id).get("scarce", []) as Array).has(good_id):
		return num("scarce_bonus", 0.35)
	return 0.0


## Petals for one item at the region's Harvest Market.
static func price(good_id: String, rarity: int, region_id: String) -> int:
	var base := float(good(good_id).get("base", 1))
	var m := float(market(region_id).get("price_mult", 1.0))
	return maxi(1, int(round(base * rarity_mult(rarity) * m * (1.0 + scarcity_bonus(good_id, region_id)))))


## Why a dispatch is refused ("" = allowed). `party_left` = party members that would stay with you.
static func dispatch_error(state: State, site_id: String, popples: Array, slots: int, party_left: int) -> String:
	var s := site(site_id)
	if s.is_empty():
		return "No such site."
	if popples.is_empty():
		return "Pick at least one Popple."
	if popples.size() > max_workers():
		return "Up to %d Popples per site." % max_workers()
	if state.busy(site_id):
		return "A crew is already working there."
	if state.expeditions.size() >= slots:
		return "All %d crews are out." % slots
	for p in popples:
		if not can_work((p as Popple).species):
			return "%s is a mount, not a worker." % (p as Popple).display_name()
	if party_left < 1:
		return "Keep at least one Popple with you."
	return ""


## The live Harvest: expeditions out, goods in the storehouse, market totals. Saved as Game's "harvest" block.
class State:
	extends RefCounted
	## [{site, workers: Array[Popple], start, duration, seed, knowledge: {species: k}}]
	var expeditions: Array = []
	var goods: Dictionary = {}  ## good_id -> [common, fine, rare]
	var sold := 0
	var earned := 0

	func busy(site_id: String) -> bool:
		for e in expeditions:
			if String(e["site"]) == site_id:
				return true
		return false

	func expedition_at(site_id: String) -> int:
		for i in expeditions.size():
			if String(expeditions[i]["site"]) == site_id:
				return i
		return -1

	## Sends the crew (Popples already taken out of the party by the caller). `knowledge`: species -> 0..100.
	func dispatch(site_id: String, popples: Array, now: float, seed_v: int, knowledge: Dictionary = {}) -> Dictionary:
		var s := HarvestRules.site(site_id)
		var snaps: Array = []
		var kn: Dictionary = {}
		for p in popples:
			var sid := String((p as Popple).species.id)
			kn[sid] = int(knowledge.get(sid, 0))
			snaps.append(HarvestRules.snapshot(p, kn[sid]))
		var e := {"site": site_id, "workers": popples.duplicate(), "start": now, "duration": HarvestRules.duration(s, snaps),
			"seed": seed_v, "knowledge": kn}
		expeditions.append(e)
		return e

	func remaining(i: int, now: float) -> float:
		if i < 0 or i >= expeditions.size():
			return 0.0
		var e: Dictionary = expeditions[i]
		return maxf(0.0, float(e["start"]) + float(e["duration"]) - now)

	func is_done(i: int, now: float) -> bool:
		return i >= 0 and i < expeditions.size() and remaining(i, now) <= 0.0

	func progress(i: int, now: float) -> float:
		if i < 0 or i >= expeditions.size():
			return 0.0
		var d := float(expeditions[i]["duration"])
		return 1.0 if d <= 0.0 else clampf((now - float(expeditions[i]["start"])) / d, 0.0, 1.0)

	## The haul an expedition will bring (same seed, same answer).
	func haul(i: int) -> Dictionary:
		var e: Dictionary = expeditions[i]
		var s := HarvestRules.site(String(e["site"]))
		var snaps: Array = []
		for p in e["workers"]:
			snaps.append(HarvestRules.snapshot(p, int(e["knowledge"].get(String((p as Popple).species.id), 0))))
		return HarvestRules.roll_returns(s, snaps, int(e["seed"]))

	## Brings a finished crew home: adds the haul to the storehouse, gives the workers bond, removes the expedition.
	## Returns {goods, workers: Array[Popple], site} or {} when it is not back yet.
	func collect(i: int, now: float) -> Dictionary:
		if not is_done(i, now):
			return {}
		var got := haul(i)
		add_goods(got)
		var e: Dictionary = expeditions[i]
		expeditions.remove_at(i)
		for p in e["workers"]:
			(p as Popple).add_bond(HarvestRules.num("bond_on_return", 2.0))
		return {"goods": got, "workers": e["workers"], "site": e["site"]}

	## Debug: finish every expedition now.
	func rush(now: float) -> void:
		for e in expeditions:
			e["start"] = now - float(e["duration"])

	func add_goods(g: Dictionary) -> void:
		for id in g:
			if not goods.has(id):
				goods[id] = [0, 0, 0]
			for r in 3:
				goods[id][r] = int(goods[id][r]) + int(g[id][r])

	func count(id: String, rarity: int = -1) -> int:
		if not goods.has(id):
			return 0
		if rarity >= 0:
			return int(goods[id][rarity])
		return int(goods[id][0]) + int(goods[id][1]) + int(goods[id][2])

	func total_items() -> int:
		var n := 0
		for id in goods:
			n += count(id)
		return n

	## Sells up to `n` of a good at one rarity in a region. Returns the petals earned (0 = nothing sold).
	func sell(id: String, rarity: int, n: int, region_id: String) -> int:
		var k := mini(n, count(id, rarity))
		if k <= 0:
			return 0
		goods[id][rarity] = int(goods[id][rarity]) - k
		if count(id) <= 0:
			goods.erase(id)
		var pet := k * HarvestRules.price(id, rarity, region_id)
		sold += k
		earned += pet
		return pet

	## Value of everything in the storehouse at a region's prices.
	func value(region_id: String) -> int:
		var v := 0
		for id in goods:
			for r in 3:
				v += count(id, r) * HarvestRules.price(id, r, region_id)
		return v

	func to_dict() -> Dictionary:
		var ex: Array = []
		for e in expeditions:
			ex.append({"site": e["site"], "workers": (e["workers"] as Array).map(func(p: Popple) -> Dictionary: return p.to_dict()),
				"start": e["start"], "duration": e["duration"], "seed": e["seed"], "knowledge": (e["knowledge"] as Dictionary).duplicate()})
		var g: Dictionary = {}
		for id in goods:
			g[id] = (goods[id] as Array).duplicate()
		return {"expeditions": ex, "goods": g, "sold": sold, "earned": earned}

	static func from_dict(d: Dictionary, db: SpeciesDB) -> State:
		var st := State.new()
		for ed in d.get("expeditions", []):
			if not ed is Dictionary or HarvestRules.site(String(ed.get("site", ""))).is_empty():
				continue
			var ws: Array = []
			for pd in ed.get("workers", []):
				var p := Popple.from_dict(pd, db)
				if p:
					ws.append(p)
			if ws.is_empty():
				continue
			var kn: Dictionary = {}
			var kd: Dictionary = ed.get("knowledge", {})
			for k in kd:
				kn[String(k)] = int(kd[k])
			st.expeditions.append({"site": String(ed["site"]), "workers": ws, "start": float(ed.get("start", 0.0)),
				"duration": float(ed.get("duration", 60.0)), "seed": int(ed.get("seed", 0)), "knowledge": kn})
		var gd: Dictionary = d.get("goods", {})
		for id in gd:
			var a: Array = gd[id] if gd[id] is Array else []
			if a.size() == 3 and not HarvestRules.good(String(id)).is_empty():
				st.goods[String(id)] = [int(a[0]), int(a[1]), int(a[2])]
		st.sold = int(d.get("sold", 0))
		st.earned = int(d.get("earned", 0))
		return st
