extends SceneTree
## Isolated transfer rig. No tyre forces, no RPM cut and no idle controller.
## Check branch moments, passivity and angular impulse balance directly.
const Shaft=preload("res://physics/shaft.gd")
const DT:=1./720.
const ENGINE_J:=.29
var shaft:=Shaft.new()
var checked:=0
var failed:=0

func check(ok:bool,caption:String)->void:
	checked+=1
	if not ok:
		failed+=1
		printerr("FAIL ",caption)

func energy(omega:float,wf:float,wr:float)->float:
	var rot:=ENGINE_J*omega*omega+Shaft.HUB_J*shaft.speed*shaft.speed
	rot+=Shaft.AXLE_J*(wf*wf+wr*wr)
	return .5*(rot+Shaft.RATE*(shaft.front.twist**2+shaft.rear.twist**2))

func _initialize()->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=399073
	var reverse:=.0
	var peak:=.0
	var hits:=0
	var teeth:=0
	var rebound_energy:=0.
	var worst:=0.
	var wf:=0.
	var wr:=0.
	shaft.sync(0.,0.,true)
	shaft.speed=1.5
	for i in 101:
		var count:=shaft.front.hit_count
		var slip:=shaft.speed-wf
		var before:=energy(0.,wf,wr)
		shaft.step(DT,wf,wr,true,0.,ENGINE_J,0.,0.)
		if i<=1:check(shaft.front.torque==.0 and shaft.rear.torque==.0,"free gap")
		if shaft.front.hit_count==2 and count==1:rebound_energy=(slip/1.5)**2
		if shaft.front.hit_count!=count or i==100:print("rig ",i," contact ",shaft.front.face," u ",shaft.speed," v ",wf," q ",shaft.front.displacement," Nm ",shaft.front.torque)
		wf+=shaft.front_dw
		wr+=shaft.rear_dw
		worst=maxf(worst,energy(0.,wf,wr)-before)
		if absf(shaft.front.torque)>0. and hits==0:hits=i+1
		peak=maxf(peak,shaft.front.torque)
		reverse=minf(reverse,shaft.rear.torque)
		if hits>0 and reverse==.0 and shaft.front.torque==.0:teeth+=1
	check(hits==3,"free rotation before first contact")
	check(peak>150. and reverse< -2. and teeth>16 and 0.<rebound_energy and rebound_energy<.05,"free coast to weaker opposite impact")
	check(shaft.front.hit_count==2 and shaft.rear.hit_count==2,"two distinct flanks")
	check(worst<1.e-7,"no unpowered energy gain")
	print("float ",hits," peak ",peak," coast ",reverse," gap ",teeth," hits ",shaft.front.hit_count," return energy ",rebound_energy)
	# Hold a stationary vehicle under a positive load, then reverse the
	# applied torque. The clamp has zero speed and therefore does no work.
	shaft.clear()
	var left:=0.
	var right:=0.
	var open:=0
	var gap_seen:=false
	var braking_seen:=false
	var largest:=0.
	var early_reverse:=false
	for i in 240:
		var demand:=3080. if i<120 else -3080.
		shaft.step(DT,.0,.0,true,demand,ENGINE_J,10.,308.*DT,1.)
		largest=maxf(largest,absf(shaft.front.torque))
		if i==119:left=shaft.front.torque
		if i>=120:
			if not braking_seen and shaft.front.torque==0.:
				gap_seen=true
				open+=1
			elif shaft.front.torque<0.:
				braking_seen=true
				early_reverse=early_reverse or not gap_seen
		right=shaft.front.torque
	print("loaded drive %.1f coast %.1f gap %d max %.1f teeth %d"%[left,right,open,largest,shaft.front.hit_count])
	check(not early_reverse and open>=1 and open<=16 and braking_seen,"loaded reversal")
	check(absf(left-1540.)<.5 and absf(right+1540.)<.5,"load sharing")
	check(shaft.front.hit_count==2 and largest<3800.,"loaded flank count")
	check(shaft.front.heat>0. and absf(shaft.front.heat-shaft.rear.heat)<.01,"dissipation split")
	for eff:float in [1.,.9]:
		var max_res:=.0
		var delta_e:=-INF
		var trials:=0
		var gain_count:=0
		var change_count:=0
		var inv_max:=0.
		var loss:=0.
		var wrong:=0.
		for n in 90000:
			var four:=n%3!=0
			shaft.clear()
			var engine:=rng.randf_range(.0,800.)
			var ratio:float=[-59.22,-21.8,.0,3.46,8.8,19.1,31.,52.][rng.randi_range(0,7)]
			var capacity:=rng.randf_range(0.,540.)*DT
			wf=rng.randf_range(-63.,78.)
			wr=rng.randf_range(-52.,70.)
			if n%2:
				wf=engine/ratio if ratio!=0. else 0.
				wr=wf+rng.randf_range(-.4,.4)
			shaft.sync(wf,wr,four)
			shaft.speed+=rng.randf_range(-17.,17.)
			for b in [shaft.front,shaft.rear]:
				if not four and b==shaft.front:continue
				var d:=rng.randf_range(-.17,.17) if n%4 else rng.randf_range(-.01,.01)
				b.displacement=d
				b.twist=d-clampf(d,-Shaft.GAP,Shaft.GAP)
			var e0:=energy(engine,wf,wr)
			var prior:=shaft.speed
			shaft.step(DT,wf,wr,four,engine,ENGINE_J,ratio,capacity,eff)
			max_res=maxf(max_res,absf(shaft.residual))
			trials=maxi(trials,shaft.iterations)
			if shaft.iterations>1:change_count+=1
			var e1:=energy(engine-shaft.input_impulse/ENGINE_J,wf+shaft.front_dw,wr+shaft.rear_dw)
			delta_e=maxf(delta_e,e1-e0)
			if e1-e0>1.e-7:gain_count+=1
			inv_max=maxf(inv_max,absf(shaft.input_impulse)-capacity)
			loss=minf(loss,minf(shaft.front.heat,shaft.rear.heat))
			wrong=maxf(wrong,absf(shaft.front_dw) if not four else 0.)
			if not is_finite(e1) or not is_finite(shaft.shaft_nm):max_res=INF
			if absf(shaft.residual)>1.e-5 and n<1000:print("state ",engine," ",wf," ",wr," ",prior," ",shaft.speed," ",shaft.residual)
		print("eff %.2f switched %d iterations %d residual %.12f energy gain %.8f J count %d"%[eff,change_count,trials,max_res,delta_e,gain_count])
		check(gain_count==0,"shaft & clutch passivity")
		check(max_res<1.e-7,"momentum")
		check(inv_max<1.e-7 and loss>=.0 and wrong==0.,"capacities, dissipation and 2H isolation")
	print("torsion %d cases, %d failed"%[checked,failed])
	quit(1 if failed else 0)

