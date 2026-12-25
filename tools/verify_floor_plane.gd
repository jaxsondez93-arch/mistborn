extends SceneTree

const Trial := preload("res://levels/group_trial.gd")
const TOL_M := 0.000002

func _initialize() -> void:
	call_deferred("_verify")

func _check(collider: CollisionShape3D, angle: float, height: float, x := 0.0) -> bool:
	const FLOOR_Y := 0.125
	for offset in [-0.001, 0.0, 0.001]:
		collider.transform = Transform3D(Basis(Vector3.FORWARD, angle), Vector3(x, FLOOR_Y + height + offset, 0.0))
		var actual := Trial.floor_plane_gap(collider, FLOOR_Y)
		if absf(actual - offset) > TOL_M:
			push_error("Floor-plane gap %.9f m; expected %.9f m at angle %.4f rad" % [actual, offset, angle])
			return false
	return true

func _verify() -> void:
	var collider := CollisionShape3D.new()
	root.add_child(collider)
	var coin := CylinderShape3D.new()
	coin.radius = 0.16
	coin.height = 0.05
	collider.shape = coin
	# Independent projection: h upright, (r+h)/sqrt(2) tilted, r edge-down.
	var passes := _check(collider, 0.0, 0.025) and _check(collider, PI / 4.0, 0.1308147545) \
		and _check(collider, PI / 2.0, 0.16, 11.5)
	var box := BoxShape3D.new()
	box.size = Vector3(0.6, 0.4, 0.8)
	collider.shape = box
	# Different extents catch swapping axes or assuming a cube.
	passes = _check(collider, 0.0, 0.2) and _check(collider, PI / 4.0, 0.3535533906) \
		and _check(collider, PI / 2.0, 0.3) and passes
	if passes:
		print("Rotated cylinder and box floor-plane geometry PASS (2 um tolerance)")
	quit(0 if passes else 1)
