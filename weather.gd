extends Node3D
var spray := MultiMeshInstance3D.new()
var drops := ShaderMaterial.new()
var fog := ShaderMaterial.new()
var pane := MeshInstance3D.new()
var arm := Node3D.new()
const F=preload("res://forge.gd")

func _ready():
	drops.shader=preload("res://showers.gdshader")
	var streak := QuadMesh.new()
	streak.size=Vector2(.023,.52)
	streak.material=drops
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = streak
	batch.instance_count = 720
	for i in batch.instance_count: batch.set_instance_transform(i,Transform3D.IDENTITY)
	spray.multimesh=batch
	spray.custom_aabb=AABB(Vector3(-24,-8,-32),Vector3(48,22,56))
	spray.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(spray)
	fog.shader=preload("res://windshield.gdshader")
	var surface := QuadMesh.new()
	surface.size=Vector2(2.84,1.34)
	surface.material=fog
	pane.mesh=surface
	pane.position=Vector3(0,2.822,-9.991)
	pane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pane)
	add_child(arm)
	arm.position=Vector3(0,2.155,-9.89)
	var f := F.new()
	f.box(Vector3(.021,.396,0),Vector3(.022,.813,.023),Color("202b37"))
	f.box(Vector3(0,.71,0),Vector3(.038,.84,.026),Color("111c27"))
	f.box(Vector3(0,.72,.01),Vector3(.066,.121,.046),Color("4a5360"))
	f.tube(Vector3(0,0,0),Vector3(0,0,.065),.077,Color("263344"),12)
	f.flush(arm,1,false)
	hide()

func step(s,head: Node3D,mode: int):
	visible=s.rain_strength>.001 or s.wetness>.01 or s.wipers or s.blade>0.
	if not visible: return
	global_transform=head.global_transform
	spray.visible=s.rain_strength>.001
	pane.visible=mode==0
	arm.visible=mode==0 and (s.wipers or s.blade>0.)
	arm.rotation.z=cos(s.blade)*1.23
	var v: float =clampf(s.speed*.021,0.,2.8)
	drops.set_shader_parameter("clock",s.clock)
	drops.set_shader_parameter("travel",s.rain_travel)
	drops.set_shader_parameter("flow",.08+v)
	drops.set_shader_parameter("weight",s.rain_strength)
	fog.set_shader_parameter("clock",s.clock)
	fog.set_shader_parameter("water",s.wetness)
	fog.set_shader_parameter("wet",s.rain_strength)
	fog.set_shader_parameter("velocity",v)
	fog.set_shader_parameter("sweep",-arm.rotation.z if arm.visible else 5.)
