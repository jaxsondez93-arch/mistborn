extends Resource
class_name SandboxConfig

@export var max_force_n: float = 4500.0
@export var softening_m: float = 3.0
@export var fade_range_m: float = 24.0
@export var max_range_m: float = 30.0
@export var hover_damping: float = 85.0
@export var target_cone_deg: float = 35.0
@export_range(0.0, 15.0, 0.5) var target_retention_deg: float = 4.0
@export var target_hysteresis: float = 0.15
@export var flare_multiplier: float = 1.75
@export var flare_resistance_scale: float = 0.5
@export var max_reserve: float = 100.0
@export var sight_drain: float = 0.0
@export var burn_drain: float = 8.0
@export var flare_drain_multiplier: float = 3.0
@export var vial_cooldown_s: float = 2.0
@export var walk_speed_m_s: float = 5.0
@export var sprint_speed_m_s: float = 8.0
@export var walk_accel_m_s2: float = 20.0
@export var air_accel_m_s2: float = 8.0
@export var jump_speed_m_s: float = 5.5
@export var jump_cost: float = 12.0
@export var sprint_cost_per_s: float = 8.0
@export var safe_landing_m_s: float = 5.0
@export var fatal_landing_m_s: float = 12.0
@export var stamina_recovery_per_s: float = 20.0
