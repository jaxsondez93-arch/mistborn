extends RefCounted

## Fixed dipole and isotropic, linearly induced target moment. Outside the
## source radius, U = -alpha * |B|² / 2. Inside, freeze the radial dependence
## and fade the interaction to zero: finite-source regularization, not a field solve.
static func force(displacement: Vector3, moment: Vector3, alpha: float, radius: float) -> Vector3:
	var distance := displacement.length()
	if distance == 0.0 or alpha == 0.0:
		return Vector3.ZERO
	var n := displacement / distance
	var axial := moment.dot(n)
	var r := maxf(distance, radius)
	var scale := 1e-14 * alpha / pow(r, 7) * minf(1.0, distance / radius)
	return 3.0 * scale * (axial * moment - (moment.length_squared() + 4.0 * axial * axial) * n)
