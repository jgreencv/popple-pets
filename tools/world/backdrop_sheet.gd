extends SceneTree
## Renders one area's parallax backdrop alone (no map) for look passes:
##   xvfb-run -a godot --path . --resolution 960x540 --script res://tools/world/backdrop_sheet.gd -- OUT.png area_id


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "/tmp/backdrop.png"
	var aid := args[1] if args.size() > 1 else "kirimori"
	DisplayServer.window_set_size(Vector2i(960, 540))
	root.size = Vector2i(960, 540)
	var db: WorldDB = WorldDB.shared()
	var a := db.area(aid)
	var b := Backdrop.make(a.get("backdrop", []) if a.get("backdrop") is Array else [], db.palette_for_area(aid))
	root.add_child(b)
	await create_timer(0.6).timeout
	await process_frame
	root.get_texture().get_image().save_png(out)
	print("backdrop ", out)
	quit()
