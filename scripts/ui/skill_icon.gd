class_name SkillIcon
extends RefCounted
## Tiny code-drawn skill / action glyphs (no image assets), shared by the HUD slots, the Scroll and the battle strip.


static func draw(ci: CanvasItem, kind: String, c: Vector2, r: float, col: Color) -> void:
	var hi := col.lightened(0.45)
	var ink := Color("1a1220")
	match kind:
		"dash_slash", "attack_slash":
			ci.draw_line(c + Vector2(-r * 0.7, r * 0.7), c + Vector2(r * 0.7, -r * 0.7), ink, 3.0)
			ci.draw_line(c + Vector2(-r * 0.7, r * 0.7), c + Vector2(r * 0.7, -r * 0.7), hi, 1.0)
			ci.draw_arc(c, r * 0.8, -2.6, -0.4, 8, col, 1.0)
			if kind == "dash_slash":
				ci.draw_line(c + Vector2(-r, r * 0.2), c + Vector2(-r * 0.4, r * 0.2), col, 1.0)
		"guard":
			var pts := PackedVector2Array([c + Vector2(-r * 0.6, -r * 0.6), c + Vector2(r * 0.6, -r * 0.6), c + Vector2(r * 0.6, 0), c + Vector2(0, r * 0.8), c + Vector2(-r * 0.6, 0)])
			ci.draw_colored_polygon(pts, col)
			ci.draw_polyline(pts + PackedVector2Array([pts[0]]), ink, 1.0)
			ci.draw_line(c + Vector2(0, -r * 0.5), c + Vector2(0, r * 0.5), hi, 1.0)
		"shout":
			ci.draw_line(c + Vector2(-r * 0.5, r * 0.8), c + Vector2(-r * 0.5, -r * 0.8), hi, 1.0)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.4, -r * 0.8), c + Vector2(r * 0.7, -r * 0.5), c + Vector2(-r * 0.4, -r * 0.1)]), col)
		"ember_orb", "attack_orb":
			ci.draw_circle(c + Vector2(0, r * 0.15), r * 0.55, col)
			ci.draw_circle(c + Vector2(-r * 0.15, 0), r * 0.25, hi)
			if kind == "ember_orb":
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.4, -r * 0.2), c + Vector2(0, -r * 0.9), c + Vector2(r * 0.4, -r * 0.2)]), col)
		"blink":
			for i in 3:
				ci.draw_circle(c + Vector2(-r * 0.6 + i * r * 0.6, r * 0.3 - i * r * 0.3), 1.0 + i * 0.8, Color(col, 0.5 + i * 0.25))
		"bind":
			ci.draw_arc(c + Vector2(-r * 0.3, 0), r * 0.4, 0, TAU, 10, col, 1.0)
			ci.draw_arc(c + Vector2(r * 0.3, 0), r * 0.4, 0, TAU, 10, hi, 1.0)
		"spin_slash":
			ci.draw_arc(c, r * 0.7, 0.3, TAU - 0.3, 14, col, 2.0)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.7, -r * 0.4), c + Vector2(r, 0), c + Vector2(r * 0.4, 0)]), hi)
		"bolt":
			ci.draw_polyline(PackedVector2Array([c + Vector2(r * 0.3, -r * 0.8), c + Vector2(-r * 0.3, 0), c + Vector2(r * 0.3, 0), c + Vector2(-r * 0.3, r * 0.8)]), col, 2.0)
		"arc":
			ci.draw_arc(c + Vector2(0, r * 0.3), r * 0.8, PI + 0.2, TAU - 0.2, 10, col, 2.0)
			ci.draw_arc(c + Vector2(0, r * 0.3), r * 0.45, PI + 0.4, TAU - 0.4, 8, hi, 1.0)
		"wave":
			for i in 3:
				ci.draw_arc(c + Vector2(-r * 0.6, 0), r * (0.4 + i * 0.3), -0.7, 0.7, 6, Color(col, 1.0 - i * 0.25), 1.0)
		"target_strike":
			ci.draw_arc(c, r * 0.7, 0, TAU, 12, col, 1.0)
			ci.draw_line(c + Vector2(-r, 0), c + Vector2(r, 0), hi, 1.0)
			ci.draw_line(c + Vector2(0, -r), c + Vector2(0, r), hi, 1.0)
		"zone":
			var pts := PackedVector2Array()
			for i in 12:
				pts.append(c + Vector2(cos(TAU * i / 12.0) * r * 0.85, sin(TAU * i / 12.0) * r * 0.5 + r * 0.25))
			ci.draw_colored_polygon(pts, Color(col, 0.45))
			ci.draw_line(c + Vector2(0, r * 0.25), c + Vector2(0, -r * 0.8), hi, 1.0)
			ci.draw_rect(Rect2(c + Vector2(0, -r * 0.8), Vector2(r * 0.5, r * 0.35)), col)
		"heal":
			ci.draw_rect(Rect2(c + Vector2(-r * 0.2, -r * 0.7), Vector2(r * 0.4, r * 1.4)), col)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.7, -r * 0.2), Vector2(r * 1.4, r * 0.4)), col)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.2, -r * 0.7), Vector2(r * 0.4, 1)), hi)
		"command":
			for i in 3:
				ci.draw_circle(c + Vector2(-r * 0.55 + i * r * 0.55, r * 0.35), r * 0.25, col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.3, -r * 0.2), c + Vector2(0, -r * 0.8), c + Vector2(r * 0.3, -r * 0.2)]), hi)
		"dive_shot":
			ci.draw_line(c + Vector2(-r * 0.8, r * 0.4), c + Vector2(r * 0.8, -r * 0.4), col, 1.0)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.8, -r * 0.4), c + Vector2(r * 0.3, -r * 0.5), c + Vector2(r * 0.5, -r * 0.05)]), hi)
			ci.draw_circle(c + Vector2(-r * 0.6, r * 0.6), 1.5, Color(col, 0.6))
		"focus":
			ci.draw_arc(c, r * 0.75, 0, TAU, 12, col, 1.0)
			ci.draw_arc(c, r * 0.35, 0, TAU, 8, hi, 1.0)
			ci.draw_rect(Rect2(c - Vector2(1, 1), Vector2(2, 2)), hi)
		"weather":
			ci.draw_circle(c + Vector2(-r * 0.25, -r * 0.2), r * 0.4, col)
			ci.draw_circle(c + Vector2(r * 0.25, -r * 0.25), r * 0.35, col)
			for i in 3:
				ci.draw_line(c + Vector2(-r * 0.5 + i * r * 0.5, r * 0.3), c + Vector2(-r * 0.6 + i * r * 0.5, r * 0.8), hi, 1.0)
		"item":
			ci.draw_rect(Rect2(c + Vector2(-r * 0.5, -r * 0.2), Vector2(r, r * 0.9)), col)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.2, -r * 0.6), Vector2(r * 0.4, r * 0.4)), hi)
		"wait":
			ci.draw_arc(c, r * 0.7, 0, TAU, 12, col, 1.0)
			ci.draw_line(c, c + Vector2(0, -r * 0.5), hi, 1.0)
			ci.draw_line(c, c + Vector2(r * 0.4, 0), hi, 1.0)
		_:
			ci.draw_circle(c, r * 0.5, col)
