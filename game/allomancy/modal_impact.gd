extends RefCounted
## Reduced-order envelope model. Mode axes are body-local projection proxies.

static func excite(modes: Array, impulse: Vector3, loss_j: float, coupling: float) -> float:
	var total := 0.0
	var weights := PackedFloat64Array()
	for mode in modes:
		var projection: float = mode.axis.dot(impulse)
		var weight: float = projection * projection / mode.modal_mass
		weights.append(weight)
		total += weight
	if total <= 0.0:
		return loss_j
	var budget := loss_j * coupling
	for i in range(modes.size()):
		var mode: Dictionary = modes[i]
		if mode.energy_j == 0.0 and weights[i] > 0.0:
			mode.phase = PI if mode.axis.dot(impulse) < 0.0 else 0.0
		mode.energy_j += budget * weights[i] / total
	return loss_j - budget

static func advance(modes: Array, position: Vector3, epoch: float, local_dt: float, packets: Array) -> Vector2:
	var heat := 0.0
	var radiation := 0.0
	for mode in modes:
		if mode.energy_j <= 0.0:
			continue
		var gamma: float = mode.internal_rate + mode.radiation_rate
		var remaining: float = mode.energy_j * exp(-2.0 * gamma * local_dt)
		var loss: float = mode.energy_j - remaining
		var radiated: float = loss * mode.radiation_rate / gamma if gamma > 0.0 else 0.0
		if radiated > 0.0:
			packets.append({"position": position, "epoch_s": epoch, "local_offset_s": 0.0,
				"frequency_hz": mode.frequency_hz, "duration_s": local_dt, "energy_j": radiated,
				"phase": mode.phase, "envelope_exponent": gamma * local_dt})
		heat += loss - radiated
		radiation += radiated
		mode.energy_j = remaining
		mode.phase = fposmod(mode.phase + TAU * mode.frequency_hz * local_dt, TAU)
	return Vector2(heat, radiation)
