class_name EnemyArchetype
extends Resource

const MVP_IDS: Array[StringName] = [&"enemy.dot", &"enemy.sniper", &"enemy.bulwark"]

@export var id: StringName
@export var population_class: StringName
@export var behavior_id: StringName
@export_storage var name_key: String
@export_storage var description_key: String
@export_storage var tags: Array[StringName] = []
@export_storage var target_policy_id: StringName
@export_storage var visual_profile_id: StringName
@export_storage var placement_profile_id: StringName
@export_storage var drop_table_id: StringName
@export_storage var threat_cost: int
@export_storage var cap_per_arena: int
@export var has_mvp_parameters: bool
@export var hp: float
@export var move_speed_px_s: float
@export var contact_damage: float
@export var body_radius_px: float
@export var hurt_radius_px: float
@export var knockback_received_scale: float
@export_storage var damage_multipliers: Dictionary[StringName, float] = {}
@export_storage var guard_affects: Array[StringName] = []
@export var guard_dot: float
@export var guard_multiplier: float = 1.0
@export var hp_per_wave: float
@export var speed_per_wave: float
@export var speed_variation: float
@export var damage_per_wave: float
@export var contact_radius_px: float
@export var contact_knockback_px_s: float
@export var arena_margin_px: float
@export var rare_chance: float
@export var plain_value: int
@export var rare_value: int
@export var turn_rate_rad_s: float
@export var near_px: float
@export var far_px: float
@export var creep_from_px: float
@export var creep_speed_factor: float
@export var windup_s: float
@export var recover_s: float
@export var initial_aim_delay_s: float
@export var aim_delay_variation_s: float
@export var repeat_aim_delay_s: float
@export var shot_speed_px_s: float
@export var shot_range_px: float
@export var shot_bonus_damage: float
@export var shot_knockback_px_s: float
