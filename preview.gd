extends SceneTree
var game
func _initialize():
	call_deferred("capture")

func frame(title: String):
	game.until = 0
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img.save_jpg(OS.get_environment("RUNNER_TEMP")+"/"+title+".jpg",0.92)!=OK:
		quit(1)

func capture():
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await frame("welcome")
	game.start()
	await frame("outside")
	game.offset = Vector3(22.6,1.63,3.8)
	game.pitch = 0.032
	await frame("station")
	game.offset = Vector3(17.7,1.63,5.08)
	game.yaw = 1.65
	game.pitch = -0.15
	await frame("inspect")
	game.offset = Vector3(20.8,1.63,2.45)
	game.yaw = 1.18
	await frame("patrol")
	game.patrol.ticket()
	game.offset = Vector3(6,1.63,4)
	game.yaw = 1.09
	await frame("platform")
	game.board()
	await frame("salon")
	game.choose_train(1)
	game.launch_drone()
	game.drone_offset = Vector3(-6,3.8,47)
	game.yaw = -0.42
	game.pitch = -0.21
	await frame("express")
	game.land()
	game.choose_train(2)
	game.roof_action()
	game.depart()
	game.deck.lift = 1
	game.elapsed = 20.25
	game.deck.highlight(0,true)
	game.pitch = -0.31
	await frame("roof")
	game.roof_action()
	game.sit()
	game.take_photo()
	await process_frame
	await process_frame
	assert(FileAccess.file_exists("user://photo4.jpg"))
	quit()
