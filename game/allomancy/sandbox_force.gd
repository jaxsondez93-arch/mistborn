extends RefCounted

static func magnitude(distance: float, resistance: float, flare: bool, config: Resource) -> float:
	var r := maxf(0.0, distance)
	var r0 := maxf(0.001, config.softening_m)
	var range_fade := 1.0 - smoothstep(config.fade_range_m, config.max_range_m, r)
	var eta := clampf(resistance, 0.0, 1.0)
	if flare and eta >= 0.5 and eta <= 0.8:
		eta *= float(config.flare_resistance_scale)
	return float(config.max_force_n) * (float(config.flare_multiplier) if flare else 1.0) \
		* pow(r0 / (r + r0), 2) * range_fade * (1.0 - eta)


## Solve the vertical equality, then minimize squared horizontal force on the feasible segment.
static func hover_weights(push_force: Vector3, pull_force: Vector3, vertical_goal_n: float) -> Vector2:
	var y1 := push_force.y
	var y2 := pull_force.y
	if y1 <= 0.0 or y2 <= 0.0 or vertical_goal_n < 0.0 or vertical_goal_n > y1 + y2:
		return Vector2.ONE
	var lo := maxf(0.0, (vertical_goal_n - y2) / y1)
	var hi := minf(1.0, vertical_goal_n / y1)
	var p := Vector2(push_force.x, push_force.z)
	var q := Vector2(pull_force.x, pull_force.z)
	var base := q * (vertical_goal_n / y2)
	var slope := p - q * (y1 / y2)
	var w := clampf(-base.dot(slope) / slope.length_squared(), lo, hi) if slope.length_squared() > 1e-12 else (lo + hi) * 0.5
	return Vector2(w, clampf((vertical_goal_n - w * y1) / y2, 0.0, 1.0))


static func target_index(origin: Vector3, aim: Vector3, points: PackedVector3Array, previous: int,
		config: Resource, exclude: int = -1) -> int:
	var direction := aim.normalized()
	var cone := cos(deg_to_rad(config.target_cone_deg))
	var retained_cone := cos(deg_to_rad(minf(180.0, config.target_cone_deg + config.target_retention_deg)))
	var best := -1
	var best_score := -INF
	for i in points.size():
		if i == exclude:
			continue
		var delta := points[i] - origin
		var distance := delta.length()
		if distance <= 0.001 or distance >= config.max_range_m:
			continue
		var alignment := direction.dot(delta / distance)
		if alignment < (retained_cone if i == previous else cone):
			continue
		var score := alignment - 0.25 * distance / float(config.max_range_m)
		if i == previous:
			score += float(config.target_hysteresis)
		if score > best_score:
			best_score = score
			best = i
	return best
