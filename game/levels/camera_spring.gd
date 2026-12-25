extends RefCounted

## Exact for a linearly interpolated target, with 0 < damping <= 1.
static func advance(position: Vector3, velocity: Vector3, from: Vector3, to: Vector3,
		omega: float, damping: float, dt: float) -> Array[Vector3]:
	var a := damping * omega
	var b := omega * sqrt(1.0 - damping * damping)
	var c := cos(b * dt)
	var s := sin(b * dt) / b if b > 0.0 else dt
	var decay := exp(-a * dt)
	var target_velocity := (to - from) / dt
	var particular := -2.0 * a / (omega * omega) * target_velocity
	var error := position - from - particular
	var rate := velocity - target_velocity
	return [to + particular + decay * ((c + a * s) * error + s * rate),
		target_velocity + decay * (-omega * omega * s * error + (c - a * s) * rate)]

## World-space angular velocity for the shortest path. The velocity ball is
## convex: moving toward a speed-clamped command preserves both bounds.
static func angular_rate(current: Quaternion, target: Quaternion, rate: Vector3,
		max_speed: float, max_accel: float, dt: float) -> Vector3:
	var delta := (target * current.inverse()).normalized()
	var axis := Vector3(delta.x, delta.y, delta.z)
	if delta.w < 0.0:
		delta = -delta
		axis = -axis
	var length := axis.length()
	var command := Vector3.ZERO
	if length > 0.0:
		var angle := 2.0 * atan2(length, delta.w)
		var speed := minf(angle / dt, sqrt(2.0 * max_accel * angle))
		command = axis * (minf(speed, max_speed) / length)
	return rate.move_toward(command, max_accel * dt)

## Integrate the average angular rate over this tick (world-space increment).
static func rotate(rotation: Quaternion, average_rate: Vector3, dt: float) -> Quaternion:
	var speed := average_rate.length()
	return (Quaternion(average_rate / speed, speed * dt) * rotation).normalized() if speed > 0.0 else rotation
