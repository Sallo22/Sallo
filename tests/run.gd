extends SceneTree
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

func click(key: String):
	await process_frame
	await process_frame
	assert(g.hud.buttons.has(key),"Missing button "+key+" in "+g.menu)
	var p: Vector2 = g.hud.buttons[key].get_center()
	finger(0,p,true)
	finger(0,p,false)

func drive(s,n: int):
	for j in n:
		s.step(1./60.)

func sim(id:=0,station:=0,assist:=false):
	var s=load("res://service.gd").new()
	s.setup(id,station,assist,17)
	return s

func test():
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1050,480)
	g = load("res://main.tscn").instantiate()
	root.add_child(g)
	await click("select")
	await click("car2")
	await click("station")
	await click("st3")
	await click("start")
	assert(g.menu=="play" and g.train==2 and g.s.index==4)
	await click("route")
	assert(g.menu=="route")
	await click("back")
	await click("door")
	frames(52)
	assert(g.s.doors>.99 and g.s.dwell>0.)
	await click("door")
	frames(36)
	assert(g.s.doors==0.)
	await click("speed")
	for k in ["key0","key1","key4","key11"]: await click(k)
	assert(g.s.desired==125.)
	frames(30)
	var slider: Rect2 = g.hud.slider
	finger(1,slider.get_center(),true)
	finger(2,Vector2(350,181),true)
	drag(2,Vector2(407,214))
	drag(1,slider.position+slider.size*Vector2(.75,.5))
	finger(1,slider.get_center(),false)
	finger(2,Vector2(407,214),false)
	assert(g.s.desired==227. and absf(g.angles.x)>.1)
	await click("door")
	assert(not g.s.opening)
	await click("stop")
	frames(75)
	assert(g.s.speed==0.)
	await click("camera")
	await click("salon")
	assert(g.mode==4)
	for k in 2:
		await click("lift")
		frames(3)
		assert(g.lift.active)
		for j in 6:
			var a: Vector2 = g.lift.origin()
			var b: Vector2 = g.lift.aim()
			finger(1,a,true)
			drag(1,b)
			finger(1,b,false)
			frames(8)
			assert(g.lift.phase==j+1)
		assert(not g.lift.active and g.mode==(5 if k==0 else 4) and g.cam.transform.is_finite())
	await click("cab")
	g.s.stress=61.
	frames(90)
	assert(g.s.knocking and g.s.walk==1.)
	await click("radio")
	await click("rear")
	assert(g.fleet.guest.visible)
	await click("radio")
	await click("guard")
	frames(6)
	assert(g.s.guard>0. and not g.s.knocking and g.fleet.officer.visible)
	await click("radio")
	await click("speak")
	assert(g.s.intercom>0.)
	await click("panel")
	await click("auto")
	await click("back")
	assert(g.s.auto_stop)
	await click("pause")
	await click("restart")
	assert(not g.lift.active and g.menu=="play")
	for choice in ["fine","check"]:
		g.s.distance=g.s.next_mark+36.
		frames(1)
		assert(g.s.patrol)
		drive(g.s,900)
		frames(2)
		assert(g.menu=="inspect")
		await click(choice)
		assert(g.menu=="play" and not g.s.patrol)
		if choice=="fine": assert(g.s.cash==-250)
		else:
			assert(g.s.probation)
			g.s.target(260.)
			drive(g.s,605)
			assert(g.s.kmh<=86.41)
			drive(g.s,2900)
			assert(g.s.stop_count==1 and not g.s.probation and g.s.cash>=-80)
	var s = sim(2,1)
	s.target(302.)
	drive(s,3600)
	assert(s.failed and s.off>=2.)
	s.reset_after_loss()
	assert(s.at_stop() and not s.failed and s.speed==0.)
	s = sim(2,1)
	s.speed=34.
	s.target(125.)
	s.bird_at=s.distance+113.
	s.horn()
	drive(s,226)
	assert(s.escaped_birds==1 and s.hits==0)
	s.bird_at=s.distance+8.
	s.flew=false
	drive(s,1)
	assert(s.hits==1 and s.feather>0. and s.wear>0. and not s.failed)
	s.stop_now()
	drive(s,480)
	assert(s.kmh==0.)
	for id in 4:
		s = sim(id,0,true)
		for i in 45000:
			if s.desired==0. and s.doors<=.01 and s.left()>50.: s.target(310.)
			s.step(1./60.)
			if s.stop_count==6 or s.failed or s.patrol: break
		assert(s.stop_count==6 and s.missed==0 and not s.failed and s.cash>600)
		print("Circuit ",id,"  stops ",s.stop_count,"  pay ",s.cash)
	# Normal numeric driving accepts targets beyond each dial with no speed clamp.
	# Free driving keeps accelerating through multiple loops even with auto-stop enabled.
	for id in 4:
		s=sim(id,5,false)
		s.target(50000.)
		assert(s.desired==50000.)
		s.speed=load("res://line.gd").DIAL_KMH[id]/3.6
		drive(s,24)
		assert(s.kmh>load("res://line.gd").DIAL_KMH[id] and not s.free_run)
		s.target(-10.)
		assert(s.desired==0.)
		s.target(INF)
		assert(s.desired==0.)
		s=sim(id,5,true)
		s.doors_action()
		drive(s,85)
		s.target(0.,true,true)
		drive(s,15)
		assert(s.speed==0. and s.continuous)
		drive(s,60*20)
		assert(s.kmh>1000. and not s.patrol and not s.failed)
		var prev: float = s.kmh
		for j in 100:
			drive(s,60)
			assert(s.kmh>prev and is_finite(s.kmh) and s.shake<.15)
			assert(s.left()>=-35.01 and s.left()<=960.01)
			assert(s.index==posmod(roundi(s.next_mark/960.),6))
			assert(s.distance<5800. and s.off==0. and s.missed==0 and not s.patrol)
			prev=s.kmh
		print("Unlimited ",id,"  speed ",roundi(s.kmh),"  km/h")
		s.target(1200.,true)
		drive(s,800)
		assert(absf(s.kmh-1200.)<.1 and s.free_run and not s.continuous)
		s.stop_now()
		drive(s,600)
		assert(s.kmh==0. and not s.free_run and not s.continuous and s.auto_stop)
	# Exercise the same keypad and emergency brake used on iPhone.
	g.start()
	await click("speed")
	for k in ["key0","key1","key10","key10","key11"]: await click(k)
	assert(g.s.desired==1200. and not g.s.free_run)
	await click("speed")
	for k in ["key0","key1","key10","key10","express"]: await click(k)
	drive(g.s,1200)
	frames(2)
	assert(absf(g.s.kmh-1200.)<.1 and g.s.free_run)
	await click("speed")
	await click("express")
	drive(g.s,600)
	frames(4)
	assert(g.s.kmh>2000. and g.s.continuous and g.cam.transform.is_finite())
	for tick in 9:
		frames(1)
		assert(g.fleet.dials[1].text=="%d км/ч\nЦель ∞"%roundi(g.s.kmh))
		assert(g.fleet.dials[0].text.ends_with("\n%d м"%maxi(0,roundi(g.s.left()))))
	await click("stop")
	drive(g.s,720)
	frames(2)
	assert(g.s.speed==0. and not g.s.free_run)
	g.train=g.shift_train
	g.start()
	g.s.stop_count=g.shift_goal
	g.save()
	g.save()
	assert(g.s.cash==400 and g.paid)
	g.sound.stop_all()
	g.queue_free()
	await process_frame
	await process_frame
	print("PASS uncapped targets and acceleration, controls, gallery, passenger reactions, patrol outcomes, recovery, birds and 24 stops")
	quit()
