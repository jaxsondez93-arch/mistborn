extends SceneTree
const Modal := preload("res://allomancy/modal_impact.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var drop: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var hz: int = drop.hz
	# Fixed physical window enclosing impact but excluding most of the fall.
	var before: Dictionary = drop.trace[roundi(0.55 * hz)]
	var after: Dictionary = drop.trace[roundi(0.65 * hz)]
	var contact: Dictionary = {}
	for row in drop.trace:
		if not row.contacts.is_empty():
			contact = row.contacts[0]
			break
	var loss: float = before.energy_j - after.energy_j
	var j: Array = contact.impulse_ns
	var impulse := Vector3(j[0], j[1], j[2])
	var modes := [
		{"axis": Vector3.UP, "modal_mass": 1.0, "frequency_hz": 440.0,
			"internal_rate": 4.0, "radiation_rate": 0.8, "energy_j": 0.0, "phase": 0.0},
		{"axis": Vector3(1, 1, 1).normalized(), "modal_mass": 1.0, "frequency_hz": 713.0,
			"internal_rate": 6.0, "radiation_rate": 1.2, "energy_j": 0.0, "phase": 0.0}]
	# Trial allocation, not a contact-work measurement. Leave the unaffiliated
	# residual untouched rather than crediting it to heat.
	var budget := maxf(loss, 0.0) * 0.01
	var unused := Modal.excite(modes, impulse, budget, 1.0)
	var injected: float = modes[0].energy_j + modes[1].energy_j
	var radiation := 0.0
	var heat := 0.0
	for step in range(hz):
		var packets: Array = []
		var outputs := Modal.advance(modes, Vector3.ZERO, float(step) / hz, 1.0 / hz, packets)
		heat += outputs.x
		for packet in packets:
			radiation += packet.energy_j
	var remaining: float = modes[0].energy_j + modes[1].energy_j
	var balance := injected - radiation - heat - remaining
	print(JSON.stringify({"hz": hz, "height_m": drop.first.position_m[1], "impact_window_s": [before.t_s, after.t_s],
		"before_j": before.energy_j, "after_j": after.energy_j, "loss_j": loss,
		"reported_first_impulse_ns": j, "injected_j": injected, "unallocated_j": loss - budget + unused,
		"radiation_j": radiation, "heat_j": heat, "remaining_j": remaining, "modal_balance_j": balance}))
	quit(0 if loss > 0.0 and injected > 0.0 and absf(balance) < 1e-6 else 1)
