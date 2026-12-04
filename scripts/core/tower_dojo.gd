class_name TowerDojo
extends RefCounted
## v0.4b Tower Dojo rules (co-op mode, Jerome's voice memo Dec 4): 100 floors, a boss every 10 floors, and the
## bosses are the top ranked players (their saved team, played by AI). Reach floor 100, then challenge a ranked slot;
## win and you take that slot on the board, and others must fight through you. Player vs player fights happen in a
## closed instance and the RECIPIENT picks action or turn-based. Pure rules, no networking yet (data/tower_dojo.json).

const PATH := "res://data/tower_dojo.json"

static var _data: Dictionary = {}

## The ladder: rank (1 = top) -> entry {id, name, level, class, path, team: [...]}. Index 0 is rank 1.
var ladder: Array = []


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {}
	return _data


static func floors() -> int:
	return int(data().get("floors", 100))


static func boss_every() -> int:
	return int(data().get("boss_every", 10))


static func ladder_size() -> int:
	return int(data().get("ladder_size", 100))


static func is_boss_floor(f: int) -> bool:
	return f >= 1 and f <= floors() and f % boss_every() == 0


## Which ladder rank guards a floor. The 10 boss floors are held by the top 10 (floor 100 = rank 1, floor 10 =
## rank 10). The 90 normal floors are held by ranks 100 down to 11, so climbing the tower walks you up the board.
## Returns 0 off the tower.
static func rank_for_floor(f: int) -> int:
	if f < 1 or f > floors():
		return 0
	var bosses := floors() / boss_every()
	if is_boss_floor(f):
		return bosses - f / boss_every() + 1
	var normal_index := f - f / boss_every()  # 1-based among the normal floors
	return clampi(ladder_size() - normal_index + 1, bosses + 1, ladder_size())


## Can a player who has cleared `cleared_floor` challenge `rank`? Only after floor 100, and any rank on the board.
static func can_challenge(cleared_floor: int, rank: int) -> bool:
	return cleared_floor >= floors() and rank >= 1 and rank <= ladder_size()


## PvP and challenge fights: the recipient chooses the battle mode ("action" or "turn").
static func battle_mode(challenger_pick: String, recipient_pick: String) -> String:
	var modes: Array = data().get("modes", ["action", "turn"])
	return recipient_pick if modes.has(recipient_pick) else String(modes[0])


func _init(entries: Array = []) -> void:
	ladder = entries.duplicate(true)


## The entry at `rank`, or {}.
func at(rank: int) -> Dictionary:
	return ladder[rank - 1] if rank >= 1 and rank <= ladder.size() else {}


func rank_of(id: String) -> int:
	for i in ladder.size():
		if String(ladder[i].get("id", "")) == id:
			return i + 1
	return 0


## A won challenge: the challenger takes `rank`. If they were already on the board their old slot is closed up;
## the beaten entry and everyone below the challenger's new slot moves down one; the last falls off at ladder_size.
## Returns the challenger's new rank (0 if the challenge was not allowed).
func win_challenge(entry: Dictionary, rank: int, cleared_floor: int) -> int:
	if not can_challenge(cleared_floor, rank):
		return 0
	var id := String(entry.get("id", ""))
	var old := rank_of(id)
	if old != 0 and old <= rank:
		return old  # never move down by challenging a lower slot
	if old != 0:
		ladder.remove_at(old - 1)
	ladder.insert(mini(rank - 1, ladder.size()), entry.duplicate(true))
	while ladder.size() > ladder_size():
		ladder.pop_back()
	return rank_of(id)
