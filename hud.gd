extends Control
const MILK := Color("fbfcf1")
const LIME := Color("79f5c2")
const INK := Color("0d1924")
const SLATE := Color("20313f")
const STOP := Color("ff7949")
const HINT := Color("bdc6c6")
const GLASS := Color("0d1822b5")
const Line = preload("res://line.gd")
const Sim = preload("res://service.gd")
var g
var base: Font
var bold: FontVariation
var buttons := {}
var down := {}
var side := 52.
var w := 1000.
var h := 480.
var styles := {}
var glance := -1
var throttle := -1
var previous := Vector2.ZERO
var slider := Rect2()
var dial_span := 1.
var pin := ""
var tab := 0
var return_to := "home"

func setup(session):
	g = session
	base = ThemeDB.fallback_font
	bold = FontVariation.new()
	bold.base_font = base
	bold.variation_embolden = .75
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(release)
	layout()

func layout():
	w = size.x
	h = size.y
	side = maxf(52.,(w-1150.)*.35)
func rect(x: float,y: float,dx: float,dy: float,tint: Color,radius:=0):
	if radius==0:
		draw_rect(Rect2(x,y,dx,dy),tint)
		return
	if not styles.has(radius):
		var fresh := StyleBoxFlat.new()
		fresh.bg_color = Color.WHITE
		fresh.set_corner_radius_all(radius)
		fresh.corner_detail = 10
		styles[radius] = fresh
	var skin: StyleBoxFlat = styles[radius]
	skin.bg_color = tint
	draw_style_box(skin,Rect2(x,y,dx,dy))

func label(s: String,x: float,y: float,sz: int,col:=MILK,align:=0,strong:=false,shade:=false):
	var font: Font = bold if strong else base
	var width := font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x if align!=0 else 0.
	var at := Vector2(roundf(x-width*align*.5),roundf(y))
	if shade: draw_string_outline(font,at,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,5,Color("111820ad"))
	draw_string(font,at,s,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,col)

func slant(s: String,x: float,y: float,sz: int,col:=MILK):
	draw_set_transform_matrix(Transform2D(Vector2.RIGHT,Vector2(-.21,1),Vector2(x,y)))
	label(s,0,0,sz,col,0,true)
	draw_set_transform_matrix(Transform2D.IDENTITY)

func stripe(p: Vector2,dx: float,dy: float,col: Color):
	var a := Vector2(dy*.29,-dy)
	draw_colored_polygon(PackedVector2Array([p,p+a,p+a+Vector2(dx,0),p+Vector2(dx,0)]),col)

func hit(id: String,x: float,y: float,dx: float,dy: float):
	buttons[id] = Rect2(x,y,dx,dy)

func button(id: String,s: String,x: float,y: float,dx: float,dy: float,primary:=false,sz:=17):
	var selected := down.values().has(id)
	rect(x,y,dx,dy,(LIME if primary else SLATE).darkened(.18 if selected else 0.),12)
	label(s,x+dx*.5,y+dy*.5+sz*.34,sz,INK if primary else MILK,1,true)
	hit(id,x,y,dx,dy)

func back_button():
	button("back","‹   Назад",side,h*.5-208,110,44,false,16)

func pill(id: String,s: String,x: float,y: float,dx: float,on:=false):
	rect(x,y,dx,44,LIME if on else GLASS,18)
	label(s,x+dx*.5,y+28,15,INK if on else MILK,1,true)
	hit(id,x,y,dx,44)

func _draw():
	if not g: return
	buttons.clear()
	layout()
	match g.menu:
		"play": driving()
		"home","station","select": home()
		"pause","inspect","loss","route","systems","games","panel","camera","radio","options","help","speed": overlay()

