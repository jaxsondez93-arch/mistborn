extends Node3D

const WALK_RATE := 8.0
const LEG_SWING := 0.48

var _legs: Array[MeshInstance3D] = []
var _walk_phase := 0.0
var _body_height := 0.0


func _ready() -> void:
	var skin := _material(Color(0.25, 0.68, 0.76))
	var dark := _material(Color(0.12, 0.18, 0.22))
	var accent := _material(Color(0.92, 0.57, 0.26))

	# Body proportions are measured from a contact sphere centered at the origin,
	# with its bottom at y = -0.25.
	_part(_box(Vector3(0.0, 0.15, 0.0), Vector3(0.34, 0.48, 0.19)), skin)
	_part(_sphere(Vector3(0.0, 0.50, 0.0), Vector3(0.19, 0.21, 0.18)), skin)
	_part(_sphere(Vector3(0.0, 0.80, 0.0), Vector3(0.16, 0.17, 0.16)), skin)
	_part(_box(Vector3(0.0, 0.36, 0.0), Vector3(0.37, 0.12, 0.22)), accent)

	for side in [-1.0, 1.0]:
		_part(_box(Vector3(side * 0.24, 0.17, 0.0), Vector3(0.12, 0.36, 0.13)), skin)
		_part(_sphere(Vector3(side * 0.24, -0.045, 0.0), Vector3(0.075, 0.075, 0.075)), dark)
		var leg := _box(Vector3(side * 0.095, -0.085, 0.0), Vector3(0.13, 0.30, 0.14))
		_part(leg, dark)
		_legs.append(leg)
		_part(_box(Vector3(side * 0.095, -0.215, -0.045), Vector3(0.15, 0.07, 0.23)), skin)

	# Eyes sit on the forward (-Z) face, making the neutral facing explicit.
	for side in [-1.0, 1.0]:
		_part(_sphere(Vector3(side * 0.062, 0.82, -0.145), Vector3(0.025, 0.025, 0.016)), dark)


func animate(delta: float, move: Vector3, grounded: bool) -> void:
	var horizontal := Vector3(move.x, 0.0, move.z)
	if horizontal.length_squared() > 0.000001:
		rotation.y = atan2(-horizontal.x, -horizontal.z)
		if grounded:
			_walk_phase += delta * WALK_RATE * minf(horizontal.length(), 1.0)
	else:
		_walk_phase = 0.0

	for index in _legs.size():
		var angle := sin(_walk_phase + (PI if index == 1 else 0.0)) * LEG_SWING if grounded and horizontal.length_squared() > 0.000001 else 0.0
		_legs[index].rotation.x = angle


func _material(color: Color) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_color = color
	result.roughness = 0.82
	return result


func _part(mesh: MeshInstance3D, material: Material) -> void:
	mesh.material_override = material
	add_child(mesh)


func _box(position: Vector3, dimensions: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	instance.mesh = mesh
	instance.position = position
	return instance


func _sphere(position: Vector3, dimensions: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 4
	instance.mesh = mesh
	instance.scale = dimensions
	instance.position = position
	return instance
