class_name Roster
extends RefCounted
## Roster and party caps (Jerome, Dec 17), shared combat core. Data: data/roster.json.
## roster = {main: master id, masters: [{id, name, race, path, region}], regions_reached: [region ids]}
## Turn-based: up to 3 masters + 3 Popples on the field. Action: 1 master + 3 Popples. Masters per fight also
## grow with regions reached (1 in Hunto, 2 in region 2, 3 after).

const PATH := "res://data/roster.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		_data = v if v is Dictionary else {}
	return _data


static func start_race() -> String:
	return String(data().get("start_race", "hunfolk"))


static func region(id: String) -> Dictionary:
	for r in data().get("regions", []):
		if String(r.get("id", "")) == id:
			return r
	return {}


## A new roster: the player's own master (start race), in Hunto.
static func new_roster(main_master: Dictionary) -> Dictionary:
	var m := main_master.duplicate()
	m["race"] = String(m.get("race", start_race()))
	m["region"] = "hunto"
	return {"main": String(m.get("id", "you")), "masters": [m], "regions_reached": ["hunto"]}


## Recruited masters per region (the player's own master does not count).
static func recruited_in(roster: Dictionary, region_id: String) -> int:
	var n := 0
	for m in roster.get("masters", []):
		if String(m.get("region", "")) == region_id and String(m.get("id", "")) != String(roster.get("main_start", roster.get("main", ""))):
			n += 1
	return n


## Recruit one master from a region the party has reached, of that region's race (TBD races accept any).
static func can_recruit(roster: Dictionary, region_id: String, master: Dictionary) -> bool:
	var r := region(region_id)
	if r.is_empty() or not (roster.get("regions_reached", []) as Array).has(region_id):
		return false
	var own := 1 if region_id == "hunto" else 0  # the player's own Hunto master is not a recruit
	var here := 0
	for m in roster.get("masters", []):
		if String(m.get("region", "")) == region_id:
			here += 1
	if here - own >= int(r.get("recruit", 1)):
		return false
	var race := String(r.get("race", "TBD"))
	return race == "TBD" or String(master.get("race", "")) == race


static func recruit(roster: Dictionary, region_id: String, master: Dictionary) -> bool:
	if not can_recruit(roster, region_id, master):
		return false
	var m := master.duplicate()
	m["region"] = region_id
	(roster["masters"] as Array).append(m)
	return true


## Swap the main character to any recruited master.
static func set_main(roster: Dictionary, master_id: String) -> bool:
	for m in roster.get("masters", []):
		if String(m.get("id", "")) == master_id:
			roster["main"] = master_id
			return true
	return false


## Masters allowed in one fight: by the furthest region reached, then by mode, then by how many you have.
static func masters_in_fight(roster: Dictionary, mode: String) -> int:
	var by_region := 1
	for rid in roster.get("regions_reached", []):
		by_region = maxi(by_region, int(region(String(rid)).get("masters_in_fight", 1)))
	var caps: Dictionary = data().get("caps", {})
	var by_mode := int((caps.get(mode, {}) as Dictionary).get("masters", 1))
	return mini(mini(by_region, by_mode), (roster.get("masters", []) as Array).size())


static func popples_in_fight(mode: String) -> int:
	return int(((data().get("caps", {}) as Dictionary).get(mode, {}) as Dictionary).get("popples", 3))


## Field size for a fight: masters plus Popples (turn-based tops out at 6).
static func field_size(roster: Dictionary, mode: String) -> int:
	return masters_in_fight(roster, mode) + popples_in_fight(mode)
