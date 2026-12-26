extends SceneTree
## Paired wall-clock measurement. Alternate enabled/disabled in ABBA order
## while the rendered tyres, weather, controls and recording remain enabled.
const MAIN=preload("res://main.tscn")
const TestWheel=preload("res://physics/wheel.gd")
var game

class Sampler extends "res://physics/tread.gd":
	var enabled:=true
	var total:=0
	var flank:=0
	var samples:=0
	func _flanks(space:PhysicsDirectSpaceState3D,base:Vector3,n:Vector3,yaw:Basis)->void:
		if enabled:
			var then:=Time.get_ticks_usec()
			super._flanks(space,base,n,yaw)
			flank+=Time.get_ticks_usec()-then
	func locate(space:PhysicsDirectSpaceState3D,hub:Vector3,yaw:Basis,travel:=0.)->void:
		var then:=Time.get_ticks_usec()
		super.locate(space,hub,yaw,travel)
		total+=Time.get_ticks_usec()-then
		samples+=1

func _initialize()->void:
	call_deferred("_run")

func _pedal(value:bool)->void:
	var ev:=InputEventKey.new()
	ev.physical_keycode=KEY_W
	ev.keycode=KEY_W
	ev.pressed=value
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _run()->void:
	game=MAIN.instantiate()
	game.testing=true
	root.add_child(game)
	game.options[11]=2
	game._apply_settings()
	for condition in [true,false,false,true,true,false]:
		game.jump(9)
		var lane:Vector3=game.stage.LANES[4]
		game.car.recover(game.map.spawn(Vector2(lane.x+10.,lane.y),Vector2.RIGHT))
		for w:TestWheel in game.car.wheels:
			var head:=Sampler.new()
			w.tread=head
			head.enabled=condition
		for i in 45:await RenderingServer.frame_post_draw
		_pedal(true)
		var times:=PackedFloat64Array()
		var start:=Time.get_ticks_usec()
		var last:=start
		while Time.get_ticks_usec()-start<4200000:
			await RenderingServer.frame_post_draw
			var now:=Time.get_ticks_usec()
			times.append((now-last)*.001)
			last=now
		_pedal(false)
		var ticks:=0
		var total:=0.
		var cost:=0.
		for w:TestWheel in game.car.wheels:
			var sensor:=w.tread as Sampler
			total+=sensor.total
			cost+=sensor.flank
			ticks+=sensor.samples
		times.sort()
		var n:=times.size()
		print("pass %s fps %.1f ms median %.2f p95 %.2f p99 %.2f peak %.2f | µs per tick geometry %.1f flank %.1f"%[
			condition,n*1.e6/(last-start),times[n/2],times[int(n*.95)],times[int(n*.99)],times[-1],total*4./ticks,cost*4./ticks])
	game.queue_free()
	for i in 18: await process_frame
	quit()