func home():
	var y := (h-480.)*.5
	var edge := side+380.
	draw_colored_polygon(PackedVector2Array([Vector2.ZERO,Vector2(edge+35,0),Vector2(edge-13,h),Vector2(0,h)]),Color("0a1620f7"))
	if g.menu=="home":
		for j in 3: stripe(Vector2(side+2+j*9,y+49),5,16,LIME if j==0 else STOP)
		label("ЛИНИЯ   М6      /      МАШИНИСТ",side+39,y+46,14,HINT,0,true)
		slant("ВИРАЖ",side,y+124,73)
		stripe(Vector2(side+302,y+123),12,52,LIME)
		stripe(Vector2(side+321,y+123),7,52,STOP)
		label("СОСТАВ",side,y+163,13,HINT,0,true)
		button("prev","‹",side,y+177,48,48,false,24)
		button("select",Line.ROSTER[g.train],side+55,y+177,218,48,false,18)
		button("next","›",side+280,y+177,48,48,false,24)
		button("station","Старт    /    "+Line.NAMES[g.from],side,y+237,328,45,false,16)
		button("roam","Свободный рейс",side,y+298,194,60,true,17)
		button("start","По графику",side+201,y+298,127,60,false,15)
		button("options","Настройки",side,y+370,160,50,false,16)
		button("help","Управление",side+168,y+370,160,50,false,16)
		label("Остановки   %d     /     Баланс   %d ₽"%[g.served,g.earned],side,y+452,14,HINT)
		rect(w-side-326,28,326,68,Color("0c1924e6"),14)
		label("ЗАДАНИЕ ДНЯ",w-side-305,54,12,HINT,0,true)
		if Line.STRAIGHT[g.from]!="":
			rect(w-side-321,h-146,321,42,Color("0c1924e6"),14)
			label("%s   •   %.2f км"%[Line.STRAIGHT[g.from],Line.straight_left(Line.MARK[g.from])*.001],w-side-160,h-119,15,LIME,1,true)
		label(g.shift_text(),w-side-305,78,15,LIME,0,true)
	elif g.menu=="station":
		back_button()
		slant("СТАНЦИИ",side,y+123,39)
		draw_line(Vector2(side+16,y+158),Vector2(side+16,y+415),SLATE,4)
		for j in 6:
			var yy := y+159+j*52.
			if g.from==j: rect(side+36,yy-20,296,44,SLATE,11)
			draw_circle(Vector2(side+16,yy),9,Color(Line.TINT[j]),true,-1,true)
			if g.from==j: draw_circle(Vector2(side+16,yy),13,MILK,false,1.9,true)
			label(Line.NAMES[j],side+51,yy+7,17,MILK,0,true)
			label(Line.PLACES[j],side+322,yy+6,13,HINT,2)
			hit("st%d"%j,side,yy-22,334,47)
	else:
		back_button()
		slant("СОСТАВЫ",side,y+126,42)
		for i in 4:
			var yy := y+151+i*72
			button("car%d"%i,"",side,yy,332,58,i==g.train)
			label(Line.ROSTER[i],side+18,yy+36,20,INK if g.train==i else MILK,0,true)
			label("%d ваг.   /   ∞"%Line.LENGTH[i],side+309,yy+35,16,INK if g.train==i else HINT,2)
	rect(w-side-321,h-96,321,69,Color("0c1924e6"),14)
	stripe(Vector2(w-side-300,h-43),6,34,Color(Line.PAINT[g.train]))
	label(Line.TYPE[g.train],w-side-276,h-64,18,MILK,0,true)
	label("%d ваг.   /   %s"%[Line.LENGTH[g.train],Line.PLACES[g.from]],w-side-276,h-42,14,HINT)
	label("∞",w-side-43,h-62,26,LIME,1,true)
	label("км/ч",w-side-43,h-42,12,HINT,1)

func toast(s: String,cy: float,col:=MILK):
	var width := minf(w-56,base.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+41.)
	rect((w-width)*.5,cy-19,width,38,Color("08151fea"),12)
	label(s,w*.5,cy+5,15,col,1,true)

