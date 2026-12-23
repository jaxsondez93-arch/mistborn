extends RefCounted

const Push := preload("res://allomancy/push.gd")
const DURATION := 0.75
const PLAYER_START := Vector3(-1.1, 1.0, 0.0)
const BLOCK_START := Vector3(-0.2, 0.35, 0.0)

var player_distance := 0.0
var block_distance := 0.0
var raw_force := 0.0
var applied_force := 0.0
var on_floor := false

var _min_height := INF
var _peak_force := 0.0
var _initial_raw := 0.0
var _initial_force := 0.0
var _initial_x := 0.0
var _initial_vx := 0.0
var _axial_impulse := 0.0
var _floor_samples := 0
var _samples := 0


func reset() -> void:
	_min_height = INF
	_peak_force = 0.0
	_initial_raw = 0.0
	_initial_force = 0.0
	_axial_impulse = 0.0
	_floor_samples = 0
	_samples = 0


func tick(player: RigidBody3D, block: RigidBody3D, floor_body: StaticBody3D, gravity: float,
		limit: float, cap: float, dt: float, apply: bool) -> void:
	player_distance = PLAYER_START.x - player.position.x
	block_distance = block.position.x - BLOCK_START.x
	_min_height = minf(_min_height, block.position.y)
	on_floor = block.position.y <= BLOCK_START.y + 0.02 and block.get_contact_count() > 0 \
		and floor_body in block.get_colliding_bodies()
	_floor_samples += int(on_floor)
	var raw := Push.on_player(block.position - player.position, block.mass)
	raw_force = raw.length()
	var force := Vector3.ZERO
	applied_force = 0.0
	if apply and raw_force > 0.0:
		var dir := raw / raw_force
		var along := (player.linear_velocity - block.linear_velocity).dot(dir)
		var supported := on_floor and dir.y > 0.0 and block.linear_velocity.y < 0.01
		# The player moves on the x rail. The floor can react to the block's
		# downward load, but its tangential inverse mass remains in the budget.
		var block_projection := maxf(0.0, 1.0 - dir.y * dir.y) if supported else 1.0
		var inverse_mass := dir.x * dir.x / player.mass + block_projection / block.mass
		var gravity_drift := 0.0 if supported else gravity * dir.y * dt
		applied_force = minf(minf(raw_force, cap) * Push.fade(along, limit),
			Push.force_budget(along, limit, gravity_drift, inverse_mass, dt))
		force = dir * applied_force
	if _samples == 0:
		_initial_raw = raw_force
		_initial_force = applied_force
		_initial_x = block.position.x
		_initial_vx = player.linear_velocity.x
	_samples += 1
	if not apply:
		return
	_peak_force = maxf(_peak_force, applied_force)
	_axial_impulse += force.x * dt
	player.apply_central_force(force)
	block.apply_central_force(-force)


func results(player: RigidBody3D, block: RigidBody3D, cap: float) -> Dictionary:
	var momentum_error := player.mass * (player.linear_velocity.x - _initial_vx) - _axial_impulse
	var block_travel := block.position.x - _initial_x
	var passes := _min_height >= BLOCK_START.y - 0.02 and on_floor and player_distance > 0.0 \
		and absf(momentum_error) < 0.002 and _peak_force > 0.0 and _peak_force <= cap + 0.002
	return {
		"pass": passes, "force_cap_n": cap, "block_mass_kg": block.mass, "initial_raw_n": _initial_raw,
		"initial_applied_n": _initial_force, "peak_applied_n": _peak_force,
		"player_travel_m": player_distance, "player_recoil_m_s": -player.linear_velocity.x,
		"block_travel_m": block_travel, "block_speed_m_s": block.linear_velocity.x,
		"floor_fraction": float(_floor_samples) / _samples, "minimum_block_height_m": _min_height,
		"player_impulse_residual_ns": momentum_error,
	}
