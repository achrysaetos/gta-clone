class_name Crossings
## Signals for pedestrian crossings (level data "crossings"). Each crossing
## alternates a walk phase and a drive phase; offsets keep neighbors out of sync.

const CYCLE := 18.0
const WALK := 6.0
const HALF_WIDTH := 1.6


static func walk(c: Dictionary) -> bool:
	return fposmod(Game.sim_time + c["at"] * 1.37, CYCLE) < WALK


## True if p is on the crossing's striped band within the road.
static func in_band(c: Dictionary, p: Vector3) -> bool:
	var along: float = p.z if c["axis"] == "z" else p.x
	var across: float = p.x if c["axis"] == "z" else p.z
	return absf(across - c["at"]) < HALF_WIDTH and along > c["road"].x and along < c["road"].y