func driving():
	var s = g.s
	if g.dim and s.off==0.: return
	if s.off>0.:
		toast("Сход с рельсов",h*.20,STOP)
		return
	if g.lift.active:
		lift_view()
		return
	var mid := w*.5
	var y := h-83.
	pill("pause","Ⅱ",side,18,53)
	pill("camera","Обзор",side+61,18,91)
	if s.roam: pill("games","Заезды",side+160,18,97,s.challenge.mode!=0)
	pill("panel","Пульт",w-side-96,18,96)
	pill("radio","Связь",w-side-202,18,98,s.knocking or s.walk>.01)
	var status := "%s    •    %d м"%[Line.NAMES[s.index],maxi(0,roundi(s.left()))]
	if s.opening and not s.venting: status = "Идёт посадка" if s.boarding>.0 or s.doors<.998 else "Двери открыты"
	elif s.patrol: status = "Перехват" if s.close_time>0 else "Патруль    •    %d м"%ceili(s.police_gap)
	elif s.probation: status = "Проверка    /    "+Line.NAMES[s.index]
	elif s.free_run: status = "∞    /    "+status
	elif s.auto_stop: status = "А   /   "+status
	elif s.roam: status = "М6   /   "+status
	rect(mid-146,17,292,46,Color("0c1924df"),17)
	label(status,mid-6,47,17,STOP if s.patrol else MILK,1,true)
	label("›",mid+123,47,20,HINT,1,true)
	hit("route",mid-146,17,292,46)
	if s.talk_time>0.: toast(s.speech,135.,Color("ffdeaa"))
	var warning := ""
	var tone := MILK
	if s.patrol and s.close_time>0.:
		warning = "Патруль рядом    •    Остановка"
		tone = STOP
	elif s.bend_risk>.07:
		warning = "Снизь скорость    /    Неустойчивый состав"
		tone = STOP
		rect(mid-116,109,232,4,SLATE,2)
		rect(mid-116,109,232*minf(1.,s.bend_risk),4,STOP,2)
	elif s.bird_at-s.distance<169. and not s.flew:
		warning = "Стая на пути    •    Нажми «Гудок»"
		tone = LIME
	elif s.event_time>0.: warning = s.event
	elif not s.sheltered() and s.kmh>s.approach()+4.:
		warning = "Поворот    /    До %d км/ч"%floori(s.approach())
		tone = STOP
	elif s.left()<s.speed*s.speed/(1.82*Line.BRAKE[s.kind])+25. and s.speed>.1 and not s.auto_stop and not s.free_run and not s.roam:
		warning = "Станция близко    /    Тормози"
		tone = Color("ffda8b")
	elif absf(s.left())<=35. and s.can_open() and not s.opening: warning = "Открой двери для посадки"
	elif s.knocking: warning = "Пассажир у кабины    /    Связь"
	if warning=="" and s.roam and s.challenge.mode==0 and s.challenge.result_time<=0. and g.cam_time<5.4 and Line.straight_left(s.distance)>350.:
		warning = "Прямая  %.2f км"%[Line.straight_left(s.distance)*.001]
		tone = LIME
	if warning!="": toast(warning,87.,tone)
	if s.feather>0. and g.mode==0:
		for i in 9:
			var p := Vector2(w*.59,h*.36)
			var col := Color(.71,.91,.98,.18*minf(1.,s.feather))
			for j in 4:
				var b := p+Vector2.RIGHT.rotated(.698*i+.14*sin(i*8+j*4))*(16.+j*7.)
				draw_line(p,b,col,1.4,true)
				p = b
	var task = s.challenge
	if task.mode!=0 or task.result_time>0.:
		var good: bool = task.green() or task.scored or (task.mode==2 and absf(s.kmh-task.cruise)<=5.)
		var message_y := h*.532 if g.mode==0 else y-34.
		toast(task.summary(s),message_y,LIME if good or task.mode==0 else MILK)
	pill("horn","Гудок",side,y,112,s.horns>.1 or task.green())
	pill("door","Закрыть" if s.opening else "Двери",side+120,y,117,s.can_open() or s.opening)
	pill("stop","Тормоз",w-side-127,y,127,s.emergency)
	if s.patrol and g.mode!=2: pill("patrol","Патруль",w-side-127,y-55,127)
	elif g.mode==5: pill("lift","Вниз",w-side-127,y-55,127)
	elif g.mode in [3,4]: pill("cab","В кабину",w-side-127,y-55,127)
	elif s.knocking: pill("rear","К двери",w-side-127,y-55,127)
	if s.roam:
		var turbo: String = "Форсаж" if s.boost_cd<=0. else ("Тяга  %.1f"%s.boost_left if s.boost_left>0. else "Заряд  %d"%ceili(s.boost_cd))
		var free_slot: bool = g.mode in [0,1,2,7,8] and not s.knocking
		pill("boost",turbo,w-side-(122 if free_slot else 250),y-55,117,s.boost_left>0.)
	if s.venting or g.mode==7:
		pill("doorview" if g.mode!=7 else "side","У двери" if g.mode!=7 else ["Обе","Справа","Слева"][s.side],side+120,y-55,117)
	var x := side+247
	var span := w-side*2.-386.
	rect(x,y-6,span,56,Color("0b1824e8"),17)
	var actual := Line.speed_text(s.kmh)
	label(actual,x+41,y+24,22 if actual.length()<6 else 15,LIME,1,true)
	label("км/ч",x+41,y+40,11,HINT,1)
	var bar := x+88
	var width := span-178.
	if throttle<0:
		dial_span = maxf(Line.DIAL_KMH[s.kind],maxf(s.kmh,s.desired))
	var thumb: float = bar+width*(1. if s.continuous else clampf(s.desired/dial_span,0.,1.))
	rect(bar,y+20,width,5,Color("4b5c66"),2)
	rect(bar,y+20,maxf(1.,thumb-bar),5,LIME,2)
	for j in 11:
		draw_line(Vector2(bar+j*width*.1,y+11),Vector2(bar+j*width*.1,y+15),HINT,1.22,true)
	draw_circle(Vector2(thumb,y+22),11.,MILK,true,-1,true)
	var goal: String = s.target_text()
	label(goal,x+span-43,y+23,19 if goal.length()<6 else 15,LIME if s.free_run else MILK,1,true)
	label("ЦЕЛЬ" if s.free_run else "ЦЕЛЬ  ∞",x+span-43,y+40,11,LIME,1,true)
	slider = Rect2(bar,y-5,width,54)
	hit("speed",x+span-75.,y-6,75.,56.)
	if g.mode in [1,2,5,7,8]:
		pill("cab","В кабину",side,y-55,116)
	if g.mode==4: pill("lift","Наверх",side,y-55,118)

