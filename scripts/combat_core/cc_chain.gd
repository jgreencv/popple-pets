class_name CCChain
extends RefCounted
## The chain: up to 3 links (move tags) in order; a full chain whose order matches one of the kit's fusions
## fires that finisher on top. Mode-agnostic: the action lane adds a link per button press (aerial moves add
## their aerial tags, so a chain can start on the ground and finish in the air); the turn-based lane can add
## one link per ally action in a round, so three allies acting in order fuse too.

var cap := 3
var links: Array = []
var fusions: Array = []


func _init(p_fusions: Array = [], p_cap := 3) -> void:
	fusions = p_fusions
	cap = p_cap


func add(tag: String) -> bool:
	if links.size() >= cap:
		return false
	links.append(tag)
	return true


func full() -> bool:
	return links.size() >= cap


func clear() -> void:
	links.clear()


## The fusion that matches the links so far, or {}.
func fusion() -> Dictionary:
	if links.size() < cap:
		return {}
	for f: Dictionary in fusions:
		if (f.get("links", []) as Array) == links:
			return f
	return {}


## Fusions still reachable from the links so far (for a HUD hint).
func open_fusions() -> Array:
	var out: Array = []
	for f: Dictionary in fusions:
		var fl: Array = f.get("links", [])
		if fl.slice(0, links.size()) == links:
			out.append(f)
	return out
