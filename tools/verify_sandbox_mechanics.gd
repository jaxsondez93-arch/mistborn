extends SceneTree

const Force := preload("res://allomancy/sandbox_force.gd")
const Reserves := preload("res://levels/sandbox_reserves.gd")
const Tuning := preload("res://levels/sandbox_defaults.tres")

func _initialize() -> void:
	var f := Tuning.max_force_n
	var r := Tuning.softening_m
	var base := Force.magnitude(r, 0.0, false, Tuning)
	if not is_equal_approx(Force.magnitude(0.0, 0.0, false, Tuning), f) \
			or not is_equal_approx(base, f / 4.0) \
			or Force.magnitude(Tuning.max_range_m, 0.0, true, Tuning) != 0.0 \
			or not is_equal_approx(Force.magnitude(r, 0.6, false, Tuning), base * 0.4) \
			or not is_equal_approx(Force.magnitude(r, 0.6, true, Tuning), base * 1.75 * 0.7) \
			or Force.magnitude(r, 1.0, true, Tuning) != 0.0:
		_fail("Bounded force, range cutoff, resistance or flare")
		return
	var p := Vector3(80, 200, 0)
	var q := Vector3(-80, 200, 0)
	var w := Force.hover_weights(p, q, 240.0)
	if not (p * w.x + q * w.y).is_equal_approx(Vector3.UP * 240.0) \
			or Force.hover_weights(p, q, 500.0) != Vector2.ONE:
		_fail("Hover net-force equality or infeasible fallback")
		return
	var points := PackedVector3Array([Vector3(0.2, 0, -3), Vector3(0, 0, -3), Vector3(0, 0, 2)])
	if Force.target_index(Vector3.ZERO, Vector3.FORWARD, points, 0, Tuning) != 0 \
			or Force.target_index(Vector3.ZERO, Vector3.FORWARD, points, 0, Tuning, 0) != 1:
		_fail("Target lock hysteresis or exclude filter")
		return
	var rim := PackedVector3Array([Vector3.FORWARD.rotated(Vector3.UP,
		deg_to_rad(Tuning.target_cone_deg + Tuning.target_retention_deg * 0.5))])
	if Force.target_index(Vector3.ZERO, Vector3.FORWARD, rim, -1, Tuning) != -1 \
			or Force.target_index(Vector3.ZERO, Vector3.FORWARD, rim, 0, Tuning) != 0:
		_fail("Retain an existing lock at the rim without acquiring a new one")
		return
	var reserve := Reserves.new()
	reserve.reset(Tuning)
	if reserve.tick(1.0, true, false, true, Tuning) != Vector2(1.0, 0.0) \
			or reserve.steel != Tuning.max_reserve - 3.0 * Tuning.burn_drain or reserve.iron != Tuning.max_reserve:
		_fail("Independent flare reserve spend")
		return
	reserve.reset(Tuning)
	reserve.steel = Tuning.burn_drain * 0.25
	if reserve.tick(0.5, true, false, false, Tuning) != Vector2(0.5, 0.0) \
			or reserve.steel != 0.0:
		_fail("Partial funded burn duration")
		return
	if reserve.tick(0.5, true, false, false, Tuning) != Vector2.ZERO \
			or reserve.iron != Tuning.max_reserve or not reserve.refill(Tuning) or reserve.refill(Tuning):
		_fail("Depletion or vial cooldown")
		return
	reserve.tick(Tuning.vial_cooldown_s, false, false, false, Tuning)
	if not reserve.refill(Tuning):
		_fail("Vial cooldown did not expire")
		return
	print("Sandbox force, hover, target lock, reserves, flare, and vial cooldown PASS")
	quit()

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
