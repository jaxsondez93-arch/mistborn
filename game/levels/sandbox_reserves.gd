extends RefCounted

var steel: float = 0.0
var iron: float = 0.0
var cooldown_s: float = 0.0


func reset(config: Resource) -> void:
	steel = config.max_reserve
	iron = config.max_reserve
	cooldown_s = 0.0


func tick(dt: float, push: bool, pull: bool, flare: bool, config: Resource) -> Vector2i:
	if dt <= 0.0:
		return Vector2i.ZERO
	cooldown_s = maxf(0.0, cooldown_s - dt)
	var drain: float = config.burn_drain * dt
	if flare:
		drain *= config.flare_drain_multiplier
	if push:
		steel = maxf(0.0, steel - drain)
	elif not pull:
		steel = maxf(0.0, steel - config.sight_drain * dt)
	if pull:
		iron = maxf(0.0, iron - drain)
	elif not push:
		iron = maxf(0.0, iron - config.sight_drain * dt)
	return Vector2i(1 if push and steel > 0.0 else 0, 1 if pull and iron > 0.0 else 0)


func refill(config: Resource) -> bool:
	if cooldown_s > 0.0:
		return false
	steel = config.max_reserve
	iron = config.max_reserve
	cooldown_s = config.vial_cooldown_s
	return true
