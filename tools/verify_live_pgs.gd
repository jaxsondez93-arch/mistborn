extends SceneTree

const Room := preload("res://levels/fixed_anchor.tscn")
const Trial := preload("res://levels/group_trial.gd")
const DT := 1.0 / 120.0

func _initialize() -> void:
	call_deferred("_verify")

func _verify() -> void:
	var room := Room.instantiate()
	room.set_script(null)
	root.add_child(room)
	var player := room.get_node("Player") as RigidBody3D
	var trial := Trial.new()
	var floor_body := room.get_node("GroupFloor") as StaticBody3D
	trial.activate(room, room.get_node("LooseCoin"), room.get_node("Block"), 2, false)
	trial.reset_cycle(player, 0)
	trial.live_pgs = true
	await physics_frame
	var target := trial.bodies[0]
	trial.tick(player, floor_body, 0, 0.0, 9.81, 8.0, 1.0, DT, true, false, target)
	var entries: Array = trial.reading.energy_impulse_ledger.allomantic_impulses_ns
	if entries.size() != 1 or entries[0].target != target.name or entries[0].target_ns.length() > DT + 1e-7 \
			or not (entries[0].target_ns + entries[0].player_ns).is_zero_approx() \
			or entries[0].target_angular_impulse_about_center_nms.is_zero_approx():
		push_error("Live PGS Push did not produce a capped off-centre paired impulse")
		quit(1)
		return
	var push: Vector3 = entries[0].target_ns
	await physics_frame
	await physics_frame
	if target.angular_velocity.is_zero_approx():
		push_error("Live target did not rotate after the PGS impulse")
		quit(1)
		return
	trial.tick(player, floor_body, 3, 3 * DT, 9.81, 8.0, 1.0, DT, true, true, target)
	entries = trial.reading.energy_impulse_ledger.allomantic_impulses_ns
	var ledger: Dictionary = trial.reading.energy_impulse_ledger
	if entries.size() != 1 or entries[0].target_ns.dot(push) >= 0.0 \
			or not is_finite(ledger.observed_room_balance.energy_residual_j) \
			or ledger.closure_verified:
		push_error("Live Ironpull or independently sampled room ledger regression")
		quit(1)
		return
	print("Live PGS cap, target selection, paired impulse, observed rotation, and Pull sign PASS")
	quit()
