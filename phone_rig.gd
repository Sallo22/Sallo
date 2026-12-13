extends Node3D
const Form = preload("res://surface.gd")
const Hand = preload("res://palms.gd")
var lift := 0.0
var elapsed := 0.0
var active := false
var display: Control
var camera: Camera3D
var game
var body: Node3D
var thumb: Node3D
var home_width := 273.0
var last_size := Vector2.ZERO
var click := 0.0

func setup(session):
	game = session
	display = game.screen
	camera = game.eye
	camera.add_child(self)
	display.visibility_changed.connect(release_on_close)
	hide()
	var f := Form.new()
	# Right hand behind the body of the device. Screen-plane units.
	f.shape(Vector3(88,-117,-54),[[-278,103,87],[-172,86,71],[-107,76,62],[-62,98,61],[-27,115,58],[27,141,56],[88,155,53],[144,136,35],[176,96,23],[189,27,6]],"c58b69",Vector3(-0.008,0,0.52),32,0.77)
	f.shape(Vector3(170,-232,-53),[[-365,128,112],[-202,119,107],[-88,111,98],[-52,119,110],[-23,102,92],[13,103,91],[42,92,76],[58,84,66]],"242d3b",Vector3(0.1,0,0.54),32,0.824)
	for i in 4:
		var y := -241+i*7.0
		f.shape(Vector3(174-i*4.5,y,-52),[[-2,104-i*2.7,96-i*2],[2,104-i*2.7,96-i*2]],"414c5b",Vector3(0.1,0,0.54),24)
	Hand.mesh_node(self,f)
	for i in 4:
		var finger := Form.new()
		var r: float = [24,26,24,20.8][i]
		var y: float = [56,1,-52,-103][i]
		var x: float = [-142,-149,-147,-139][i]
		finger.oval(Vector3(-79,y-4,-44),Vector3(88,r,r+6),"b77b5d",Vector3(0,0,0.12),22)
		finger.shape(Vector3(x,y,-14),[[-59,13,16],[-36,r*1.03,r],[-12,r,r*0.99],[5,r,r*0.91],[18,r*.923,r*0.94],[30,r*0.78,r*0.87],[38,r*.39,r*.52],[40,0.76,1]],"da9875",Vector3(1.48,0.23,0.01),22,0.87)
		finger.oval(Vector3(x-2,y+2,18),Vector3(r*0.39,r*0.57,6),"e9af98",Vector3(-0.08,-0.6,0.1),16)
		Hand.mesh_node(self,finger)
	var t := Form.new()
	t.shape(Vector3.ZERO,[[-81,25,24],[-60,43,34],[-12,41,37],[16,34,32],[44,28,29],[69,26,28],[81,25,26],[99,26,24],[117,24,22],[131,20,19],[139,11,12],[142,1,1]],"d79975",Vector3.ZERO,28,0.89)
	t.oval(Vector3(-2,111,20),Vector3(15,21,5),"efb298",Vector3(-0.135,-0.25,0),24)
	t.oval(Vector3(-1,126,19),Vector3(12,4,3),"f5c5a6",Vector3(-0.155,-0.25,0),16)
	for j in 2: t.oval(Vector3(0,75+j*5,25),Vector3(14,1.21,1.78),"ad6f56",Vector3(0,0,0.1*j),18)
	thumb = Hand.mesh_node(self,t,Vector3(194,-119,-17))

func make_body(dimensions: Vector2):
	if is_instance_valid(body): body.queue_free()
	last_size = dimensions
	var w := dimensions.x/2
	var h := dimensions.y/2
	var f := Form.new()
	f.shape(Vector3.ZERO,[[-h-7,w-22,5],[-h-4,w-9,11],[-h+2,w,14],[-h+11,w+6,15],[-h+27,w+7,15],[h-27,w+7,15],[h-11,w+6,15],[h-2,w+1,14],[h+5,w-10,10],[h+7,w-20,2]],"4d5663",Vector3.ZERO,48,0.19)
	for s in [-1,1]:
		f.oval(Vector3(s*(w+6),h*0.305,0),Vector3(3,27,6),"9ca7ac",Vector3.ZERO,16)
		f.oval(Vector3(s*(w+6),0,0),Vector3(2.4,h*0.816,11),"242931",Vector3.ZERO,16)
	body = Hand.mesh_node(self,f,Vector3(0,0,-15))

func release_on_close():
	if display.visible: return
	active = false
	display.scale = Vector2.ONE
	display.rotation = 0
	display.pivot_offset = Vector2.ZERO
	hide()

func raise_phone():
	active = true
	lift = 0.0
	click = 0.0
	update_rig(0)

func update_rig(dt: float):
	if not active or not display.visible: return
	show()
	lift = clampf(lift+dt/0.32,0,1)
	elapsed += dt
	click = maxf(0,click-dt*4.5)
	var f := 1.-pow(1.-lift,3)
	var viewport := get_viewport().get_visible_rect().size
	var area := display.size
	if last_size!=area: make_body(area)
	var anchor := Vector2(viewport.x*0.658,viewport.y*0.506)
	anchor += Vector2(sin(elapsed*1.1)*1.9,cos(elapsed*1.87)*2.1)
	anchor += Vector2(102,viewport.y*1.03)*(1.-f)
	var z_angle := 0.036+0.009*sin(elapsed*1.31)+0.23*(1.-f)
	var zoom := minf(1.0,viewport.y/(area.y+63.0))*(0.87+0.13*f)
	display.pivot_offset = area*0.5
	display.position = anchor-area*0.5
	display.scale = Vector2.ONE*zoom
	display.rotation = z_angle
	# Keep touch targets in sync with the camera's projection for any aspect ratio.
	var depth := 0.24
	var unit := 2.0*depth*tan(deg_to_rad(camera.fov)*0.5)/viewport.y
	position = Vector3(anchor.x-viewport.x*0.5,viewport.y*0.5-anchor.y,0)*unit
	position.z = -depth
	rotation.z = -z_angle
	scale = Vector3.ONE*unit*zoom
	thumb.rotation = Vector3(0.198,0.2,0.252+0.11*sin(click*PI)+0.012*sin(elapsed*1.9))
	thumb.position.x = 197+maxf(0,area.x-home_width)*0.43
