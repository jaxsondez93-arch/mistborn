extends RefCounted

var steel: float = 0.0
var iron: float = 0.0
var cooldown_s: float = 0.0


func reset(config: Resource) -> void:
	steel = config.max_reserve
	iron = config.max_reserve
	cooldown_s = 0.0


func tick(dt: float, push: bool, pull: bool, flare: bool, config: Resource) -> Vector2:
	if dt <= 0.0:
		return Vector2.ZERO
	cooldown_s = maxf(0.0, cooldown_s - dt)
	var drain_rate: float = config.burn_drain
	if flare:
		drain_rate *= config.flare_drain_multiplier
	var steel_fraction := 0.0
	var iron_fraction := 0.0
	if push:
		steel_fraction = minf(1.0, steel / (drain_rate * dt)) if drain_rate > 0.0 else 1.0
		steel = maxf(0.0, steel - drain_rate * dt)
	elif not pull:
		steel = maxf(0.0, steel - config.sight_drain * dt)
	if pull:
		iron_fraction = minf(1.0, iron / (drain_rate * dt)) if drain_rate > 0.0 else 1.0
		iron = maxf(0.0, iron - drain_rate * dt)
	elif not push:
		iron = maxf(0.0, iron - config.sight_drain * dt)
	return Vector2(steel_fraction, iron_fraction)


func refill(config: Resource) -> bool:
	if cooldown_s > 0.0:
		return false
	steel = config.max_reserve
	iron = config.max_reserve
	cooldown_s = config.vial_cooldown_s
	return true
