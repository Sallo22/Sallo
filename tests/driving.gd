extends SceneTree
const Ride = preload("res://ride.gd")
var g
func _initialize(): call_deferred("test")
func frames(num: int):
	for j in num:
		g._process(1./30.)

func finger(id: int,p: Vector2,pressed: bool):
	var e := InputEventScreenTouch.new()
	e.position = p
	e.pressed = pressed
	e.index = id
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func drag(id: int,p: Vector2):
	var e := InputEventScreenDrag.new()
	e.position = p
	e.index = id
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func test():
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1050,480)
	g = load("res://main.tscn").instantiate()
	root.add_child(g)
	await process_frame
	await process_frame
	assert(g.hud.buttons.has("start"))
	var play: Vector2 = g.hud.buttons["start"].get_center()
	finger(0,play,true)
	finger(0,play,false)
	assert(g.page=="ride")
	g.hud.layout()
	var pad: Vector2 = g.hud.pad
	var gas: Vector2 = g.hud.power
	finger(0,pad,true)
	finger(1,gas,true)
	frames(16)
	assert(g.sim.speed>3.0 and g.hud.gas==1.)
	drag(0,pad+Vector2(0,49))
	frames(27)
	assert(g.sim.pitch>.55 and g.sim.pitch<1.17)
	drag(1,gas+Vector2(0,-84))
	frames(5)
	assert(g.sim.trick>0. and g.hud.gas==1.)
	frames(24)
	finger(0,pad,false)
	finger(1,gas,false)
	frames(28)
	print("Touches ",g.sim.score," pts ",g.sim.coins," credits, best ",g.sim.longest)
	assert(g.sim.score>50 and g.hud.axis==Vector2.ZERO and g.hud.gas==0.)
	for v in 3:
		g.hud.act("camera")
		frames(2)
		assert(g.cam.transform.is_finite())
	g.pause_game()
	var balance: int = g.wallet
	var t: float = g.sim.elapsed
	frames(20)
	assert(g.sim.elapsed==t and g.wallet==balance)
	g.hud.act("continue")
	g.pause_game()
	assert(g.wallet==balance)
	g.hud.act("garage")
	g.hud.act("bike2")
	g.hud.act("buy")
	assert(not g.owns[2])
	g.wallet = 820
	g.purchase()
	assert(g.wallet==210 and g.owns[2])
	g.tune(0)
	assert(g.wallet==140 and g.sim.upgrades[0]==1)
	g.mode = true
	g.start()
	finger(1,gas,true)
	frames(91)
	finger(1,gas,false)
	assert(g.sim.marks>=1)
	frames(2615)
	assert(g.page=="finish" and g.record>0 and g.ghost_frames.size()>880)
	g.start()
	frames(55)
	assert(is_instance_valid(g.ghost) and g.ghost.visible)
	g.load_game()
	assert(g.sim.model==2 and g.record>0 and g.sim.upgrades[0]==1)
	print("Persistence ",g.record," ghost ",g.ghost_frames.size())
	for model in 3:
		var b := Ride.new()
		b.model = model
		b.reset(false)
		var peek := 0.
		var jumped := false
		for i in 632:
			b.step(1./120.,Vector2.ZERO,1.,0.)
			if b.air and not jumped:
				b.perform(1.)
				jumped = true
			peek = maxf(peek,b.pos.y)
			if jumped and not b.air: break
		print("Bike ",model," jump ",peek," landed ",b.score)
		assert(jumped and not b.air and b.crash<=0 and peek>1.82 and b.score>230)
		b.reset(false)
		for j in 372:
			b.step(1./120.,Vector2.DOWN,1.,0.)
			if b.crash>0: break
		assert(b.crash>0 and b.pending==0)
		for j in 157: b.step(1./120.,Vector2.ZERO,0.,0.)
		assert(b.crash<=0. and b.speed==0.)
	print("PASS input, balance, tricks, upgrades, rider cameras, 90 seconds, record/ghost and recovery")
	quit()
