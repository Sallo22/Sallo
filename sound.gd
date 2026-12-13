extends Node

var motor := AudioStreamPlayer.new()
var click := AudioStreamPlayer.new()

func waveform(noise: bool) -> AudioStreamWAV:
	var wave := AudioStreamWAV.new()
	wave.mix_rate = 22050
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	var samples := 44100 if noise else 4500
	var bytes := PackedByteArray()
	bytes.resize(samples*2)
	var wind := 0.0
	for i in samples:
		var t := i/22050.0
		wind = lerpf(wind,randf_range(-1,1),0.17)
		var pulse := exp(-48*fposmod(t,0.5))+exp(-48*fposmod(t+0.38,0.5))
		var v := 0.18*sin(TAU*48*t)+wind*(0.62+pulse)+0.16*sin(TAU*103*t)*pulse
		if not noise:
			v = sin(TAU*660*t)*exp(-17*t)*0.43
		bytes.encode_s16(i*2,int(clampf(v,-1,1)*32766))
	wave.data = bytes
	if noise:
		wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wave.loop_end = samples
	return wave

func _ready():
	add_child(motor)
	add_child(background)
	add_child(chime)
	add_child(click)
	motor.stream = waveform(true)
	click.stream = waveform(false)
	motor.volume_db = -45
	if DisplayServer.get_name()!="headless": motor.play()

func update(speed: float):
	motor.pitch_scale = 0.55+speed
	motor.volume_db = -38+speed*24

func note(pitch: float):
	click.pitch_scale = pitch
	if DisplayServer.get_name()!="headless": click.play()

var background := AudioStreamPlayer.new()
var chime := AudioStreamPlayer.new()
var bell_time := 0.0

func ambience(mode: int,outside: bool):
	if DisplayServer.get_name()=="headless": return
	if background.stream==null:
		background.stream = weather_sound()
		background.volume_db = -34
		background.play()
		chime.stream = click.stream
		chime.volume_db = -17
	background.volume_db = (-10.0 if mode==2 else -26.0)-(0.0 if outside else 8.0)
	background.pitch_scale = 1.0 if mode==2 else 0.39
	bell_time -= get_process_delta_time()
	if bell_time<0 and outside and mode==0:
		chime.pitch_scale = [1.5,2.0,2.25].pick_random()
		chime.play()
		bell_time = randf_range(3.0,8.0)

func weather_sound() -> AudioStreamWAV:
	var wave := AudioStreamWAV.new()
	wave.mix_rate = 22050
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	var bytes := PackedByteArray()
	bytes.resize(88200*2)
	var gust := 0.0
	var drop := 0.0
	var pitch := 0.0
	for i in 88200:
		var noise := randf_range(-1,1)
		gust = lerpf(gust,noise,0.11)
		if randf()<0.0016:
			pitch = randf_range(0.25,1.08)
			drop = randf_range(0.04,0.2)
		drop *= 0.976
		var value := noise*0.07+gust*0.5+drop*sin(i*pitch)
		bytes.encode_s16(i*2,int(value*32766))
	wave.data = bytes
	wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wave.loop_end = 88200
	return wave

var swish: AudioStreamPlayer
var contact: AudioStreamPlayer
func effect(impact: bool):
	if DisplayServer.get_name()=="headless" or AudioServer.is_bus_mute(0): return
	if swish==null:
		for i in 2:
			var source := AudioStreamPlayer.new()
			add_child(source)
			var sound := AudioStreamWAV.new()
			sound.mix_rate = 22050
			sound.format = AudioStreamWAV.FORMAT_16_BITS
			var raw := PackedByteArray()
			raw.resize(9600)
			var air := 0.0
			for j in 4800:
				var x := j/4800.0
				air = lerpf(air,randf_range(-1,1),0.19)
				var wave := sin(PI*x)*air*0.25 if i==0 else (sin(TAU*(21.0*x-8*x*x))*0.46+air*0.28)*exp(-6*x)
				raw.encode_s16(j*2,int(30000*wave))
			sound.data = raw
			source.stream = sound
			if i==0: swish = source
			else: contact = source
	var player := contact if impact else swish
	player.pitch_scale = randf_range(0.88,1.13)
	player.play()

var heel: AudioStreamPlayer
var breath: AudioStreamPlayer
func transient(air: bool) -> AudioStreamPlayer:
	var source := AudioStreamPlayer.new()
	var wave := AudioStreamWAV.new()
	wave.mix_rate = 22050
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	var n := 17640 if air else 4851
	var data := PackedByteArray()
	data.resize(n*2)
	var dark := 0.
	var bright := 0.
	for i in n:
		var t := float(i)/22050.
		var r := randf_range(-1.,1.)
		dark = lerpf(dark,r,0.07)
		bright = lerpf(bright,r,0.29)
		var v := ((bright-dark)*0.43+dark)*pow(sin(PI*i/n),1.75)
		if not air:
			var hit := sin(TAU*t*(121.-235.*t))*exp(-37.*t)
			v = 0.54*hit+bright*0.77*exp(-43.*t)+dark*0.95*exp(-48.*absf(t-0.055))
		data.encode_s16(i*2,int(clampf(v,-1.,1.)*28400))
	wave.data = data
	source.stream = wave
	add_child(source)
	return source

func footfall(fast: bool,outside: bool):
	if DisplayServer.get_name()=="headless": return
	if heel==null: heel = transient(false)
	heel.pitch_scale = randf_range(0.91,1.05)*(1.07 if outside else 0.78)
	heel.volume_db = -10.0 if fast else -17.5
	heel.play()

func breathe(energy: float):
	if DisplayServer.get_name()=="headless": return
	if breath==null: breath = transient(true)
	breath.pitch_scale = randf_range(0.88,1.04)
	breath.volume_db = -14.-energy*0.22
	breath.play()
