extends RefCounted

const MAX_HP := 100.0
const MAX_STAMINA := 100.0

# Gameplay tuning, not a real-world injury model.
const SAFE_LANDING_SPEED_M_S := 5.0
const FATAL_LANDING_SPEED_M_S := 12.0
const LANDING_DAMAGE_MAX := MAX_HP
const STAMINA_RECOVERY_PER_S := 20.0

var hp: float = MAX_HP
var stamina: float = MAX_STAMINA
var safe_landing_m_s := SAFE_LANDING_SPEED_M_S
var fatal_landing_m_s := FATAL_LANDING_SPEED_M_S
var recovery_per_s := STAMINA_RECOVERY_PER_S


func reset() -> void:
	hp = MAX_HP
	stamina = MAX_STAMINA


func spend(rate: float, dt: float) -> bool:
	var cost := rate * dt
	if rate < 0.0 or dt < 0.0 or cost > stamina:
		return false
	stamina = clampf(stamina - cost, 0.0, MAX_STAMINA)
	return true


func recover(dt: float) -> void:
	if dt <= 0.0:
		return
	stamina = clampf(stamina + recovery_per_s * dt, 0.0, MAX_STAMINA)


func land(down_speed_m_s: float) -> void:
	if down_speed_m_s <= safe_landing_m_s:
		return
	var fraction := clampf((down_speed_m_s - safe_landing_m_s) \
		/ maxf(0.001, fatal_landing_m_s - safe_landing_m_s), 0.0, 1.0)
	damage(LANDING_DAMAGE_MAX * fraction)


func damage(amount: float) -> void:
	if amount <= 0.0:
		return
	hp = clampf(hp - amount, 0.0, MAX_HP)
