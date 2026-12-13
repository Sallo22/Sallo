extends SceneTree
var game
func _initialize(): call_deferred("test")

func frames(count: int):
	for j in count: game._process(0.05)

func press(b,down: bool,id: int):
	var e := InputEventScreenTouch.new()
	e.position = b.get_global_rect().get_center()
	e.index = id
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func test():
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(974,450)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	game.start()
	game.patrol.ticket()
	game.yaw = PI/2
	for z in game.patrol.hall().LANES:
		game.offset = Vector3(16,1.63,z)
		game.velocity = Vector3.ZERO
		game.stick_vector = Vector2.UP
		frames(42)
		assert(game.offset.x<10.5 and absf(game.offset.z-z)<0.02)
		game.stick_vector = Vector2.DOWN
		frames(56)
		assert(game.offset.x>15.0)
	print("All 4 turnstiles in both directions")
	game.stick_vector = Vector2.ZERO
	game.velocity = Vector3.ZERO
	game.offset = Vector3(6,1.63,0)
	game.traffic.restart()
	game.traffic.open()
	for i in 41: game.traffic.schedule(1.)
	frames(1)
	assert(not game.traffic.available(0))
	assert(game.traffic.available(2))
	game.traffic.select(0)
	assert(game.traffic.overview and game.platform and absf(game.world.train.position.z)>54)
	game.traffic.close()
	assert(game.patrol.hall().visible)
	game.traffic.restart()
	frames(1)
	press(game.runner.dash,true,1)
	game.stick_vector = Vector2.UP
	game.yaw = 0.
	frames(14)
	assert(game.velocity.length()>6.2 and game.runner.stamina<99)
	frames(134)
	assert(game.runner.tired)
	press(game.runner.dash,false,1)
	game.stick_vector = Vector2.ZERO
	frames(84)
	assert(not game.runner.tired and game.runner.stamina>35)
	game.offset = Vector3(3.41,1.63,0)
	game.velocity = Vector3.ZERO
	frames(1)
	assert(game.runner.launch.visible)
	press(game.runner.launch,true,0)
	press(game.runner.launch,false,0)
	frames(2)
	assert(game.deck.manual and game.deck.live)
	for i in 5:
		var hand = game.deck.pads[i%2]
		press(hand,true,1)
		frames(3)
		press(hand,false,1)
		frames(4)
	assert(game.deck.lift==1 and not game.deck.manual)
	press(game.runner.low,true,0)
	press(game.runner.low,false,0)
	frames(12)
	assert(game.deck.prone and game.deck.flatten==1. and game.eye.position.y<4.2)
	game.roof_action()
	game.secondary()
	game.traffic.restart()
	game.offset = Vector3(6,1.63,0)
	for i in 4:
		if i<3: game.crowd.punch()
		else: game.crowd.kick()
		assert(game.crowd.sequence==i)
		game.crowd.punch_time = -1
	var actor = game.patrol.hall().public_flow[4]
	actor.fallen = 1.
	actor.health = 0
	frames(135)
	assert(actor.fallen>0 and actor.health==0 and actor.rotation.x< -1.2)
	game.patrol.state = game.patrol.Phase.POLICE
	game.offset = Vector3(5,1.63,-32)
	frames(72)
	assert(game.patrol.state==game.patrol.Phase.CALM)
	game.patrol.state = game.patrol.Phase.POLICE
	game.board()
	game.roof_action()
	game.depart()
	frames(157)
	assert(game.patrol.following and game.patrol.guide.visible and game.patrol.altitude>1)
	game.patrol.escape()
	game.elapsed = game.duration*0.49
	frames(148)
	assert(game.runner.defeated and game.deck.falling and game.screen.visible)
	game.runner.retry()
	await process_frame
	await process_frame
	game = current_scene
	assert(is_instance_valid(game) and game.platform and not game.greeting and not game.runner.defeated)
	print("PASS timetable, sprint, hand input, prone, attacks, persistent fall, pursuit, slip, retry")
	quit()
