extends RefCounted
## Rolling 30-second buffer. Samples physics state, never raw key events.
## Disk output is opt-in only, via the export button in the paused plots.
const Truck = preload("res://physics/truck.gd")
const Ground = preload("res://physics/ground.gd")
const RATE:=30
const CAPACITY:=RATE*30
const COLUMNS := [
	"time_s","speed_kmh","engine_rpm","pedal_pct","brake_pct","steer_deg",
	"lateral_g","longitudinal_g","vertical_g","roll_deg","pitch_deg",
	"gear","drive_mode","pressure_kpa","abs","tcs","surface_fl","water_cm",
	"line_kn","deepest_rut_mm","front_lock","rear_lock","spring_pct","bump_pct","rebound_pct",
	"fl_kn","fr_kn","rl_kn","rr_kn","fl_mm","fr_mm","rl_mm","rr_mm",
	"fl_slip_pct","fr_slip_pct","rl_slip_pct","rr_slip_pct","fl_rpm","fr_rpm","rl_rpm","rr_rpm",
	"fl_rut_mm","fr_rut_mm","rl_rut_mm","rr_rut_mm","surface_fr","surface_rl","surface_rr",
	"steering_input","engine_load_pct","driveline_nm","yaw_deg_s","assist","parking_brake","wetness_pct",
	"fl_brake_nm","fr_brake_nm","rl_brake_nm","rr_brake_nm","esc","esc_enabled","tcs_enabled","sideslip_deg","yaw_reference_deg_s",
	"flywheel_rpm","gearbox_input_rpm","clutch_clamp_pct","clutch_pedal_pct","slip_heat_kw","plate_c",
	"slip_rpm","slip_work_kj","manual_clutch","engine_stalled","starter_active","friction_factor_pct",
	"fl_sidewall_mm","fr_sidewall_mm","rl_sidewall_mm","rr_sidewall_mm",
	"fl_rotor_c","fr_rotor_c","rl_rotor_c","rr_rotor_c",
	"fl_rotor_core_c","fr_rotor_core_c","rl_rotor_core_c","rr_rotor_core_c",
	"fl_brake_capacity_pct","fr_brake_capacity_pct","rl_brake_capacity_pct","rr_brake_capacity_pct",
	"fl_brake_film_pct","fr_brake_film_pct","rl_brake_film_pct","rr_brake_film_pct",
	"fl_brake_heat_kw","fr_brake_heat_kw","rl_brake_heat_kw","rr_brake_heat_kw",
	"fl_brake_work_kj","fr_brake_work_kj","rl_brake_work_kj","rr_brake_work_kj",
	"wheel_request_deg","wheel_angle_deg","fl_kingpin_nm","fr_kingpin_nm",
	"steering_hand_nm","wheel_rate_deg_s","steering_mode","return_assist_nm",
	"fl_pneumatic_trail_mm","fr_pneumatic_trail_mm",
	"body_kn","axle_kn","body_scrape_kw","axle_scrape_kw","body_approach_ms","axle_approach_ms",
	"scrape_work_kj","contact_region","grounded_wheels","axle_compression_mm",
	"contact_x_m","contact_y_m","contact_z_m","peak_ticks_ago",
	"front_carrier_rpm","rear_carrier_rpm","transfer_rpm","front_axle_nm","rear_axle_nm",
	"front_offset_deg","rear_offset_deg","front_twist_deg","rear_twist_deg",
	"front_flank","rear_flank","stored_j","shaft_loss_j","crank_nm","engine_trim_nm","flank_entries",
	"fl_tread_c","fr_tread_c","rl_tread_c","rr_tread_c",
	"fl_carcass_c","fr_carcass_c","rl_carcass_c","rr_carcass_c",
	"fl_liner_c","fr_liner_c","rl_liner_c","rr_liner_c",
	"fl_running_kpa","fr_running_kpa","rl_running_kpa","rr_running_kpa",
	"fl_sliding_heat_kw","fr_sliding_heat_kw","rl_sliding_heat_kw","rr_sliding_heat_kw",
	"fl_flex_heat_kw","fr_flex_heat_kw","rl_flex_heat_kw","rr_flex_heat_kw",
	"fl_thermal_grip_pct","fr_thermal_grip_pct","rl_thermal_grip_pct","rr_thermal_grip_pct",
	"fl_tyre_heat_kj","fr_tyre_heat_kj","rl_tyre_heat_kj","rr_tyre_heat_kj"
]
enum {T,V,RPM,PEDAL,BRAKE,RACK,LAT,LONG,VERT,ROLL,PITCH,GEAR,MODE,KPA,ABS_ON,TC_ON,SURFACE,
	DEPTH,PULL,RUT,FRONT_LOCK,REAR_LOCK,SPRING,BUMP,REBOUND,
	LOAD=25,TRAVEL=29,SLIP=33,SPIN=37,TRACK=41,OTHER_SURFACES=45,INPUT=48,POWER=49,TORQUE=50,YAW=51,AIDS=52,HAND=53,WET=54,
	BRAKING=55,ESC_ON=59,ESC_ENABLED=60,TC_ENABLED=61,BETA=62,YAW_REF=63,
	FLYWHEEL,INPUT_SHAFT,CLAMP,PEDAL_POS,FRICTION,PLATE_TEMP,SLIP_RPM,WORK,MANUAL,STALLED,STARTER,FADE,SIDE=76,
	ROTOR=80,CORE=84,BRAKE_CAP=88,FILM=92,HEAT=96,BRAKE_WORK=100,
	WHEEL_COMMAND=104,WHEEL_ROTATION,KINGPIN_L,KINGPIN_R,HAND_TORQUE,WHEEL_RATE,STEER_MODE,RETURN_ASSIST,TRAIL_L,TRAIL_R,
	BODY_KN,AXLE_KN,BODY_POWER,AXLE_POWER,BODY_MS,AXLE_MS,SCRAPE_WORK,REGION,GROUNDED,AXLE_MM,
	CONTACT_X,CONTACT_Y,CONTACT_Z,PEAK_TICKS,
	FRONT_PACE,REAR_PACE,TRANSFER,FRONT_NM,REAR_NM,FRONT_ANGLE,REAR_ANGLE,FRONT_WIND,REAR_WIND,
	FRONT_TOOTH,REAR_TOOTH,STORED,SHAFT_LOSS,CRANK,ENGINE_TRIM,TEETH,
	TREAD=144,CARCASS=148,LINER=152,RUNNING_KPA=156,SLIDING_HEAT=160,FLEX_HEAT=164,
	THERMAL_GRIP=168,TYRE_WORK=172}
