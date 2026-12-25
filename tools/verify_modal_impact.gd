extends SceneTree
const Modal := preload("res://allomancy/modal_impact.gd")
const World := preload("res://allomancy/world_step.gd")

func _initialize() -> void:
	var mode := {"axis": Vector3.UP, "modal_mass": 1.0, "energy_j": 0.0,
		"frequency_hz": 440.0, "internal_rate": 4.0, "radiation_rate": 1.0, "phase": 0.0}
	var modes := [mode]
	var heat := Modal.excite(modes, Vector3.DOWN, 10.0, 0.2)
	var cold: bool = mode.energy_j == 2.0 and heat == 8.0 and is_equal_approx(mode.phase, PI)
	Modal.excite(modes, Vector3.UP, 10.0, 0.2)
	var warm: bool = mode.energy_j == 4.0 and is_equal_approx(mode.phase, PI)
	var packets: Array = []
	var loss := Modal.advance(modes, Vector3.ZERO, 0.0, 0.08, packets)
	var remaining := 4.0 * exp(-0.8)
	var radiation := (4.0 - remaining) / 5.0
	var laws := {"clock": 8.0, "cadence_mix": 1.0, "carrier_mix": 1.0,
		"amplitude_gain": sqrt(8.0), "sound_speed": 343.0}
	var actions := {"vibrations": packets, "receiver": Vector3.RIGHT, "impulses": [],
		"contacts": [], "kick_work_j": 0.0, "vibration_energy_j": 4.0}
	var result := World.step(World.initial(), actions, laws, 0.03)
	var pulse: Dictionary = result.observer_readings.arrivals[0]
	var quarter := 0.25 / 3520.0
	var expected := -sqrt(radiation / 0.08) * sqrt(8.0) * sqrt(0.8 / (1.0 - exp(-0.8))) * exp(-40.0 * quarter)
	if not cold or not warm or not is_equal_approx(mode.energy_j, remaining) \
			or not is_equal_approx(loss.y, radiation) or not is_equal_approx(loss.x, 4.0 * radiation) \
			or not is_equal_approx(pulse.frequency_hz, 3520.0) or not is_equal_approx(pulse.duration_s, 0.01) \
			or not is_equal_approx(pulse.energy_j, radiation) \
			or not is_equal_approx(World.sample(pulse, pulse.arrival_s + quarter), expected):
		push_error("Modal cold/repeated impact, decay, or bubble regression")
		quit(1)
		return
	print("Cold and repeated modal impact, heat/radiation, 8x packet energy and sample PASS")
	quit()
