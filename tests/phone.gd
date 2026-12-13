extends SceneTree
var g
func _initialize(): call_deferred("test")
func tap(b):
	assert(b.is_visible_in_tree())
	for state in [true,false]:
		var e := InputEventScreenTouch.new()
		e.index=0
		e.position=b.get_global_rect().get_center()
		e.pressed=state
		Input.parse_input_event(e)
		Input.flush_buffered_events()
func press(title):
	await process_frame
	await process_frame
	for b in g.menu.get_children():
		if b is Button and b.text.begins_with(title):
			tap(b)
			print(title)
			return
	print("MISSING ",title," / ",g.page_name)
	quit(1)
func check():
	for frame in 14: g._process(0.03)
	assert(g.held_phone.visible and g.held_phone.lift==1.0)
	await process_frame
	await process_frame
	print("page ",g.page_name," / ",g.screen.get_global_rect()," readout ",g.console.readout.get_global_rect()," ",g.console.readout.text)
	assert(g.screen.visible and g.screen.size.x==273 and g.console.readout.size.y==398)
	tap(g.console.readout.dismiss)
	await process_frame
	await process_frame
	assert(not g.screen.visible)
func test():
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(974,450)
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	await press("Начать у вокзала")
	await process_frame
	await process_frame
	tap(g.phone)
	await check()
	tap(g.phone)
	for frame in 14: g._process(0.03)
	await process_frame
	await process_frame
	tap(g.console.readout.apps)
	await press("Скорость и статистика")
	await check()
	g.patrol.ticket()
	g.board()
	g.choose_train(2)
	g.depart()
	for i in 200:g._process(.05)
	tap(g.phone)
	await check()
	g.roof_action()
	for i in 80:g._process(.03)
	tap(g.phone)
	for i in 90:g._process(.03)
	await check()
	print("roof ",g.deck.live," at ",g.speed*3.6)
	assert(g.deck.live)
	g.stick_vector = Vector2.UP
	for i in 205: g._process(.03)
	g.stick_vector = Vector2.ZERO
	await process_frame
	await process_frame
	assert(not g.deck.live)
	g.launch_drone()
	tap(g.phone)
	await check()
	g.land()
	g.console.toggle()
	g.console.get_remote()
	await process_frame
	await process_frame
	tap(g.phone)
	await check()
	print("passed")
	quit()
