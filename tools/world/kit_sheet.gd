extends SceneTree
## Paints every code-drawn stand-in of data/world/prop_kit.json with one palette onto a contact sheet (art at 2x, on
## a ground swatch from the same palette), for quick look passes without running the game:
##   godot --headless --path . --script res://tools/world/kit_sheet.gd -- OUT.png [palette_id] [kit_id,kit_id]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/kit_sheet.png"
	var pal_id := args[1] if args.size() > 1 else "hanyao"
	var only: PackedStringArray = args[2].split(",") if args.size() > 2 else PackedStringArray()
	var kit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/prop_kit.json"))["props"]
	var pals: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world/palettes.json"))
	var pal: Dictionary = pals.get(pal_id, {})
	var ground := TerrainTiles.hex(pal.get("terrain", {}).get("g", ["#6a9a5a"])[0], Color("6a9a5a"))
	var imgs: Array = []
	var t0 := Time.get_ticks_msec()
	for id in kit:
		if not only.is_empty() and not only.has(id):
			continue
		var e: Dictionary = kit[id]
		if not e.get("standin") is Dictionary or e.get("src") is Dictionary:
			continue
		var img: Image = PropFactory.paint_lit(e["standin"], pal)
		img.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_NEAREST)
		imgs.append([id, img])
	print("painted %d in %d ms" % [imgs.size(), Time.get_ticks_msec() - t0])
	var W := 1900
	var x := 8
	var y := 8
	var row_h := 0
	var places: Array = []
	for it in imgs:
		var img: Image = it[1]
		if x + img.get_width() > W:
			x = 8
			y += row_h + 18
			row_h = 0
		places.append([Vector2i(x, y), img])
		x += img.get_width() + 12
		row_h = maxi(row_h, img.get_height())
	var sheet := Image.create_empty(W, y + row_h + 12, false, Image.FORMAT_RGBA8)
	sheet.fill(ground)
	for p in places:
		var img: Image = p[1]
		sheet.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), p[0])
	sheet.save_png(out)
	print("sheet ", out, " ", sheet.get_size())
	quit()
