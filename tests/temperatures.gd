extends SceneTree
## One isolated tyre and a loaded single-wheel stand. The stationary,
## free-rolling and locked cases separate power at the carcass, tread
## and disc. All fluxes are signed joules at thermal step boundaries.
const Heat=preload("res://physics/tyre_heat.gd")
const Wheel=preload("res://physics/wheel.gd")
const Disc=preload("res://physics/disc.gd")
const DT:=1./120.
var tests:=0
var failed:=0
var worst:=0.

func check(ok:bool,note:String)->void:
	tests+=1
	if not ok:
		failed+=1
		printerr("FAIL ",note)

func balance(h:Heat,initial:=0.)->void:
	worst=maxf(worst,absf(initial+h.hub_j+h.input_j-h.removed_j-h.stored_j()))

func _initialize()->void:
	var h:=Heat.new()
	check(h.grip()==1. and h.kpa==240. and h.stored_j()==0.,"ambient")
	for cold in [130.,180.,240.,280.]:
		h.reset(cold/240.)
		check(absf(h.kpa-cold)<1.e-6,"cold setting")
		for warm in [24.,38.,68.]:
			h.liner=warm
			var kg:=h.fill(cold/240.)*240.
			var expected:float=(cold+101.325)*(warm+273.15)/297.15-101.325
			check(absf(expected-kg)<1.e-6,"constant volume")
	h.reset()
	for i in 1200:
		h.contact(60.,4.)
		h.update(DT,54.,22.,0.,-INF)
		balance(h)
	print("10 s tyre %.3f/%.3f/%.3f Celsius, %.3f kPa, %.2f kW"%[h.tread,h.body,h.liner,h.kpa,h.power_kw])
	check(absf(h.input_j-76800.)<1.e-5 and absf(h.power_kw-7.68)<1.e-5,"known thermal power")
	check(h.tread>35. and h.tread>h.body and h.body>h.liner and h.liner>24.,"thermal lag")
	var prev:=h.tread
	var pressure:=h.kpa
	for i in 10800:
		h.update(DT,0.,0.,0.,-INF)
		balance(h)
	check(h.tread<prev and h.kpa>pressure and h.power_kw==0.,"pressure can rise after sliding")
	print("90 s soak %.3f/%.3f/%.3f Celsius, %.3f kPa"%[h.tread,h.body,h.liner,h.kpa])
	var dry:=cool(0.,-INF,17.)
	var rain:=cool(1.,-INF,17.)
	var still:=cool(0.,-INF,0.)
	var water:=cool(0.,.25,3.)
	print("25 s cooling from 85 C still %.1f dry %.1f wet %.1f bath %.1f"%[still,dry,rain,water])
	check(still>dry and dry>rain and rain>water and water>Heat.AMBIENT,"cooling order")
	h.reset()
	for i in 5100:
		h.contact(1125.,180.)
		h.update(DT,142.,.2,0.,-INF)
		balance(h)
	check(h.tread==Heat.HOT_LIMIT and h.body<h.tread and h.grip()<.8,"bounded extreme heating")
	h.reset(150./240.)
	check(h.stored_j()==0. and h.kpa==150. and h.removed_j==0. and h.hub_j==0.,"cold restart")
	rotor()
	var parked:=stand(0.,0.,3300.)
	var cruise:=stand(15.,1.,0.)
	var locked:=stand(15.,0.,4600.)
	var reverse:=stand(-15.,0.,4600.)
	var spun:=stand(0.,1.,0.,17.)
	var part:=stand(15.,.96,780.)
	check(parked.input_j==0. and parked.stored_j()==0.,"brake at rest")
	check(cruise.rolling_kw>.58 and cruise.sliding_kw<.025,"rolling heat")
	check(locked.sliding_kw>28. and locked.rolling_kw==0.,"all locked wheel heat on rubber")
	check(absf(reverse.input_j-locked.input_j)<.02,"reverse sign")
	check(spun.sliding_kw>25. and spun.tread>spun.body,"stationary spin")
	check(part.sliding_kw<locked.sliding_kw*.15 and part.hub_j>0.,"partial brake")
	check(worst<.001,"thermal balance")
	print("absolute heat balance error %.9f J"%worst)
	print("temperatures %d cases, %d failed"%[tests,failed])
	quit(1 if failed else 0)

func cool(rain:float,depth:float,v:float)->float:
	var h:=Heat.new()
	h.tread=85.
	h.body=43.
	h.liner=36.
	var initial:=h.stored_j()
	var prev:=initial
	for i in 3000:
		h.update(DT,v/.414,v,rain,depth)
		balance(h,initial)
		if h.stored_j()>prev+.0001:check(false,"no spontaneous heating")
		prev=h.stored_j()
	return h.tread

func rotor()->void:
	var d:=Disc.new()
	var h:=Heat.new()
	var err:=.0
	for i in 12000:
		if i<2160:d.friction(DT,422.,47.,47.)
		d.update(DT,47.,19.,.0,-INF)
		h.update(DT,47.,19.,.0,-INF,d)
		balance(h)
		# Heat credited to the tyre has left the disc and must only
		# appear once in the total loss to the environment.
		var losses:=d.removed_j-h.hub_j+h.removed_j
		err=maxf(err,absf(d.heat_j-losses-h.stored_j()-d.stored_energy()))
	check(err<.001 and h.hub_j>2500. and h.kpa>240.3,"hub transfer")
	print("disc→tyre %.2f kJ, %.2f kPa, combined imbalance %.9f J"%[h.hub_j*.001,h.kpa,err])

func stand(road:float,fraction:float,brake:float,extra:=.0)->Heat:
	var w:=Wheel.new(-.84,-1.37,5300.,.77)
	w._up=Vector3.UP
	w._ahead=Vector3.FORWARD
	w._right=Vector3.RIGHT
	w._friction=.93
	w._roll=.014
	w._vx=road
	var squash:=5300./Wheel.TYRE_K
	var radius:=Wheel.RADIUS-.48*squash
	var angular:=(road*fraction+extra)/radius
	for tick in 360:
		for j in 6:
			# Test stand holds prescribed hub height and belt speed.
			w.spin=angular
			w.before_spin=angular
			w.travel=0.
			w.travel_speed=0.
			w._gap=squash
			w.integrate(DT/6.,0.,brake,false)
		w.disc.update(DT,w.spin,road,0.,-INF)
		w.rubber.update(DT,w.spin,road,0.,-INF,w.disc)
		balance(w.rubber)
	var h:=w.rubber
	print("stand %.1f→%.1f brake %.0f, slip %.3f kW flex %.3f kW disc %.3f kW"%[road,angular*radius,brake,h.sliding_kw,h.rolling_kw,w.disc.power_kw])
	if angular==0.:check(w.disc.heat_j==0.,"disc does no work if locked")
	return h

