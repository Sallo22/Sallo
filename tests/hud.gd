extends SceneTree
var g
var rx := RegEx.new()
func _initialize(): call_deferred("test")
func frames(num):
	for i in num: g._process(0.03333)
func check(name):
	frames(2)
	g.until=0
	frames(1)
	var visible := []
	assert(not g.screen.visible)
	for child in g.ui.find_children("*","Control",true,false):
		if not child.is_visible_in_tree() or not (child is Label or child is Button): continue
		var text: String = child.text
		if text.length()>0: visible.append(text)
		assert(rx.search(text)==null,"Unwanted statistics in "+name+" "+text)
	assert(rx.search(g.world.dial.text)==null)
	print(name," | ",visible)
func test():
	rx.compile("км/ч|[0-9]+ *(м$|с$|%|₽)|HP|[Пп]ерегонов|[Пп]ройдено|[Зз]доровье|Цель")
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	await process_frame
	g.start()
	check("outside")
	g.offset = Vector3(17,1.63,5.68)
	g.yaw = PI/2
	g.pitch = -0.07
	g.crowd.hearts=68
	g.patrol.hall().crew[0].health=40
	check("station")
	g.patrol.ticket()
	g.board()
	g.choose_train(2)
	check("board")
	g.console.toggle()
	frames(2)
	g.interact()
	for i in 4: g.console.faster()
	frames(265)
	check("cab")
	g.console.exit_cab()
	g.console.set_operator(false)
	check("car")
	g.sit()
	check("seat")
	g.stand()
	g.launch_drone()
	check("drone")
	g.land()
	g.roof_action()
	frames(55)
	check("roof")
	g.open_phone()
	frames(52)
	print("Dashboard ",g.console.readout.text)
	assert(g.console.readout.text.contains("км/ч") and g.speed>15)
	g.open_phone()
	check("after phone")
	g.roof_action()
	g.elapsed=g.duration-0.01
	frames(12)
	check("arrival")
	g.secondary()
	check("platform")
	print("PASS")
	quit()
