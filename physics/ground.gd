extends RefCounted
## Dimensionless tuning curves for all-terrain tyres. Each wheel samples independently.
enum { ROAD, GRAVEL, ROCK, MUD, GRASS, WATER, SAND }
const LABEL := ["柏油", "碎石", "岩面", "湿泥", "草地", "浅滩", "砂土"]
const GRIP := [0.93, 0.75, 0.90, 0.415, 0.595, 0.50, 0.64]
# Peak transverse force relative to the longitudinal limit for a tall
# all-terrain tread. Cornering and braking consume the same friction ellipse.
const LATERAL := [.89,.94,.91,.92,.925,.94,.92]
const ROLL := [0.014, 0.032, 0.024, 0.092, 0.047, 0.07, 0.086]
const PEAK_SLIP := [0.108, 0.165, 0.13, 0.24, 0.18, 0.19, 0.225]
const SLIDE := [0.82, 0.85, 0.84, 0.68, 0.72, 0.76, 0.88]
# Fractional grip loss in a soaked surface preset. Standing water and
# already wet mud have their own contact model. These are game coefficients.
const WET_LOSS := [.145,.138,.297,.089,.314,0.,.064]
const FILM_LOSS := [.215,.069,.131,.025,.082,0.,.042]
const WET_ROLL := [.004,.011,.006,.021,.014,0.,.005]

static func wet_grip(surface: int, saturation: float, speed: float) -> float:
	var film:=saturation*saturation*smoothstep(5.,29.,absf(speed))
	return 1.-WET_LOSS[surface]*saturation-FILM_LOSS[surface]*film
