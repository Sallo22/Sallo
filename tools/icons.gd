extends SceneTree
func _initialize():
	for w in [120,152,167,180]:
		var img := Image.new()
		var e := img.load_svg_from_string(FileAccess.get_file_as_string("res://icon.svg"),1.)
		if e!=OK:
			printerr("Icon conversion failed: ",e)
			quit(1)
			return
		img.resize(w,w,Image.INTERPOLATE_LANCZOS)
		img.convert(Image.FORMAT_RGB8)
		e = img.save_png("/tmp/vir-%d.png"%w)
		if e!=OK:
			printerr("Icon save failed: ",e)
			quit(1)
			return
	quit()
