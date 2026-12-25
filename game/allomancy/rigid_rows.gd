extends RefCounted
## World-frame 6-DoF Jacobian rows. Body twists are about their centres of mass.
## Static bodies are omitted from a row. Each dynamic body occurs at most once.

static func term(body: int, offset: Vector3, axis: Vector3) -> Dictionary:
	return {"body": body, "linear": axis, "angular": offset.cross(axis)}

static func velocity(twists: Array, terms: Array) -> float:
	var value := 0.0
	for t in terms:
		var twist: Dictionary = twists[t.body]
		value += t.linear.dot(twist.linear) + t.angular.dot(twist.angular)
	return value

static func response(bodies: Array, terms: Array) -> Array:
	var result: Array = []
	for t in terms:
		var body: Dictionary = bodies[t.body]
		result.append({"body": t.body, "linear": t.linear * body.inverse_mass,
			"angular": body.inverse_inertia * t.angular})
	return result

static func apply(twists: Array, delta: Array, impulse: float) -> void:
	for t in delta:
		var twist: Dictionary = twists[t.body]
		twist.linear += t.linear * impulse
		twist.angular += t.angular * impulse

static func projected(bodies: Array, twists: Array, rows: Array, warm: Dictionary, sweeps: int) -> Dictionary:
	var prepared: Array = []
	var accumulated := {}
	for row in rows:
		var delta := response(bodies, row.terms)
		var diagonal := 0.0
		for i in range(delta.size()):
			diagonal += row.terms[i].linear.dot(delta[i].linear) + row.terms[i].angular.dot(delta[i].angular)
		var start := clampf(warm.get(row.id, 0.0), row.lower, row.upper) if diagonal > 0.0 else 0.0
		prepared.append({"delta": delta, "diagonal": diagonal})
		accumulated[row.id] = start
		apply(twists, delta, start)
	for sweep in range(sweeps):
		for i in range(rows.size()):
			var row: Dictionary = rows[i]
			var entry: Dictionary = prepared[i]
			if entry.diagonal <= 0.0:
				continue
			var old: float = accumulated[row.id]
			var next := clampf(old + (row.target - velocity(twists, row.terms)) / entry.diagonal,
				row.lower, row.upper)
			apply(twists, entry.delta, next - old)
			accumulated[row.id] = next
	return accumulated

## Physical rows can be bilateral, normal-only, or one-way actuators.
## Split rows contain only positional normal correction targets, in m/s;
## integrate the returned pseudo-twist into pose, never into physical momentum.
static func solve(bodies: Array, free: Array, rows: Array, split_rows: Array,
		warm: Dictionary, sweeps: int) -> Dictionary:
	var physical := free.duplicate(true)
	var split: Array = []
	for body in bodies:
		split.append({"linear": Vector3.ZERO, "angular": Vector3.ZERO})
	var impulses := projected(bodies, physical, rows, warm, sweeps)
	var correction := projected(bodies, split, split_rows, {}, sweeps)
	return {"twists": physical, "impulses": impulses, "split_twists": split,
		"split_impulses": correction}
