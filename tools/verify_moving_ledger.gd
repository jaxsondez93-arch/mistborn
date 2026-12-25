extends SceneTree

const World := preload("res://allomancy/world_step.gd")
const Ledger := preload("res://allomancy/transfer_ledger.gd")

func _initialize() -> void:
	var event := {"position": Vector3.ZERO, "epoch_s": 0.0, "local_offset_s": 0.0,
		"frequency_hz": 440.0, "duration_s": 0.08, "energy_j": 1.0}
	var laws := {"clock": 8.0, "cadence_mix": 1.0, "carrier_mix": 1.0,
		"amplitude_gain": 1.0, "sound_speed": 343.0,
		"bubble": {"center": Vector3.ZERO, "velocity": Vector3(34.3, 0, 0), "radius": 1.0}}
	var receiver := Vector3(10, 0, 0)
	var outbound := World.transmit(event, receiver, laws)
	var crossing := 1.0 / (8.0 * 343.0 - 34.3)
	var arrival := crossing + (9.0 - 34.3 * crossing) / 343.0
	var actions := {"receiver": receiver, "impulses": [], "contacts": [],
		"kick_work_j": 0.0, "vibration_energy_j": 1.0, "vibrations": [event]}
	var before_arrival := World.step(World.initial(), actions, laws, 0.001)
	actions.vibrations = []
	var after_arrival := World.step(before_arrival.next_world, actions, laws, 0.04)
	laws.proper_speed = false
	var fixed_speed := World.transmit(event, receiver, laws)
	laws.proper_speed = true
	var outside_event := event.duplicate()
	outside_event.position = Vector3(-10, 0, 0)
	var round_trip := World.transmit(outside_event, receiver, laws)
	var miss := World.transmit(outside_event, Vector3(-10, 10, 0), laws)
	var pulse := Ledger.kick({"position": Vector3.UP, "velocity": Vector3.RIGHT, "spin": Vector3.BACK,
		"inverse_mass": 0.5, "inverse_inertia": Basis.IDENTITY}, Vector3.RIGHT * 2, Vector3.BACK * 3)
	pulse.merge({"domain": "test kick", "contract": "active"})
	# Independent state calculation: mass 2, unit inertia, v_x 1 -> 2, omega_z 1 -> 4.
	var initial := {"energy_j": 1.5, "momentum_ns": Vector3.RIGHT * 2, "angular_momentum_nms": Vector3.FORWARD}
	var final := {"energy_j": 12.0, "momentum_ns": Vector3.RIGHT * 4, "angular_momentum_nms": Vector3.ZERO}
	var balance := Ledger.balance(initial, final, [pulse])
	if absf(outbound.frequency_hz - 3862.222222) > 0.01 or not is_equal_approx(outbound.arrival_s, arrival) \
			or outbound.crossings.size() != 1 or not is_equal_approx(fixed_speed.frequency_hz, 3520.0) \
			or round_trip.crossings.size() != 2 or not is_equal_approx(round_trip.frequency_hz, 440.0) \
			or not miss.crossings.is_empty() or not is_equal_approx(miss.frequency_hz, 440.0) \
			or not before_arrival.observer_readings.arrivals.is_empty() \
			or not is_equal_approx(before_arrival.energy_impulse_ledger.bubble_acoustic_work_j, outbound.energy_j - 1.0) \
			or after_arrival.observer_readings.arrivals.size() != 1 \
			or after_arrival.energy_impulse_ledger.bubble_acoustic_work_j != 0.0 \
			or not is_zero_approx(balance.energy_residual_j) or not balance.linear_residual_ns.is_zero_approx() \
			or not balance.angular_residual_nms.is_zero_approx():
		push_error("Moving interface or discrete kick ledger regression")
		quit(1)
		return
	print("Moving crossing, reciprocity, miss, crossing-time work, and 6-DoF kick balances PASS")
	quit()
