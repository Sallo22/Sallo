extends Node3D
const F = preload("res://forge.gd")
const Line = preload("res://line.gd")
var birds := []
var wings := []
var escape := 0.
func setup():
	var f := F.new()
	for i in 11:
		var b := Node3D.new()
		add_child(b)
		birds.append(b)
		f.oval(Vector3.ZERO,Vector3(.12,.15,.37),Color("ebeeea"))
		f.oval(Vector3(0,.1,.24),Vector3(.126,.124,.136),Color("313f48"))
		f.tube(Vector3(0,.102,.31),Vector3(0,.094,.502),.065,Color("d9a34b"),6,.002)
		f.flush(b)
		for s in [-1,1]:
			var wing := Node3D.new()
			b.add_child(wing)
			f.quad(Vector3(0,0,.133),Vector3(.4*s,.085,.064),Vector3(.5*s,.073,-.164),Vector3(0,0,-.157),Color("dadbda"),Vector3.UP)
			f.quad(Vector3(.4*s,.085,.064),Vector3(.916*s,-.056,-.21),Vector3(.762*s,-.045,-.225),Vector3(.5*s,.073,-.164),Color("324652"),Vector3.UP)
			f.flush(wing)
			wings.append(wing)
	hide()

func animate(dt: float,sim):
	var gap: float = sim.bird_at-sim.distance
	visible = gap> -38. and gap<185.
	if not visible:
		escape = 0.
		return
	if sim.flew: escape = minf(1.,escape+dt*.88)
	var h := smoothstep(0.,1.,escape)
	for i in birds.size():
		var b: Node3D = birds[i]
		var z: float = sim.bird_at+sin(i*3.1)*4.7+cos(sim.clock+i)*1.3
		var x := (i-5.)*.9+minf(1.,gap*.016)*sin(sim.clock*1.33+i*.17)*5.5
		b.position = Line.point(z,x+(i-5.)*h*1.56)
		b.position.y = 2.779+.33*sin(sim.clock*3.1+i)+.17*(i%3)+h*(6.+.44*i)
		b.rotation.x = -.52*h
		b.rotation.y = Line.yaw(z)
		wings[i*2].rotation.z = .81*sin(sim.clock*10.+i)
		wings[i*2+1].rotation.z = -wings[i*2].rotation.z
