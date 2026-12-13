extends SceneTree
var g
var dir := OS.get_environment("RUNNER_TEMP")

func _initialize():
	call_deferred("capture")

func frame(id: String):
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	if im.save_jpg(dir+"/"+id+".jpg",.94)!=OK:
		quit(1)
	print("SHOT ",id, " calls ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " tris ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))

func capture():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	await frame("start")
	g.start()
	g.s.event_time=0.
	await frame("cab")
	g.s.doors_action()
	g.s.doors=1.
	g.s.right_open=1.
	g.select_mode(1)
	await frame("city")
	g.select_mode(4)
	await frame("salon")
	g.s.knocking=true
	g.s.walk=1.
	g.s.stress=66.
	g.select_mode(3)
	await frame("guest")
	g.change("route")
	await frame("route")
	g.change("radio")
	await frame("radio")
	g.change("panel")
	await frame("panel")
	g.change("play")
	g.hud.action("lift")
	for i in 12: g._process(.03)
	await frame("lift")
	g.select_mode(5)
	g.s.knocking=false
	g.s.stress=0.
	g.s.talk_time=0.
	g.s.event_time=0.
	g.s.doors=0.
	g.s.right_open=0.
	g.s.opening=false
	g.s.bird_at=725.
	g.s.walk=0.
	g.s.distance=402.
	g.s.kmh=91.
	g.s.speed=91./3.6
	g.s.desired=91.
	await frame("gallery")
	g.select_mode(1)
	await frame("bend")
	g.select_mode(0)
	g.s.bird_at=g.s.distance+31.
	await frame("birds")
	g.s.roam=false
	g.roam=false
	g.s.distance=3516.
	g.s.bird_at=4050.
	g.s.skip()
	g.s.police_gap=15.
	g.select_mode(2)
	await frame("patrol")
	for i in range(1,6):
		g.from=i
		g.train=i%4
		g.start()
		g.s.event_time=0.
		g.select_mode(1)
		g.angles=Vector2(.38,.019)
		await frame("stop"+str(i))
		g.select_mode(0)
		await frame("inside"+str(i))
	g.roam=true
	g.from=2
	g.train=2
	g.start()
	g.s.distance+=770.
	g.s.bird_at=g.s.distance+1550.
	g.s.desired=115.
	g.s.speed=31.96
	g.s.event_time=0.
	g.select_mode(1)
	g.angles=Vector2(-.37,.154)
	g.dim=true
	await frame("express")
	g.dim=false
	g.select_mode(0)
	await frame("bridge")
	g.change("games")
	await frame("games")
	g.hud.action("game1")
	g.s.boost()
	for i in 45: g.s.step(1./60.)
	await frame("duel")
	for i in 1800:
		g.s.step(1./60.)
		if g.s.challenge.travelled>=1420.: break
	g.select_mode(0)
	await frame("finish")
	g.s.challenge.reset()
	g.start()
	g.s.distance+=770.
	g.s.bird_at=g.s.distance+1550.
	g.s.desired=153.
	g.s.speed=42.5
	g.s.event_time=0.
	g.hud.action("game3")
	g.s.challenge.gate=48.
	g.s.event_time=0.
	await frame("gate")
	g.s.challenge.reset()
	g.s.doors_action()
	for i in 108: g.s.step(1./60.)
	g.select_mode(7)
	await frame("door")
	g.select_mode(1)
	g.angles=Vector2(-1.44,.05)
	await frame("side")
	g.s.doors_action()
	g.s.rain=true
	g.s.wipers=false
	g.s.cabin_light=true
	g.select_mode(0)
	for i in 111: g.s.step(1./60.)
	await frame("rain")
	g.s.wipers=true
	for i in 24: g.s.step(1./60.)
	await frame("wipers")
	g.change("systems")
	await frame("systems")
	g.s.rain=false
	g.s.wipers=false
	g.from=5
	g.train=1
	g.start()
	g.world.lighting(true)
	g.s.distance+=511.
	g.s.target(85.)
	g.select_mode(1)
	await frame("lake")
	g.select_mode(0)
	await frame("nightcab")
	g.change("home")
	await frame("night")
	g.from=0
	g.train=2
	g.start()
	g.hud.action("speed")
	await frame("speed")
	g.hud.action("express")
	for j in 610: g.s.step(1./60.)
	g.refresh(.02)
	await frame("unlimited")
	g.sound.stop_all()
	await create_timer(.15).timeout
	g.queue_free()
	await process_frame
	await process_frame
	quit()
