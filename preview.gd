extends SceneTree
var g
var dir := OS.get_environment("RUNNER_TEMP")

func _initialize(): call_deferred("capture")

func frame(id: String):
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	if im.save_jpg(dir+"/"+id+".jpg",.95)!=OK: quit(1)
	print("SHOT ",id," objects ",Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)," triangles ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)," draws ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))

func advance(n: int,axes: Vector2,gas:=1.,brake:=0.):
	g.hud.joy = 2
	g.hud.throttle = 3
	g.hud.gas = gas
	g.hud.brake = brake
	g.hud.axis = axes
	for i in n: g._process(1./30.)

func capture():
	g = load("res://main.tscn").instantiate()
	root.add_child(g)
	await frame("start")
	g.hud.act("garage")
	g.hud.act("bike1")
	await frame("garage")
	g.hud.act("back")
	g.hud.act("help")
	await frame("help")
	g.first = false
	g.start()
	advance(40,Vector2.ZERO)
	await frame("ride")
	advance(29,Vector2(0,.71))
	await frame("wheelie")
	g.hud.act("camera")
	await frame("helmet")
	g.hud.act("camera")
	g.sim.perform(-1.)
	advance(11,Vector2(0,.74))
	await frame("trick")
	g.mode = true
	g.view = 0
	g.start()
	advance(68,Vector2.ZERO)
	await frame("race")
	var i := 0
	while not g.sim.air and i<110:
		advance(1,Vector2.ZERO)
		i += 1
	print("Ramp test air ",g.sim.air," height ",g.sim.pos.y," pitch ",g.sim.pitch)
	g.sim.perform(1.)
	advance(5,Vector2.ZERO)
	await frame("jump")
	g.pause_game()
	await frame("pause")
	g.wallet = 280
	g.hud.act("garage")
	g.hud.act("bike1")
	g.hud.act("buy")
	g.park.lighting(true)
	g.view = 1
	g.start()
	advance(25,Vector2.ZERO)
	await frame("night")
	g.hud.act("camera")
	advance(19,Vector2(0,.65))
	await frame("volt")
	g.sound.silence(true)
	for a in g.sound.get_children(): a.stop()
	await process_frame
	g.queue_free()
	await process_frame
	await process_frame
	quit()
