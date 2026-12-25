extends SceneTree
const Spring := preload("res://levels/camera_spring.gd")

func _initialize() -> void:
	for hz in [120, 240]:
		var dt := 1.0 / float(hz)
		for damping in [1.0, 0.7]:
			var state: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
			var energy := 50.0
			for tick in range(hz):
				state = Spring.advance(state[0], state[1], Vector3.RIGHT, Vector3.RIGHT, 10.0, damping, dt)
				var t := (tick + 1) * dt
				var a: float = 10.0 * damping
				var b := sqrt(100.0 - a * a)
				var expected := 1.0 - exp(-a * t) * (cos(b * t) + a * (sin(b * t) / b if b > 0.0 else t))
				var next_energy := 0.5 * (state[1].length_squared() + 100.0 * (state[0] - Vector3.RIGHT).length_squared())
				if absf(state[0].x - expected) > 0.00002 or next_energy > energy + 0.00002:
					_fail("Analytical step response or held-target energy")
					return
				energy = next_energy
		var moving: Array[Vector3] = [-0.4 * Vector3.RIGHT, 2.0 * Vector3.RIGHT]
		var orientation := Quaternion.IDENTITY
		var rate := Vector3.ZERO
		for tick in range(hz):
			moving = Spring.advance(moving[0], moving[1], Vector3.RIGHT * (2.0 * tick * dt),
				Vector3.RIGHT * (2.0 * (tick + 1) * dt), 10.0, 1.0, dt)
			var desired := Quaternion(Vector3.UP if tick < hz / 2 else Vector3.RIGHT, 2.0)
			var next := Spring.angular_rate(orientation, desired, rate, 1.2, 5.0, dt)
			var rotated := Spring.rotate(orientation, 0.5 * (rate + next), dt)
			if next.length() > 1.20001 or next.distance_to(rate) > 5.0 * dt + 0.00001:
				_fail("Angular speed or acceleration on reversal")
				return
			orientation = rotated
			rate = next
		if absf(moving[0].x - 1.6) > 0.00002 or absf(moving[1].x - 2.0) > 0.00002:
			_fail("Linear target steady-state lag")
			return
	print("Camera spring 120/240 Hz analytical response, decay, linear lag, and angular reversal PASS")
	quit()

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
