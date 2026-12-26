extends SceneTree
## Real-time test. Collect engine audio at the master bus without playing on speakers.
const Truck = preload("res://physics/truck.gd")
const Mix = preload("res://audio/vehicle_mix.gd")
var capture := AudioEffectCapture.new()
var car := Truck.new()
var mixer := Mix.new()
var t := 0.0

func _initialize() -> void:
	capture.buffer_length = 10
	AudioServer.add_bus_effect(0,capture)
	root.add_child(car)
	mixer.car = car
	root.add_child(mixer)
	var floor_body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(50,1,400)
	col.shape = box
	col.position.y = -.5
	floor_body.add_child(col)
	root.add_child(floor_body)
	call_deferred("_start")

func _start() -> void:
	car.recover(Transform3D(Basis.IDENTITY,Vector3.UP*.78))
	print(mixer.exhaust[0].stream.loop_mode)

func _physics_process(dt: float) -> bool:
	t += dt
	car.throttle = 1.0 if t>1.1 and t<5.8 else 0.0
	car.brake = 1.0 if t>6.1 else 0.0
	if t>8.56 and is_instance_valid(mixer) and not mixer.is_queued_for_deletion(): mixer.queue_free()
	if t>8.8:
		var samples := capture.get_buffer(capture.get_frames_available())
		var data := PackedByteArray()
		data.resize(samples.size()*4)
		var peak := 0.0
		var sum := 0.0
		for i in samples.size():
			for side in 2:
				var v := samples[i][side]
				peak = maxf(peak,absf(v))
				sum += v*v
				data.encode_s16(i*4+2*side,roundi(clampf(v,-1,1)*32767))
		print("Audio peak %.3f rms %.3f frames %d" % [peak,sqrt(sum/maxi(1,samples.size()*2)),samples.size()])
		var out := AudioStreamWAV.new()
		out.mix_rate = int(AudioServer.get_mix_rate())
		out.format = AudioStreamWAV.FORMAT_16_BITS
		out.stereo = true
		out.data = data
		out.save_to_wav("/tmp/wd-mix.wav")
		AudioServer.remove_bus_effect(0,0)
		quit(0 if peak>0.05 and peak<0.99 else 1)
	return false