func lift_view():
	var l = g.lift
	rect(0,0,w,h,Color("091e2a72"))
	for i in 12:
		var y := fposmod(i*88.+l.progress*455.,h)
		rect(w*.199,y,w*.602,2.,Color("53f7ee2c"))
	for x in [.193,.807]: rect(x*w,0,3.,h,Color("a7ffebaa"))
	pill("cancel","Назад",side,18,99)
	label("МАГНИТНЫЙ ЛИФТ",w*.5,46,17,LIME,1,true)
	for j in 6: rect(w*.5-88+j*30,62,24,4,LIME if j<l.phase else SLATE,2)
	if l.phase<6:
		var a: Vector2 = l.origin() if l.finger<0 else l.position2d
		var b: Vector2 = l.aim()
		draw_dashed_line(a,b,Color("b8fce09b"),2.,7.,true,true)
		draw_circle(b,36.+3.*sin(g.time*5.),LIME,false,3.,true)
		draw_circle(b,23.,Color("c7fcea61"),true,-1,true)
		draw_circle(a,39.,Color("75fbe553"),true,-1,true)
		draw_circle(a,39.,MILK,false,2.,true)
		label("Л" if l.path[l.phase]==0 else "П",a.x,a.y+7,19,MILK,1,true,true)
	label("Перетащи светящийся круг в кольцо",w*.5,h-42,17,MILK,1,true,true)
	pill("stop","Тормоз",w-side-124,h-81,124)

