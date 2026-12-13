extends SceneTree
## Crop and upscale a region of a screenshot for close inspection.
##   godot --headless --path . --script tests/crop_shot.gd -- --src=in.png --rect=x,y,w,h --scale=3 --out=out.png


func _initialize() -> void:
	var source := ""
	var out := ""
	var rect := Rect2i(0, 0, 100, 100)
	var scale := 3
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--src="):
			source = arg.trim_prefix("--src=")
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--rect="):
			var parts := arg.trim_prefix("--rect=").split(",")
			rect = Rect2i(int(parts[0]), int(parts[1]), int(parts[2]), int(parts[3]))
		elif arg.begins_with("--scale="):
			scale = int(arg.trim_prefix("--scale="))
	var image := Image.load_from_file(source)
	if image == null or out == "":
		push_error("crop_shot: bad input")
		quit(1)
		return
	var region := image.get_region(rect)
	region.resize(rect.size.x * scale, rect.size.y * scale, Image.INTERPOLATE_BILINEAR)
	region.save_png(out)
	print("CROPPED %s" % out)
	quit(0)
