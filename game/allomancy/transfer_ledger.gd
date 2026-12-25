extends RefCounted
## A balance uses state sampled independently of the transfer entries.
## Angular momentum and impulses must share a fixed reference origin.

static func balance(before: Dictionary, after: Dictionary, transfers: Array) -> Dictionary:
	var energy: float = after.energy_j - before.energy_j
	var linear: Vector3 = after.momentum_ns - before.momentum_ns
	var angular: Vector3 = after.angular_momentum_nms - before.angular_momentum_nms
	var passive_violations: Array = []
	for transfer in transfers:
		energy -= transfer.work_j
		linear -= transfer.impulse_ns
		angular -= transfer.angular_impulse_nms
		if transfer.contract == "passive" and transfer.work_j > 0.0:
			passive_violations.append(transfer.domain)
	return {"energy_residual_j": energy, "linear_residual_ns": linear,
		"angular_residual_nms": angular, "passive_positive_work": passive_violations}

## Fixed-pose instantaneous kick. Returns modeled transfer, not measured work
## across a Jolt tick. Combine each body's simultaneous impulses before calling.
static func kick(body: Dictionary, linear: Vector3, angular: Vector3) -> Dictionary:
	var dv: Vector3 = linear * body.inverse_mass
	var dw: Vector3 = body.inverse_inertia * angular
	return {"mid_linear": body.velocity + 0.5 * dv, "mid_angular": body.spin + 0.5 * dw,
		"work_j": linear.dot(body.velocity + 0.5 * dv) + angular.dot(body.spin + 0.5 * dw),
		"impulse_ns": linear, "angular_impulse_nms": angular + body.position.cross(linear)}
