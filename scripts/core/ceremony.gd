class_name Ceremony
extends RefCounted
## v0.5 lane C: timings and pure math for the Light Contract and evolution animations (no nodes).
## ContractCeremony (scripts/ui/contract_ceremony.gd) and EvolutionScene (scripts/ui/evolution_scene.gd) draw them.
##
## Contract success (about 2.3 s): the Essence star rises out of the Popple and spirals into the hero's hand,
## a ring of light opens at the hand, the Popple's name card slides in, a short sparkle, the card slides out.
## Contract failure (about 1.5 s): the star rises, wobbles and fizzles into falling motes.
## Evolution (about 3.7 s, then a short hold): the Popple turns into a white silhouette that swaps between the old
## and the new form, faster and faster, then a burst and "Froggle became Nimbuffle!".
## Every animation is skippable with one tap, click or key; taps in the first SKIP_GUARD seconds are ignored so
## the tap that started it does not also skip it.

const SKIP_GUARD := 0.15

## Contract success phases (seconds from the start).
const CONTRACT := {"rise": 0.2, "spiral": 0.85, "ring": 0.5, "card_in": 0.25, "hold": 0.6, "card_out": 0.25, "sparkle": 0.5}
## Contract failure phases.
const FIZZLE := {"rise": 0.3, "wobble": 0.45, "fizzle": 0.75}
## Evolution phases. The alternation runs EVO.swap seconds; swaps start EVO.first apart and end EVO.last apart.
const EVO := {"intro": 0.5, "whiten": 0.35, "swap": 2.0, "first": 0.36, "last": 0.05, "burst": 0.45, "hold": 1.4}


## Spiral turns of the Essence on its way to the hand.
const SPIRAL_TURNS := 1.25


static func contract_total(ok: bool) -> float:
	if ok:
		return CONTRACT["rise"] + CONTRACT["spiral"] + CONTRACT["ring"] * 0.4 + CONTRACT["card_in"] + CONTRACT["hold"] + CONTRACT["card_out"]
	return FIZZLE["rise"] + FIZZLE["wobble"] + FIZZLE["fizzle"]


## When each success phase starts.
static func contract_marks() -> Dictionary:
	var rise: float = CONTRACT["rise"]
	var arrive: float = rise + CONTRACT["spiral"]  # the star reaches the hand; the ring opens
	var card: float = arrive + CONTRACT["ring"] * 0.4  # the card starts sliding in while the ring still grows
	var shown: float = card + CONTRACT["card_in"]
	var leave: float = shown + CONTRACT["hold"]
	return {"rise": rise, "arrive": arrive, "card": card, "shown": shown, "leave": leave, "end": leave + CONTRACT["card_out"]}


## The phase name at time t (success): rise | spiral | ring | card | out | done.
static func contract_phase(t: float) -> String:
	var m := contract_marks()
	if t < m["rise"]:
		return "rise"
	if t < m["arrive"]:
		return "spiral"
	if t < m["card"]:
		return "ring"
	if t < m["leave"]:
		return "card"
	if t < m["end"]:
		return "out"
	return "done"


## The Essence on a shrinking spiral from `from` to `to`: u = 0 is `from`, u = 1 is `to`. The radius eases in
## (fast at first, slow near the hand) while the angle turns SPIRAL_TURNS times. Rounded to whole units (pixel-crisp).
static func spiral_point(from: Vector2, to: Vector2, u: float, turns: float = SPIRAL_TURNS) -> Vector2:
	u = clampf(u, 0.0, 1.0)
	var off := from - to
	var r0 := off.length()
	var a0 := off.angle()
	var k := 1.0 - (1.0 - u) * (1.0 - u)  # ease-out
	var r := r0 * (1.0 - k)
	var a := a0 + TAU * turns * k
	return (to + Vector2(cos(a), sin(a)) * r).round()


## Ease for the name card sliding in (0..1 -> 0..1, a little overshoot) and out.
static func card_slide(t: float) -> float:
	var m := contract_marks()
	if t < m["card"]:
		return 0.0
	if t < m["shown"]:
		var u: float = (t - float(m["card"])) / float(CONTRACT["card_in"])
		return 1.0 + 0.08 * sin(u * PI) - (1.0 - u) * (1.0 - u)  # ease-out with a small overshoot
	if t < m["leave"]:
		return 1.0
	return clampf(1.0 - (t - m["leave"]) / CONTRACT["card_out"], 0.0, 1.0)


## Evolution: the times (from the start of the swap phase) at which the silhouette switches form. The gaps
## shrink geometrically from EVO.first to EVO.last, and the last switch lands on the new form.
static func flash_schedule(total: float = EVO["swap"], first: float = EVO["first"], last: float = EVO["last"]) -> PackedFloat32Array:
	# the fewest gaps g_i = first * q^i (g_{n-1} = last) that fill `total`; an odd count so it ends on the new form
	var n := 2
	while n < 63 and _geo_sum(first, last, n) < total:
		n += 1
	if n % 2 == 0:
		n += 1
	var q := pow(last / first, 1.0 / float(n - 1))
	var k := total / _geo_sum(first, last, n)  # rescale so the last switch lands exactly on `total`
	var out := PackedFloat32Array()
	var t := 0.0
	for i in n:
		t += first * pow(q, i) * k
		out.append(t)
	return out


static func _geo_sum(first: float, last: float, n: int) -> float:
	var q := pow(last / first, 1.0 / float(n - 1))
	var s := 0.0
	for i in n:
		s += first * pow(q, i)
	return s


## True when the silhouette shows the new form at `t` seconds into the swap phase.
static func shows_new(t: float, schedule: PackedFloat32Array) -> bool:
	var n := 0
	for s in schedule:
		if t >= s:
			n += 1
	return n % 2 == 1


static func evo_marks() -> Dictionary:
	var whiten: float = EVO["intro"]
	var swap: float = whiten + EVO["whiten"]
	var burst: float = swap + EVO["swap"]
	var reveal: float = burst + EVO["burst"]
	return {"whiten": whiten, "swap": swap, "burst": burst, "reveal": reveal, "end": reveal + EVO["hold"]}


static func evolve_line(old_name: String, new_name: String) -> String:
	return "%s became %s!" % [old_name, new_name]


static func evolving_line(old_name: String) -> String:
	return "%s is evolving..." % old_name


## A tap or key at time t skips the animation (ignored during the guard).
static func can_skip(t: float) -> bool:
	return t >= SKIP_GUARD


## Where a skip jumps to: before the burst it goes straight to the reveal (the new name still shows); during the
## reveal it ends the animation.
static func evo_skip_to(t: float) -> float:
	var m := evo_marks()
	return m["reveal"] if t < m["reveal"] else m["end"]
