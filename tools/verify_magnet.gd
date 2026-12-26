extends SceneTree
const Room := preload("res://levels/fixed_anchor.tscn")
const Trial := preload("res://levels/group_trial.gd")
const Magnet := preload("res://allomancy/permanent_magnet.gd")
const DT := 1.0 / 120.0

func _initialize() -> void:
	call_deferred("verify")

func verify() -> void:
	# Analytic axial field: B = 2e-7*m/r^3, F = -3*alpha*B²/r.
	var f := Magnet.force(Vector3.RIGHT * 0.5, Vector3.RIGHT * 50.0, 40000.0, 0.30)
	if absf(f.x + 0.001536) > 1e-8 or not Magnet.force(Vector3.RIGHT, Vector3.RIGHT, 0.0, 0.30).is_zero_approx() \
			or not Magnet.force(Vector3.ZERO, Vector3.RIGHT, 1.0, 0.30).is_zero_approx():
		quit(1)
		return
	for pulling in [false, true]:
		var off := await sample(false, pulling)
		var on := await sample(true, pulling)
		var delta: Vector3 = on.velocity - off.velocity
		if off.magic.dot(on.magic) <= 0.0 or (off.magic - on.magic).length() > 1e-6 \
				or off.has_magnet or not on.has_magnet or (delta - on.magnetic_dv).length() > 0.001 \
				or (on.other_velocity - off.other_velocity).length() > 0.001 \
				or (delta.dot(on.magic) < 0.0) != pulling:
			push_error("Magnet did not change the steel trajectory independently of the magic kick: %s %s" % [off, on])
			quit(1)
			return
		print("%s steel velocity, magnet off %s, on %s, delta %s m/s" % ["Pull" if pulling else "Push", off.velocity, on.velocity, delta])
	quit()

func sample(enabled: bool, pulling: bool) -> Dictionary:
	var room := Room.instantiate()
	room.set_script(null)
	root.add_child(room)
	var player := room.get_node("Player") as RigidBody3D
	var trial := Trial.new()
	trial.activate(room, room.get_node("LooseCoin"), room.get_node("Block"), 2, false)
	trial.reset_cycle(player, 0)
	trial.live_pgs = true
	trial.magnet_enabled = enabled
	player.gravity_scale = 0.0
	for body in trial.bodies:
		body.gravity_scale = 0.0
	await physics_frame
	var target := trial.bodies[1]
	trial.tick(player, room.get_node("GroupFloor"), 0, 0.0, 0.0, 8.0, 1.0, DT, true, pulling, target)
	var ledger: Dictionary = trial.reading.energy_impulse_ledger
	var magic: Vector3 = ledger.allomantic_impulses_ns[0].target_ns
	await physics_frame
	var result := {"velocity": target.linear_velocity, "other_velocity": trial.bodies[0].linear_velocity,
		"magic": magic, "has_magnet": ledger.has("magnet_transfer"),
		"magnetic_dv": ledger.magnet_transfer.impulse_ns / target.mass if enabled else Vector3.ZERO}
	room.queue_free()
	await process_frame
	return result
