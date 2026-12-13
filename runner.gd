extends RefCounted

var game
var dash: Button
var boot: Button
var low: Button
var launch: Button
var slide := false
var stamina := 100.
var tired := false
var sprint := false
var wait := 0.
var cadence := 0.
var breath_time := 0.
var defeated := false

func setup(session):
	game = session
	dash = game.button("Бег",noop,game.ui)
	dash.button_down.connect(set_dash.bind(true))
	dash.button_up.connect(set_dash.bind(false))
	boot = game.button("Ногой",game.crowd.kick,game.ui)
	low = game.button("Лечь",toggle_low,game.ui)
	launch = game.button("Магнитный подъём",ascend,game.ui,true)
	hide_controls()

func noop():
	pass

func set_dash(on: bool):
	slide = on

func toggle_low():
	if game.deck.live: game.deck.prone = not game.deck.prone

func ascend():
	if not game.platform or not game.traffic.available(0): return
	if not game.patrol.paid and game.patrol.state==0:
		game.patrol.gate()
		return
	game.board()
	if game.platform or not game.Fleet.is_field(game.train_type): return
	game.roof_action()
	game.deck.manual_start()
	game.toast("Заряжай поле поочерёдными касаниями",3.1)

func resize():
	var sz: Vector2 = game.get_viewport().get_visible_rect().size
	dash.position = Vector2(63,sz.y-214)
	dash.size = Vector2(113,48)
	boot.position = Vector2(sz.x-478,sz.y-91)
	boot.size = Vector2(102,56)
	low.position = Vector2(56,18)
	low.size = Vector2(124,48)
	launch.position = Vector2(sz.x-255,sz.y-210)
	launch.size = Vector2(198,46)

func hide_controls():
	slide = false
	sprint = false
	for b in [dash,boot,low,launch]: b.hide()
	game.crowd.leg.hide()

func refresh():
	var free: bool = not game.drone and not game.sitting and not game.console.in_cab and not game.console.operator
	dash.visible = free and not game.deck.live
	if not dash.visible: slide = false
	dash.text = "Отдых" if tired else ("Бегу" if sprint else "Бег")
	boot.visible = game.hit_button.visible
	low.visible = game.deck.live and game.deck.lift>=1 and not game.deck.returning and not game.deck.falling
	low.text = "Встать" if game.deck.prone else "Лечь"
	launch.visible = game.platform and free and game.by_door() and game.traffic.available(0) and game.Fleet.is_field(game.traffic.roster[0])

func pace(dt: float,moving: bool) -> float:
	var fast: bool = (slide or Input.is_key_pressed(KEY_SHIFT)) and moving and not tired
	sprint = fast
	wait = maxf(0,wait-dt)
	breath_time = maxf(0,breath_time-dt)
	if fast:
		stamina = maxf(0,stamina-dt*14.5)
		wait = 0.88
		if stamina<=0:
			tired = true
			game.toast("Надо отдышаться",1.)
	elif wait==0:
		stamina = minf(100.,stamina+dt*(10 if moving else 16))
		if stamina>=34: tired = false
	if stamina<45 and breath_time<=0:
		game.audio.breathe(stamina)
		breath_time = 0.86+stamina*0.011
	if game.platform: return 6.85 if fast else (2.5 if tired else 3.25)
	return 4.65 if fast else 1.94

func footsteps(distance: float):
	cadence += distance
	var stride := 1.76 if sprint else 1.13
	if cadence>=stride:
		cadence = fmod(cadence,stride)
		game.audio.footfall(sprint,game.platform)
		if sprint:
			for p in game.crowd.nearby:
				if is_instance_valid(p) and p.role==0 and p.fallen==0 and game.eye.global_position.distance_to(p.global_position)<3.05:
					p.notice = 0.76

func lose(reason: String):
	if defeated: return
	defeated = true
	game.silent = false
	game.ui.show()
	game.crowd.vignette.color.a = 0.18
	game.clear_page("Поездка окончена")
	game.caption(reason,22)
	game.caption("Станция "+game.Route.NAMES[game.station],16)
	game.button("Начать со станции",retry,game.menu,true)
	game.audio.update(0)
	game.audio.note(0.43)

func retry():
	game.checkpoint = game.station
	var err: int = game.get_tree().reload_current_scene()
	if err!=OK: game.toast("Ошибка загрузки %d"%err)
