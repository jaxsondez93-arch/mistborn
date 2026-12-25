extends SceneTree
const Vitals := preload("res://levels/sandbox_vitals.gd")

func _initialize() -> void:
	var vitals := Vitals.new()
	if vitals.hp != Vitals.MAX_HP or vitals.stamina != Vitals.MAX_STAMINA:
		_fail("Initial vitals bounds")
		return
	if not vitals.spend(30.0, 2.0) or vitals.stamina != 40.0:
		_fail("Stamina spend")
		return
	if vitals.spend(21.0, 2.0) or vitals.stamina != 40.0:
		_fail("Insufficient spend must be atomic")
		return
	if not vitals.spend(40.0, 1.0) or vitals.stamina != 0.0:
		_fail("Stamina lower bound")
		return
	vitals.recover(1.0)
	if vitals.stamina != Vitals.STAMINA_RECOVERY_PER_S:
		_fail("Stamina regeneration")
		return
	vitals.recover(100.0)
	if vitals.stamina != Vitals.MAX_STAMINA:
		_fail("Stamina upper bound")
		return
	vitals.land(Vitals.SAFE_LANDING_SPEED_M_S)
	if vitals.hp != Vitals.MAX_HP:
		_fail("Safe landing")
		return
	vitals.land((Vitals.SAFE_LANDING_SPEED_M_S + Vitals.FATAL_LANDING_SPEED_M_S) * 0.5)
	if vitals.hp != Vitals.MAX_HP - Vitals.LANDING_DAMAGE_MAX * 0.5:
		_fail("Unsafe landing damage")
		return
	vitals.land(Vitals.FATAL_LANDING_SPEED_M_S + 1.0)
	vitals.damage(-10.0)
	if vitals.hp != 0.0:
		_fail("Damage lower bound")
		return
	vitals.reset()
	if vitals.hp != Vitals.MAX_HP or vitals.stamina != Vitals.MAX_STAMINA:
		_fail("Reset")
		return
	print("Sandbox vitals bounds, atomic spending, regeneration, landing, and reset PASS")
	quit()

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