func overlay():
	var sim = g.s
	var x := w*.5-203.
	var y := (h-424.)*.5
	rect(0,0,w,h,Color("030f1a86"))
	rect(x-22,y-4,450,432,Color("0c1924fb"),24)
	var mid := w*.5
	var title: String = {"systems":"Системы поезда","games":"Заезды","route":"Линия  М6","pause":"Пауза","loss":"Сход с рельсов","inspect":"Перехват","panel":"Пульт машиниста","camera":"Обзор","radio":"Связь","speed":"Целевая скорость","help":"Управление","options":"Настройки"}[g.menu]
	label(title,mid,y+42,26,LIME,1,true)
	match g.menu:
		"pause":
			label("М6   /   "+Line.ROSTER[g.train]+"     •     "+str(sim.stop_count)+" ост.",mid,y+79,18,MILK,1,true)
			label("Пик   %d км/ч      •      Рейс   %d ₽"%[roundi(sim.peak),sim.cash],mid,y+108,15,HINT,1)
			for i in 5: button(["go","options","help","restart","home"][i],["Продолжить","Звук и графика","Управление","Начать заново","Выбрать состав"][i],x,y+132+i*56,406,48,i==0)
		"route":
			var bx := x+26
			var by := y+85
			var inc := 34.
			draw_line(Vector2(bx,by),Vector2(bx,by+inc*5.),SLATE,4.)
			for j in 6:
				var station: int = (sim.index+j)%6
				var sy := by+inc*j
				var state: int = sim.logbook[station]
				var col := LIME if j==0 else MILK
				if j==0: rect(x,y+67,406,34,SLATE,12)
				draw_circle(Vector2(bx,sy),8,Color(Line.TINT[station]),true,-1,true)
				if j==0: draw_circle(Vector2(bx,sy),11,LIME,false,1.8,true)
				label(Line.NAMES[station],bx+26,sy+6,16,col,0,true)
				var note: String = Line.PLACES[station]
				if j==0: note = "%d м"%maxi(0,roundi(sim.left()))
				elif state!=0: note = "Посадка" if state>0 else "Пропуск"
				label(note,x+390,sy+5,14,STOP if j>0 and state<0 else HINT,2)
			label("Серия   %d      •      Рекорд   %d      •      Круг   +300 ₽"%[sim.chain,g.best_chain],mid,y+294,15,MILK,1)
			label("ЗАДАНИЕ ДНЯ",mid,y+320,12,HINT,1,true)
			label(g.shift_text(),mid,y+345,16,LIME,1,true)
		"camera":
			for i in 6:
				button(["cab","chase","patrol","rear","salon","lift"][i],["Кабина","Снаружи","Патруль" if sim.patrol else "С высоты","К двери","Салон","Вниз" if g.mode==5 else "Панорама"][i],x+(i%2)*206,y+75+floori(i/2.)*64,199,55,g.mode==i)
			button("doorview","У дверей",x,y+267,199,46,g.mode==7)
			button("duelview","Два пути",x+206,y+267,200,46,g.mode==8)
			button("clean","Скрыть интерфейс",x,y+318,406,42)
		"panel":
			label("Следующая    /    "+Line.NAMES[sim.index],mid,y+76,16,MILK,1)
			label("Пассажиры   %d     •     Тревога   %d%%"%[sim.seats,roundi(sim.stress)],mid,y+103,16,HINT,1)
			label("Состояние состава   %d%%"%roundi((1.-sim.wear)*100.),mid,y+128,16,MILK,1)
			if sim.free_run: label("∞   Автостоп на паузе до остановки",mid,y+172,17,LIME,1,true)
			else: button("auto","Автостоп    /    "+("Вкл" if sim.auto_stop else "Выкл"),x,y+145,406,46,sim.auto_stop)
			button("speed","Задать скорость",x,y+201,199,46)
			button("repair","Осмотр",x+206,y+201,200,46)
			button("lamp","Фары   "+("Вкл" if g.lights else "Выкл"),x,y+256,199,46)
			button("day","Рассвет" if g.world.night else "Ночь",x+206,y+256,200,46)
			button("lift","Спуститься" if g.mode==5 else "Наверх",x,y+311,199,44)
			button("systems","Системы",x+206,y+311,200,44,true)
		"systems":
			label("Двери на ходу открываются за стеклом",mid,y+76,15,HINT,1)
			button("rain","Дождь",x,y+101,199,48,sim.rain)
			button("wipers","Дворники",x+206,y+101,200,48,sim.wipers)
			button("cabinlight","Свет в кабине",x,y+161,199,48,sim.cabin_light)
			button("coast","Выбег",x+206,y+161,200,48,sim.coasting)
			button("side","Двери на ходу   /   "+["Обе стороны","Справа","Слева"][sim.side],x,y+221,406,48)
			button("doorview","Вид у двери",x,y+281,199,48)
			if sim.roam: button("steady","Стабилизация",x+206,y+281,200,48,sim.stabilizer,16)
			else: button("duelview","Два пути",x+206,y+281,200,48)
		"games":
			var task = sim.challenge
			var record: String = "%.1f с"%g.record if g.record>0. else "—"
			label("Победы   %d    •    Рекорд дуэли   %s"%[g.total_wins,record],mid,y+77,16,HINT,1)
			for k in 3:
				var sy := y+96+k*70
				var chosen: bool = task.mode==k+1
				button("game"+str(k+1),"",x,sy,406,62,chosen)
				label(task.NAMES[k+1],x+16,sy+25,17,INK if chosen else MILK,0,true)
				label("+%d ₽"%task.REWARD[k+1],x+389,sy+25,16,INK if chosen else LIME,2,true)
				label(["Обгони экспресс на дистанции 1,5 км","Удерживай заданную скорость 8 секунд","Подай гудок в зелёной зоне трёх арок"][k],x+16,sy+47,14,INK if chosen else HINT)
			if task.mode!=0: button("endgame","Закончить заезд",x,y+309,406,46)
			else: label("Поезд продолжит путь с текущего места",mid,y+337,14,HINT,1)
		"radio":
			label("Волнение в салоне   %d%%"%roundi(sim.stress),mid,y+85,17,MILK,1,true)
			label("Пассажир стучит в дверь" if sim.knocking else "Дверь кабины закрыта",mid,y+114,16,HINT,1)
			button("rear","Посмотреть в дверь",x,y+143,406,58)
			button("speak","Объявление" if sim.intercom<=0. else "Микрофон   /   %d с"%ceili(sim.intercom),x,y+211,406,58)
			button("guard","Тревожная кнопка   /   Охрана",x,y+279,406,58,true)
		"speed":
			var shown := "0" if pin.is_empty() else pin
			if shown.length()>15: shown = "…"+shown.right(15)
			label(shown+" км/ч",mid,y+84,26 if shown.length()<12 else 20,MILK,1,true)
			label("ОК — заданная скорость.  ∞ — быстрый разгон.",mid,y+112,14,HINT,1)
			for j in 12:
				var text: String = ["1","2","3","4","5","6","7","8","9","Стереть","0","ОК"][j]
				button("key"+str(j),text,x+(j%3)*137,y+127+floori(j/3.)*57,131,50,j==11)
			button("express","∞   Разгон" if pin.is_empty() else "∞   До цели",x+208,y+366,198,45,true,17)
		"options":
			for j in 5:
				button(["fx","mute","tts","shake","day"][j],["Графика    /    "+["Авто","Лёгкая","Высокая"][g.quality],"Звук    /    "+("Выкл" if g.sound.muted else "Вкл"),"Голоса    /    "+("Вкл" if g.sound.speech else "Выкл"),"Тряска    /    "+("Мягкая" if g.shake<1 else "Обычная"),"Свет    /    "+("Ночь" if g.world.night else "Закат")][j],x,y+69+j*57,406,48)
		"help":
			var instructions := ["В свободном рейсе остановки по желанию.","«Заезды» — дуэль, точная езда и сигналы.","«Форсаж» даёт 4 секунды ускорения.","«Цель» → «∞ Разгон» снимает ограничения.","«Пульт» → «Системы» меняет сторону дверей.","Там же есть дождь, дворники, свет и выбег.","«Обзор» меняет камеру и открывает лифт.","Для посадки остановись и открой двери."]
			for j in instructions.size(): label(instructions[j],x+9,y+84+j*36,16,MILK)
		"inspect":
			label("Патруль остановил твой поезд.",mid,y+92,18,MILK,1,true)
			label("Пропущено станций   %d"%sim.missed,mid,y+128,16,HINT,1)
			label("Проверочный рейс ограничивает скорость",mid,y+181,16,MILK,1)
			label("до следующей посадки пассажиров.",mid,y+207,16,MILK,1)
			button("check","Проверочный рейс",x,y+251,406,58,true)
			button("fine","Принять штраф   •   250 ₽",x,y+324,406,58)
		"loss":
			label("Состав потерял устойчивость в повороте.",mid,y+105,17,MILK,1)
			label("Остановки   %d     /     Пик   %d км/ч"%[sim.stop_count,roundi(sim.peak)],mid,y+157,16,HINT,1)
			label("Можно вернуться на последнюю станцию.",mid,y+204,15,MILK,1)
			button("retry","Вернуться на станцию",x,y+254,406,56,true)
			button("home","В главное меню",x,y+324,406,56)
	if g.menu not in ["pause","loss","inspect"]:
		button("back","Назад" if g.menu in ["options","help"] else "Закрыть",x,y+366,200 if g.menu=="speed" else 406,45,false,16)

