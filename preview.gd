extends SceneTree
var game
func _initialize():
	call_deferred("capture")

func frame(title: String):
	game.until = 0
	print("Render ", title)
	for i in 2: await process_frame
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
	game.t = 5.18
	game.crowd.next_talk = 99
	game.offset = Vector3(19.2,1.63,3.98)
	game.yaw = PI/2
	game.offset = Vector3(17.7,1.63,5.08)
	game.yaw = 1.65
	game.pitch = -0.15
	game.offset = Vector3(17,1.63,5.68)
	game.yaw = PI/2
	await process_frame
	game.crowd.talk()
	game.crowd.punch()
	game.crowd.punch_time = 0.125
	await frame("motion")
	game.crowd.punch_time = -1
	game.crowd.kick()
	game.crowd.punch_time = 0.256
	await frame("boot")
	game.patrol.state = 0
	game.patrol.incident = false
	game.crowd.subtitle_end = 0
	game.t += 2.0
	game.crowd.punch_time = -1
	game.offset = Vector3(20.8,1.63,2.45)
	game.yaw = 1.18
	await frame("patrol")
	game.patrol.ticket()
	game.offset = Vector3(6,1.63,4)
	game.yaw = 1.09
	await frame("platform")
	game.traffic.open()
	await frame("yard")
	game.traffic.close()
	game.offset = Vector3(3.36,1.63,0)
	game.runner.ascend()
	game.deck.highlight(0,true)
	for j in 5: game._process(.03)
	await frame("field")
	game.roof_action()
	game.t = 9.0
	await frame("salon")
	game.console.toggle()
	await frame("driver")
	game.console.get_remote()
	await frame("cabin")
	game.crowd.subtitle_end = 0
	game.open_phone()
	for j in 14: game._process(.03)
	await frame("stats")
	game.screen.hide()
	game.console.exit_cab()
	game.console.set_operator(false)
	game.choose_train(4)
	game.launch_drone()
	game.drone_offset = Vector3(-4.78,1.56,42.85)
	game.yaw = -0.568
	game.pitch = 0.02
	await frame("express")
	game.set_sky(1)
	game.drone_offset = Vector3(-4.78,1.56,42.85)
	await frame("night")
	game.set_sky(0)
	game.land()
	game.choose_train(2)
	game.offset.z = -9.1
	game.roof_action()
	game.depart()
	game.deck.highlight(0,true)
	game.deck.highlight(1,true)
	for j in 715: game._process(0.05)
	assert(absf(game.console.odometer-absf(game.train_z))<0.05)
	assert(game.console.ride_time>20.2)
	game.deck.highlight(1,false)
	game.pitch = -0.31
	await frame("roof")
	game.runner.toggle_low()
	for j in 15: game._process(.03)
	await frame("prone")
	game.runner.toggle_low()
	for j in 15: game._process(.03)
	game.open_phone()
	for j in 14: game._process(.03)
	await frame("speed")
	game.screen.hide()
	game.stick_vector = Vector2.UP
	for j in 150:
		game._process(0.03333)
		if game.deck.returning: break
	assert(game.deck.returning)
	game.stick_vector = Vector2.ZERO
	for j in 9: game._process(0.03333)
	await frame("portal")
	for j in 35: game._process(0.03333)
	assert(not game.deck.live and game.driving)
	game.sit()
	await frame("window")
	game.take_photo()
	await process_frame
	await process_frame
	assert(FileAccess.file_exists("user://photo4.jpg"))
	game.queue_free()
	await process_frame
	await process_frame
	quit()
