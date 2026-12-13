extends SceneTree
var game
func _initialize(): call_deferred("test")
func tap(control: Button):
	assert(control.is_visible_in_tree())
	for state in [true,false]:
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.position = control.get_global_rect().get_center()
		e.pressed = state
		Input.parse_input_event(e)
		Input.flush_buffered_events()

func frames(count: int):
	for i in count: game._process(0.033333)
func test():
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(974,450)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.start()
	game.choose_train(2)
	for i in 3:
		game.patrol.ticket()
		game.offset = Vector3(5,1.63,3.8)
		frames(1)
		tap(game.alt)
		await process_frame
		await process_frame
		assert(game.traffic.overview)
		var prev := Rect2()
		for sign_button in game.traffic.signs:
			var rect: Rect2 = sign_button.get_global_rect()
			assert(not rect.intersects(prev) and root.get_visible_rect().encloses(rect))
			prev = rect
		tap(game.traffic.signs[i])
		await process_frame
		frames(3)
		assert(not game.platform and not game.traffic.overview)
		assert(game.traffic.lane==i and game.train_type==[2,6,7][i])
		var lane: float = game.world.train.position.x
		assert(absf(game.eye.position.x-lane)<0.25)
		tap(game.roof)
		frames(2)
		tap(game.act)
		frames(68)
		assert(game.deck.live and game.driving)
		assert(game.deck.kind==game.train_type)
		game.deck.highlight(0,true)
		game.deck.highlight(1,true)
		frames(63)
		assert(absf(game.eye.position.x-lane)<1.9)
		game.stick_vector = Vector2.UP
		frames(180)
		game.stick_vector = Vector2.ZERO
		assert(not game.deck.live and game.driving and game.speed>0.0)
		assert(absf(game.eye.position.x-lane)<0.25)
		print("Checked ",game.Fleet.NAMES[game.train_type]," lane ",i," direction ",game.direction," in cabin ",game.eye.position)
		game.elapsed = game.duration-0.1
		frames(10)
		assert(not game.driving)
		game.secondary()
		assert(game.platform)
		await process_frame
	print("PASS three lanes and moving returns")
	quit()
