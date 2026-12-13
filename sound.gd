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