var _peak:=PackedFloat32Array()
var _high:=-1.
var count:=0
var _pointer:=0
var _tick:=0
var _data: Array[PackedFloat32Array]=[]

func _init() -> void:
	_data.resize(CAPACITY)
	_peak.resize(PEAK_TICKS-BODY_KN+1)

func clear() -> void:
	count=0
	_pointer=0
	_tick=0
	_high=-1.

func sample(c: Truck) -> void:
	_tick+=1
	# Keep each impact together with its point, load and speed. Selecting
	# the heaviest *single tick* prevents inventing a coincident two-hit event.
	var u:=c.underbody
	if u.load_n>=_high:
		_high=u.load_n
		_peak[0]=c.chassis.load_n*.001
		_peak[1]=c.axle.load_n*.001
		_peak[2]=c.chassis.scrape_power*.001
		_peak[3]=c.axle.scrape_power*.001
		_peak[4]=c.chassis.impact_speed
		_peak[5]=c.axle.impact_speed
		_peak[6]=u.work_j*.001
		_peak[7]=u.region
		_peak[8]=c.grounded
		_peak[9]=c.axle.depth*1000.
		_peak[10]=u.point.x
		_peak[11]=u.point.y
		_peak[12]=u.point.z
		_peak[13]=(4-_tick%4)%4
	if _tick%4!=0: return
	_high=-1.
	var d:=c.drive
	var w:=c.wheels[0]
	var row:=PackedFloat32Array([
		_tick/120.,c.speed*3.6,d.rpm,d.pedal*100.,c.braking*100.,-rad_to_deg(c.rack),
		c.g_force.x,-c.g_force.z,c.g_force.y,rad_to_deg(c.rotation.z),rad_to_deg(c.rotation.x),
		d.gear,d.mode,c.pressure*240.,int(c.abs_active),int(d.tc),w.surface,c.water.depth*100.,
		c.winch.pull*.001,c.soil.deepest*1000. if c.soil!=null else 0.,
		int(d.front_locked),int(d.rear_locked),w.spring_scale*100.,w.compression_scale*100.,w.rebound_scale*100.
	])
	row.resize(COLUMNS.size())
	for i in 4:
		var wheel:=c.wheels[i]
		row[LOAD+i]=wheel.load_n*.001
		row[TRAVEL+i]=wheel.travel*1000.
		row[SLIP+i]=wheel.slip*100.
		row[SPIN+i]=wheel.spin*60./TAU
		row[TRACK+i]=wheel.rut*1000.
		row[BRAKING+i]=wheel.brake_torque
		row[SIDE+i]=wheel.wall.squash*1000.
		var disc:=wheel.disc
		row[ROTOR+i]=disc.surface
		row[CORE+i]=disc.core
		row[BRAKE_CAP+i]=disc.capacity*100.
		row[FILM+i]=disc.film*100.
		row[HEAT+i]=disc.power_kw
		row[BRAKE_WORK+i]=disc.heat_j*.001
		if i>0: row[OTHER_SURFACES+i-1]=wheel.surface
	row[INPUT]=c.steering
	row[POWER]=d.engine_load*100.
	row[TORQUE]=d.driveline_nm
	row[YAW]=-rad_to_deg(c.angular_velocity.dot(c.basis.y))
	row[AIDS]=int(d.aids)
	row[HAND]=int(c.handbrake)
	row[WET]=c.wetness*100.
	row[ESC_ON]=int(c.stability.active)
	row[ESC_ENABLED]=int(d.aids and d.stability_enabled)
	row[TC_ENABLED]=int(d.aids and d.traction_enabled)
	row[BETA]=rad_to_deg(c.stability.sideslip)
	row[YAW_REF]=rad_to_deg(c.stability.yaw_ref)
	var m:=d.manual
	row[FLYWHEEL]=d.rpm
	row[INPUT_SHAFT]=m.shaft_rpm
	row[CLAMP]=d.clutch*100.
	row[PEDAL_POS]=m.pedal*100.
	row[FRICTION]=m.slip_kw
	row[PLATE_TEMP]=m.temperature
	row[SLIP_RPM]=m.slip_rpm
	row[WORK]=m.energy_j*.001
	row[MANUAL]=int(m.enabled)
	row[STALLED]=int(m.stalled)
	row[STARTER]=int(m.starter>0.)
	row[FADE]=m.fade*100. if m.enabled else 100.
	var col:=c.column
	# All signed traces use positive right, including the tyre's torque
	# back through the column. The solver itself uses positive left.
	row[WHEEL_COMMAND]=-rad_to_deg(col.target)*Truck.Rack.RATIO
	row[WHEEL_ROTATION]=-rad_to_deg(c.rack)*Truck.Rack.RATIO
	row[KINGPIN_L]=-col.left_nm
	row[KINGPIN_R]=-col.right_nm
	row[HAND_TORQUE]=-col.hand_nm
	row[WHEEL_RATE]=-rad_to_deg(col.rate)*Truck.Rack.RATIO
	row[STEER_MODE]=col.mode
	row[RETURN_ASSIST]=-col.return_nm
	row[TRAIL_L]=Truck.Rack.trail_m(c.wheels[0],c.pressure)*1000.
	row[TRAIL_R]=Truck.Rack.trail_m(c.wheels[1],c.pressure)*1000.
	for i in _peak.size():row[BODY_KN+i]=_peak[i]
	var shaft:=d.shaft
	row[TRANSFER]=shaft.speed*Truck.Drive.RPM
	row[FRONT_PACE]=(row[SPIN]+row[SPIN+1])*.5
	row[REAR_PACE]=(row[SPIN+2]+row[SPIN+3])*.5
	row[FRONT_NM]=shaft.front.torque
	row[REAR_NM]=shaft.rear.torque
	row[FRONT_ANGLE]=rad_to_deg(shaft.front.displacement)
	row[REAR_ANGLE]=rad_to_deg(shaft.rear.displacement)
	row[FRONT_WIND]=rad_to_deg(shaft.front.twist)
	row[REAR_WIND]=rad_to_deg(shaft.rear.twist)
	row[FRONT_TOOTH]=signf(shaft.front.torque)
	row[REAR_TOOTH]=signf(shaft.rear.torque)
	row[STORED]=shaft.elastic_j()
	row[SHAFT_LOSS]=shaft.work_j()
	row[CRANK]=d.crank_nm
	row[ENGINE_TRIM]=d.torque_trim
	row[TEETH]=shaft.contacts()
	for i in 4:
		var rubber:=c.wheels[i].rubber
		row[TREAD+i]=rubber.tread
		row[CARCASS+i]=rubber.body
		row[LINER+i]=rubber.liner
		row[RUNNING_KPA+i]=rubber.kpa
		row[SLIDING_HEAT+i]=rubber.sliding_kw
		row[FLEX_HEAT+i]=rubber.rolling_kw
		row[THERMAL_GRIP+i]=rubber.grip()*100.
		row[TYRE_WORK+i]=rubber.input_j*.001
	_data[_pointer]=row
	_pointer=(_pointer+1)%CAPACITY
	count=mini(CAPACITY,count+1)

func ago(index: int) -> PackedFloat32Array:
	if count==0: return PackedFloat32Array()
	return _data[posmod(_pointer-1-clampi(index,0,count-1),CAPACITY)]

func export_csv(file: String) -> Error:
	if count<1: return ERR_UNAVAILABLE
	var output:=FileAccess.open(file,FileAccess.WRITE)
	if not output: return FileAccess.get_open_error()
	output.store_csv_line(PackedStringArray(COLUMNS))
	for i in range(count-1,-1,-1):
		var row:=ago(i)
		var values:=PackedStringArray()
		for j in row.size():
			if j==MODE:
				values.append(["2H","4H","4L"][int(row[j])])
			elif j in [SURFACE,OTHER_SURFACES,OTHER_SURFACES+1,OTHER_SURFACES+2]:
				values.append(Ground.LABEL[int(row[j])])
			else:
				values.append(String.num(row[j],5))
		output.store_csv_line(values)
	output.flush()
	var err:=output.get_error()
	output.close()
	return err
