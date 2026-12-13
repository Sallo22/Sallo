extends Control
# All numeric trip information lives inside this instrument.
const PAPER = Color("f5f8ff")
const SUB = Color("a6b3c2")
const MINT = Color("57e3bc")
const INK = Color("10181e")
var game
var text := ""
var shell := StyleBoxFlat.new()
var face := StyleBoxFlat.new()
var island := StyleBoxFlat.new()
var card := StyleBoxFlat.new()
var apps: Button
var dismiss: Button

func box(style: StyleBoxFlat,color: Color,radius: int):
	style.bg_color = color
	style.set_corner_radius_all(radius)

func setup(session):
	game = session
	box(shell,Color("080b0f"),32)
	shell.border_color = Color("707780")
	shell.set_border_width_all(2)
	shell.shadow_color = Color("00000092")
	shell.shadow_size = 12
	shell.shadow_offset = Vector2(0,6)
	box(face,INK,26)
	box(island,Color("030507"),10)
	box(card,Color("1c2a33"),15)
	apps = game.button("Меню",game.home,self)
	dismiss = game.button("Закрыть",game.screen.hide,self,true)
	apps.add_theme_stylebox_override("normal",game.style("27343e",16))
	dismiss.add_theme_stylebox_override("normal",game.style("68e0be",16))
	apps.position = Vector2(19,336)
	dismiss.position = Vector2(135,336)
	apps.size = Vector2(109,44)
	dismiss.size = Vector2(119,44)
	custom_minimum_size = Vector2(273,398)
	size = custom_minimum_size

func label(s: String,x: float,y: float,sz: int,col: Color=PAPER,centered := false):
	var f := ThemeDB.fallback_font
	if centered: x -= f.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x * 0.5
	draw_string(f,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,col)

func _draw():
	if not is_instance_valid(game): return
	var console = game.console
	var cur := roundi(game.speed*3.6)
	var remain := absf(game.train_z+(game.station+game.direction)*game.Route.LENGTH)
	var prog := clampf(1.0-remain/game.Route.LENGTH,0,1)
	var next: String = game.Route.NAMES[game.station+game.direction]
	var from: String = game.Route.NAMES[game.station]
	var y: float = (size.y-398)*0.5
	draw_set_transform(Vector2(0,y))
	draw_style_box(shell,Rect2(0,0,273,398))
	draw_style_box(face,Rect2(6,6,261,386))
	draw_style_box(island,Rect2(104,12,65,16))
	draw_circle(Vector2(157,20),3,Color("192631"))
	label("М3",26,27,13,MINT)
	label("%d ₽"%game.stat("cash"),216,27,13,PAPER,true)
	label(game.Fleet.NAMES[game.train_type].to_upper(),136,57,14,MINT,true)
	label(str(cur),136,119,63,PAPER,true)
	label("км/ч",136,137,13,SUB,true)
	draw_style_box(card,Rect2(18,150,237,85))
	label(from,26,172,13)
	label(next,204,172,13,PAPER,true)
	draw_line(Vector2(33,189),Vector2(239,189),Color("45545e"),4,true)
	draw_line(Vector2(33,189),Vector2(33+206*prog,189),MINT,4,true)
	draw_circle(Vector2(33,189),4,MINT)
	draw_circle(Vector2(239,189),4,SUB)
	draw_circle(Vector2(33+206*prog,189),6,PAPER)
	var eta := ""
	if game.driving and not console.operator:
		eta = "  •  %d с"%ceili(game.duration-game.elapsed)
	label("До станции  %d м"%ceili(remain)+eta,136,220,14,MINT,true)
	var elapsed := int(console.ride_time)
	var vals := ["%d км/ч"%roundi(console.top),"%.2f км"%(console.odometer/1000),"%02d:%02d"%[elapsed/60,elapsed%60]]
	for i in 3:
		label(["Пик","Пройдено","В пути"][i],54+82*i,256,12,SUB,true)
		label(vals[i],54+82*i,276,14,PAPER,true)
	var detail := "Перегонов  %d"%game.stat("rides")
	if game.deck.live: detail = "Поле  %d%%"%roundi(game.deck.charge*100)
	elif game.platform: detail = "Силы  %d%%"%roundi(game.runner.stamina)
	elif console.operator: detail = "Цель  %d км/ч"%console.throttle
	label(detail+"   •   Здоровье  %d"%game.crowd.hearts,136,303,13,PAPER,true)
	label("Билет действует" if game.patrol.paid else "Без билета",136,322,13,MINT if game.patrol.paid else SUB,true)
	draw_line(Vector2(100,385),Vector2(173,385),PAPER,3,true)

func refresh():
	text = "%d км/ч"%roundi(game.speed*3.6)
	queue_redraw()
