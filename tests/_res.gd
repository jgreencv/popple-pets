extends SceneTree
func _initialize():
	await process_frame
	print("visible=", root.get_visible_rect().size, " final=", root.get_final_transform(), " win=", root.size, " factor=", root.content_scale_factor)
	quit()
