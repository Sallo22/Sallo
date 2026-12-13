extends SceneTree
var game
func _initialize():
	call_deferred("capture")

func frame(title: String):
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img.save_jpg(OS.get_environment("RUNNER_TEMP")+"/"+title+".jpg",0.9)!=OK:
		quit(1)

func capture():
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await frame("welcome")
	game.start()
	await frame("station")
	game.board()
	await frame("salon")
	game.sit()
	game.depart()
	game.elapsed = 23.2
	await frame("window")
	quit()
