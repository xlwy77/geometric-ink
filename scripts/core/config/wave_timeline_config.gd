class_name WaveTimelineConfig
extends Resource

@export_storage var id: StringName
@export_storage var arena_id: StringName
@export_storage var difficulty_profile_id: StringName
@export_storage var budget_profile_id: StringName
@export_storage var waves: Array[Wave] = []
@export_storage var normal_duration_s: float


class Wave extends Resource:
	@export_storage var index: int
	@export_storage var kind: StringName
	@export_storage var duration_s: float
	@export_storage var spawn_profile_id: StringName
	@export_storage var weight_gates: Array[WeightGate] = []
	@export_storage var events: Array[WaveEvent] = []
	@export_storage var black_ink: int
	@export_storage var color_ink: int
	@export_storage var ink_ticket_grant_id: StringName
	@export_storage var boss_enemy_id: StringName
	@export_storage var boss_phase_profile_id: StringName
	@export_storage var min_target_duration_s: float
	@export_storage var max_target_duration_s: float


class WeightGate extends Resource:
	@export_storage var enemy_id: StringName
	@export_storage var disabled: bool
	@export_storage var available_from_s: float


class WaveEvent extends Resource:
	@export_storage var id: StringName
	@export_storage var at_s: float
	@export_storage var kind: StringName
	@export_storage var enemy_id: StringName
	@export_storage var count: int
	@export_storage var telegraph_s: float
	@export_storage var reward_profile_id: StringName
	@export_storage var rule_profile_id: StringName
	@export_storage var duration_s: float
	@export_storage var placement_profile_id: StringName
	@export_storage var black_ink: int
	@export_storage var color_ink: int
	@export_storage var flush_pending: bool
