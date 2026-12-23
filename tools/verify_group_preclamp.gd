extends SceneTree

const Room := preload("res://levels/fixed_anchor.tscn")
const Group := preload("res://levels/group_trial.gd")
const DT := 1.0 / 120.0
# Absolute tolerance in N·s: Godot stores velocity and force vectors as float32.
# At 8 m/s half an input ulp can amplify through the near-limit scale ratio.
const TAU := 0.000002


func _initialize() -> void:
	call_deferred("_verify")


func _verify() -> void:
	var scene := Room.instantiate()
	# Build from the production body templates without starting the room controller.
	scene.set_script(null)
	root.add_child(scene)
	var player := scene.get_node("Player") as RigidBody3D
	var coin := scene.get_node("LooseCoin") as RigidBody3D
	var block := scene.get_node("Block") as RigidBody3D
	var floor_body := StaticBody3D.new()
	scene.add_child(floor_body)
	var trial := Group.new()
	trial.activate(scene, coin, block, 2, false)
	player.position = Vector3.UP
	player.linear_velocity = Vector3.ZERO
	var identities := trial.bodies.duplicate()
	identities[0].position = Vector3(0.25, 1.0, 0.0)
	identities[1].position = Vector3(0.50, 1.0, 0.0)
	var nominal_mass := 70.0 * 0.005 / 70.005
	var args := OS.get_cmdline_user_args()
	var rounded := "--rounded" in args
	var seven := "--seven" in args or rounded
	var crossing := (2.0 * nominal_mass / 2.5) / (3.0 + sqrt(9.0 - 4.0 * nominal_mass / 2.5))
	var gaps := [0.0, 1e-6, 1e-4, nominal_mass * 8.0 / 70.0, 0.0006173, crossing, 2.0] if seven else [0.001, 0.0]
	var player_mass := player.mass if rounded else 70.0
	var coin_mass: float = identities[0].mass if rounded else 0.005
	var reduced_mass := 1.0 / (1.0 / player_mass + 1.0 / coin_mass)
	var second := reduced_mass * 8.0
	var max_error := 0.0
	var passed := true
	for gap: float in gaps:
		var speed := 8.0 - gap
		identities[0].linear_velocity = Vector3.RIGHT * speed
		identities[1].linear_velocity = Vector3.ZERO
		# Keep the abscissae fixed. In rounded mode, feed the binary64
		# oracle the stored engine inputs, not the nominal decimal inputs.
		var stored_gap := 8.0 - float(identities[0].linear_velocity.x)
		var ref_gap := stored_gap if rounded else gap
		var z := ref_gap / 2.0
		var first := minf(10.0 * z * z * (3.0 - 2.0 * z), reduced_mass * ref_gap)
		var c1 := first / reduced_mass + second / player_mass
		var c2 := 8.0 + first / player_mass
		var scale := minf(8.0 / c2, ref_gap / c1) if ref_gap > 0.0 else 1.0
		var expected := [first * scale, second * scale]
		var forward: Array[Vector3] = []
		for reversed in [false, true]:
			trial.bodies.assign(identities)
			if reversed:
				trial.bodies.reverse()
			trial.tick(player, floor_body, 0, 0.0, 0.0, 8.0, 1200.0, DT, true)
			var actual: Array[Vector3] = []
			for identity in identities:
				actual.append(-trial._forces[trial.bodies.find(identity)] * DT)
			var parity := true
			var order_ok := true
			var row_error := 0.0
			for i in range(2):
				for axis in range(3):
					var ref: float = expected[i] if axis == 0 else 0.0
					var observed := actual[i][axis]
					var other := forward[i][axis] if reversed else observed
					if not (is_finite(ref) and is_finite(observed) and is_finite(other)):
						parity = false
						order_ok = false
						continue
					var tolerance := maxf(1e-15, 1e-6 * absf(ref)) if seven else TAU
					var error := absf(observed - ref)
					row_error = maxf(row_error, error)
					parity = parity and (error <= tolerance if seven else error < tolerance)
					order_ok = order_ok and absf(observed - other) <= tolerance
			if not reversed:
				forward.assign(actual)
			max_error = maxf(max_error, row_error)
			passed = passed and parity and order_ok
			print("gap=%s stored_gap=%s reverse=%s parity=%s order=%s max_error=%s N s" % [
				str(gap), str(stored_gap), reversed, parity, order_ok, str(row_error)])
	print("Group parity max component error %s N s" % str(max_error))
	quit(0 if passed else 1)
