extends RefCounted

const K := 824040.0
const DELTA := 1.0
const EPSILON := 0.1
const FADE_START := 0.75
const DEFAULT_FORCE_CAP := 1200.0


static func on_player(separation: Vector3, metal_mass: float) -> Vector3:
	var r := separation.length()
	return -(K * metal_mass) * separation / (maxf(r, EPSILON) * pow(r + DELTA, 2))


static func fade(along: float, speed_limit: float) -> float:
	var u := clampf((along / speed_limit - FADE_START) / (1.0 - FADE_START), 0.0, 1.0)
	return (1.0 - u) * (1.0 - u) * (1.0 + 2.0 * u)


static func force_budget(along: float, speed_limit: float, gravity_drift: float,
		inverse_mass: float, dt: float) -> float:
	return maxf(0.0, speed_limit - along - maxf(0.0, gravity_drift)) / (inverse_mass * dt)
