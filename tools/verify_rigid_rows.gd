extends SceneTree

const Rows := preload("res://allomancy/rigid_rows.gd")

func _initialize() -> void:
	var inertia := Basis.from_scale(Vector3(2.0, 1.0, 1.0 / 1.2))
	var bodies := [{"inverse_mass": 0.5, "inverse_inertia": inertia}]
	var zero := [{"linear": Vector3.ZERO, "angular": Vector3.ZERO}]
	var pair := [
		{"id": 0, "terms": [Rows.term(0, Vector3.UP * 0.5, Vector3.RIGHT)], "lower": 0.0, "upper": 10.0, "target": 100.0},
		{"id": 1, "terms": [Rows.term(0, Vector3.DOWN * 0.5, Vector3.LEFT)], "lower": 0.0, "upper": 10.0, "target": 100.0}]
	var torque := Rows.solve(bodies, zero, pair, [], {}, 4)
	# The second row is a unilateral stop. At a target of zero it must
	# react to the negative cross term from the first row's impulse.
	var stop: Dictionary = pair[1].duplicate()
	stop.target = 0.0
	stop.upper = INF
	var coupled := Rows.solve(bodies, zero, [pair[0], stop], [], {1: 0.3}, 8)
	var redundant: Array = []
	for i in range(7):
		redundant.append({"id": i, "terms": [Rows.term(0, Vector3.ZERO, Vector3.RIGHT)],
			"lower": 0.0, "upper": 2.0, "target": 1.5})
	var normal := {"id": 7, "terms": [Rows.term(0, Vector3.ZERO, Vector3.UP)],
		"lower": 0.0, "upper": INF, "target": 0.2}
	var cold := Rows.solve(bodies, zero, redundant, [normal], {}, 8)
	var warm := Rows.solve(bodies, zero, redundant, [normal], cold.impulses, 1)
	var impulse_sum := 0.0
	for impulse in warm.impulses.values():
		if impulse < 0.0 or impulse > 2.0:
			push_error("Redundant row escaped box")
			quit(1)
			return
		impulse_sum += impulse
	if not is_equal_approx(coupled.impulses[1], 70.0 / 17.0) \
			or not is_zero_approx(Rows.velocity(coupled.twists, stop.terms)) \
			or not torque.twists[0].linear.is_zero_approx() \
			or not torque.twists[0].angular.is_equal_approx(Vector3(0, 0, -10.0 / 1.2)) \
			or not is_equal_approx(impulse_sum, 3.0) \
			or not warm.twists[0].linear.is_equal_approx(Vector3(1.5, 0, 0)) \
			or not warm.split_twists[0].linear.is_equal_approx(Vector3(0, 0.2, 0)):
		push_error("6-DoF torque, rank-one warm start, or split correction regression")
		quit(1)
		return
	print("Pure torque, coupled normal stop, rank-one seven-link box solve, warm start, and split correction PASS")
	quit()
