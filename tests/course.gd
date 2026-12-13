extends SceneTree
func _initialize():
	for i in 3:
		var b = load("res://ride.gd").new()
		b.model=i
		b.reset(true)
		var count:=0
		# Follow the centre of each checkpoint to catch blockers across the racing line.
		var m:=0
		var lastmarks:=0
		for j in 10802:
			var dir: Vector2 = b.checkpoint()-Vector2(b.pos.x,b.pos.z)
			var target := wrapf(atan2(-dir.x,-dir.y)-b.yaw,-PI,PI)
			var match_speed := clampf(14.-absf(target)*8.,5.,14.)
			var steer := -clampf(target*2.35,-1.,1.)
			var had: bool = b.crash>0.
			b.step(1./120.,Vector2(steer,0.),float(b.speed<match_speed),float(b.speed>match_speed+0.9))
			if not had and b.crash>0:count+=1
			if b.marks!=lastmarks:
				lastmarks=b.marks
				m+=1
		print("Full run, model ",i,": laps ",b.laps,", gates ",m,", falls ",count,", score ",b.score," @ ",b.pos)
		assert(b.done and b.laps>=2 and count==0)
	print("PASS all bikes completed two laps without collisions")
	quit()
