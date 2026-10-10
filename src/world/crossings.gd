class_name Crossings
## Signals for pedestrian crossings (level data "crossings"). Each crossing
## alternates a walk phase and a drive phase; offsets keep neighbors out of sync.

const CYCLE := 18.0
const WALK := 6.0
const HALF_WIDTH := 1.6


## All-red seconds at the start of the closed phase: cars already stop, walkers
## still wait, so a car too close to stop when the phase turns clears the band
## before anyone steps out.
const CLEARANCE := 2.0


static func walk(c: Dictionary) -> bool:
	var p := _phase(c)
	return p >= CLEARANCE and p < WALK


static func closed_to_cars(c: Dictionary) -> bool:
	return _phase(c) < WALK


## In the all-red: a car that can no longer stop before the band carries on.
static func clearing(c: Dictionary) -> bool:
	return _phase(c) < CLEARANCE


static func _phase(c: Dictionary) -> float:
	return fposmod(Game.sim_time + c["at"] * 1.37, CYCLE)


## True if p is on the crossing's striped band within the road.
static func in_band(c: Dictionary, p: Vector3) -> bool:
	var along: float = p.z if c["axis"] == "z" else p.x
	var across: float = p.x if c["axis"] == "z" else p.z
	return absf(across - c["at"]) < HALF_WIDTH and along > c["road"].x and along < c["road"].y
