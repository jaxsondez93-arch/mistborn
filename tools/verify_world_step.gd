extends SceneTree

const WorldStep := preload("res://allomancy/world_step.gd")

func _initialize() -> void:
	var event := {"position": Vector3.ZERO, "epoch_s": 0.0, "local_offset_s": 8.0,
		"frequency_hz": 440.0, "duration_s": 0.08, "energy_j": 1.0}
	var laws := {"clock": 8.0, "cadence_mix": 1.0, "carrier_mix": 0.0,
		"amplitude_gain": 0.5, "sound_speed": 343.0}
	var receiver := Vector3(1, 0, 0)
	var preserved := WorldStep.transmit(event, receiver, laws)
	laws.carrier_mix = 1.0
	var shifted := WorldStep.transmit(event, receiver, laws)
	var actions := {"receiver": receiver, "impulses": [], "contacts": [],
		"kick_work_j": 0.0, "vibration_energy_j": 1.0, "vibrations": [event]}
	var early := WorldStep.step(WorldStep.initial(), actions, laws, 1.0)
	actions.vibrations = []
	var arrived := WorldStep.step(early.next_world, actions, laws, 0.01)
	var later := WorldStep.step(arrived.next_world, actions, laws, 0.01)
	if preserved.frequency_hz != 440.0 or shifted.frequency_hz != 3520.0 \
			or not is_equal_approx(shifted.arrival_s, 1.0 + 1.0 / 343.0) \
			or not is_equal_approx(shifted.duration_s, 0.01) \
			or not is_equal_approx(shifted.energy_j, 0.03125) \
			or WorldStep.sample(shifted, 1.0) != 0.0 \
			or not is_equal_approx(WorldStep.sample(shifted, shifted.arrival_s + 0.25 / 3520.0), shifted.pressure_scale) \
			or not early.observer_readings.arrivals.is_empty() \
			or arrived.observer_readings.arrivals.size() != 1 \
			or not later.observer_readings.arrivals.is_empty() \
			or not is_equal_approx(arrived.energy_impulse_ledger.bubble_acoustic_work_j, -0.96875):
		push_error("World-step boundary or event regression")
		quit(1)
		return
	print("440/3520 Hz, cadence, gain, waveform, and single arrival PASS")
	quit()
