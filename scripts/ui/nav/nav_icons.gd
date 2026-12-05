class_name NavIcons
extends RefCounted
## v0.6 nav: small original pixel glyphs (12x12) for the hub tiles and the equipment slots, drawn in code.
## Map chars: o = dark outline, # = main colour, + = highlight, . = empty.

const SIZE := 12
const GLYPHS := {
	"head": ["............", "....oooo....", "..oo####oo..", ".o##++####o.", ".o#++#####o.", "o##########o",
		"o#oooooooo#o", "o#o......o#o", "o#o......o#o", ".oo......oo.", "............", "............"],
	"body": ["............", "..ooo..ooo..", ".o##o..o##o.", "o###oooo###o", "o#+######+#o", ".oo#+####oo.",
		"..o######o..", "..o#+####o..", "..o######o..", "..o######o..", "..oooooooo..", "............"],
	"legs": ["............", "..oooooooo..", "..o######o..", "..o#+##+#o..", "..o##oo##o..", "..o##oo##o..",
		"..o#+oo#+o..", "..o##oo##o..", "..o##oo##o..", ".oo##oo##oo.", ".oooo..oooo.", "............"],
	"feet": ["............", "...oooo.....", "...o##o.....", "...o#+o.....", "...o##o.....", "...o##o.....",
		"...o##ooo...", "...o#+##oo..", "..o#######o.", "..o########o", "..oooooooooo", "............"],
	"weapon": ["...........o", "..........o+", ".........o+o", "........o+o.", ".......o+o..", "......o+o...",
		"..o..o+o....", "...oo+o.....", "...o#o......", "..o#oo......", ".o#o..o.....", "oo..........."],
	"offhand": ["............", ".oooooooooo.", ".o##+##+##o.", ".o#+######o.", ".o########o.", ".o###oo###o.",
		".o###oo###o.", "..o######o..", "..o######o..", "...o####o...", "....oooo....", "............"],
	"charm": [".....oo.....", "....o..o....", "....o..o....", ".....oo.....", "....o##o....", "...o#+##o...",
		"...o####o...", "....o##o....", ".....oo.....", "....o.o.o...", "...o..o..o..", "............"],
	"seal": ["....oooo....", "..oo####oo..", ".o##+..+##o.", ".o#+....+#o.", "o##..##..##o", "o#..#++#..#o",
		"o#..#++#..#o", "o##..##..##o", ".o#+....+#o.", ".o##+..+##o.", "..oo####oo..", "....oooo...."],
	"bag": ["............", "....oooo....", ".....oo.....", "...oo##oo...", "..o##+###o..", ".o##+#####o.",
		".o########o.", ".o###oo###o.", ".o###oo###o.", ".o########o.", "..oooooooo..", "............"],
	"popples": ["............", ".oo......oo.", ".o#o....o#o.", ".o##oooo##o.", "o##########o", "o#+########o",
		"o##o####o##o", "o##########o", "o####oo####o", ".o########o.", "..oooooooo..", "............"],
	"scroll": ["............", ".oooooooooo.", "o+########+o", ".oooooooooo.", "..o######o..", "..o#oooo#o..",
		"..o######o..", "..o#ooo##o..", "..o######o..", ".oooooooooo.", "o+########+o", ".oooooooooo."],
	"harvest": ["............", "......oo....", ".oo..o##o...", "o##o.o#+o...", "o#+#oo##o...", ".o##o#oo....",
		"..oo.o......", ".....o......", "..oooooooo..", ".o########o.", "..o######o..", "...oooooo..."],
	"system": ["....o..o....", "...o#oo#o...", ".oo######oo.", ".o###oo###o.", "..o#o..o#o..", "oo#o....o#oo",
		"oo#o....o#oo", "..o#o..o#o..", ".o###oo###o.", ".oo######oo.", "...o#oo#o...", "....o..o...."],
	"lock": ["............", "....oooo....", "...o....o...", "...o....o...", "..oooooooo..", "..o######o..",
		"..o##oo##o..", "..o##oo##o..", "..o######o..", "..oooooooo..", "............", "............"],
}


## Draws glyph `id` with its top-left at `pos`, each glyph pixel `px` units square.
static func draw(c: CanvasItem, id: String, pos: Vector2, px: float, col: Color, outline := UITheme.INK) -> void:
	var g: Array = GLYPHS.get(id, GLYPHS["seal"])
	var hi := col.lightened(0.45)
	for y in g.size():
		var line: String = g[y]
		for x in mini(line.length(), SIZE):
			var ch := line[x]
			if ch == ".":
				continue
			var cc := outline if ch == "o" else (hi if ch == "+" else col)
			c.draw_rect(Rect2(pos + Vector2(x, y) * px, Vector2(px, px)), cc)