func release():
	buttons.clear()
	down.clear()
	glance = -1
	throttle = -1
	if g and g.lift: g.lift.finger = -1

func action(id: String):
	var sim = g.s
	match id:
		"roam","start":
			g.roam = id=="roam"
			g.start()
		"restart": g.start()
		"systems","games": g.change(id)
		"game1","game2","game3":
			var chosen := int(id.right(1))
			sim.challenge.begin(chosen,sim)
			g.select_mode(8 if chosen==1 else 0)
		"endgame":
			sim.challenge.reset()
			g.change("play")
		"doorview": g.select_mode(7)
		"duelview": g.select_mode(8)
		"boost": sim.boost()
		"coast":
			sim.coast()
			g.change("play")
		"rain": sim.rain = not sim.rain
		"wipers": sim.wipers = not sim.wipers
		"steady": sim.stabilizer = not sim.stabilizer
		"side": sim.side = [1,-1,0][sim.side]
		"cabinlight": sim.cabin_light = not sim.cabin_light
		"prev","next":
			g.train = posmod(g.train+(1 if id=="next" else -1),4)
			g.prepare()
		"station","select","home","panel","camera","radio","route": g.change(id)
		"pause": g.change("pause")
		"options","help":
			return_to = g.menu
			g.change(id)
		"back":
			var origin: String = g.menu
			g.save()
			if origin in ["options","help"]: g.change(return_to)
			elif origin in ["station","select"]: g.change("home")
			else: g.change("play")
		"clean":
			g.change("play")
			g.dim = true
		"go": g.change("play")
		"cab","chase","patrol","rear","salon":
			g.select_mode(["cab","chase","patrol","rear","salon"].find(id))
		"lift":
			g.change("play")
			g.lift.begin(g.mode==5)
		"cancel": g.lift.cancel()
		"day":
			g.world.lighting(not g.world.night)
			g.save()
		"fx":
			g.quality = (g.quality+1)%3
			g.graphics()
		"mute": g.sound.mute(not g.sound.muted)
		"tts":
			g.sound.speech = not g.sound.speech
			if not g.sound.speech and not g.sound.voices.is_empty(): DisplayServer.tts_stop()
		"shake": g.shake = .33 if g.shake==1. else 1.
		"auto": g.toggle_assist()
		"lamp": g.lights = not g.lights
		"horn":
			if sim.horns<.72: g.sound.play(3,[.96,1.14,1.21,.8][g.train])
			sim.horn()
		"door": sim.doors_action()
		"stop": sim.stop_now()
		"speed":
			pin = ""
			g.change("speed")
		"express":
			sim.target(float(pin) if not pin.is_empty() else 0.,true,pin.is_empty())
			g.change("play")
		"repair","speak","guard":
			if id=="repair": sim.repair()
			elif id=="speak": sim.announce()
			else: sim.call_guard()
			g.change("play")
		"fine","check":
			sim.resolve(id=="check")
			g.select_mode(0)
			g.save()
		"retry":
			sim.reset_after_loss()
			g.select_mode(0)
		_:
			if id.begins_with("st") and id.length()==3:
				g.from = int(id.right(1))
				g.change("home")
			elif id.begins_with("car"):
				g.train = int(id.right(1))
				g.change("home")
			elif id.begins_with("key"):
				var k := int(id.substr(3))
				if k==11:
					sim.target(float(pin) if not pin.is_empty() else 0.)
					g.change("play")
				elif k==9: pin = pin.left(maxi(0,pin.length()-1))
				else:
					var entered := pin+str(k+1 if k!=10 else 0)
					if is_finite(float(entered)): pin = entered
	buttons.clear()
	queue_redraw()

func touch(id: int,p: Vector2,pressed: bool):
	if g.dim:
		if pressed: g.dim = false
		return
	if not pressed:
		if g.lift.active: g.lift.touch(id,p,false)
		if throttle==id: throttle = -1
		if glance==id: glance = -1
		if down.has(id):
			var a: String = down[id]
			down.erase(id)
			if buttons.has(a) and buttons[a].grow(9).has_point(p): action(a)
		return
	for a in buttons:
		if buttons[a].has_point(p):
			down[id] = a
			return
	if g.menu!="play" or g.s.off>0.: return
	if g.lift.active:
		g.lift.touch(id,p,true)
	elif slider.grow(9.).has_point(p) and throttle<0:
		throttle = id
		motion(id,p)
	elif glance<0:
		glance = id
		previous = p

func motion(id: int,p: Vector2):
	if g.menu!="play": return
	if g.lift.active:
		g.lift.move(id,p)
	elif throttle==id:
		var ratio := clampf((p.x-slider.position.x)/maxf(1.,slider.size.x),0.,1.)
		g.s.target(ratio*dial_span,g.s.free_run)
	elif glance==id:
		g.look(p-previous)
		previous = p

func _input(e):
	if e is InputEventScreenTouch: touch(e.index,e.position,e.pressed)
	elif e is InputEventScreenDrag: motion(e.index,e.position)
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.device!=-1: touch(99,e.position,e.pressed)
	elif e is InputEventMouseMotion and e.device!=-1 and e.button_mask & MOUSE_BUTTON_MASK_LEFT: motion(99,e.position)
	elif e is InputEventKey and e.pressed and not e.echo:
		if g.menu=="home" and e.keycode==KEY_ENTER: action("start")
		elif g.menu=="play":
			match e.keycode:
				KEY_ESCAPE: action("pause")
				KEY_H: action("horn")
				KEY_SPACE: action("stop")
				KEY_D: action("door")
				KEY_UP: g.s.target(g.s.desired+10.)
				KEY_DOWN: g.s.target(g.s.desired-10.)
				KEY_C: g.select_mode((g.mode+1)%5)
		elif g.menu=="pause" and e.keycode==KEY_ESCAPE: action("go")
