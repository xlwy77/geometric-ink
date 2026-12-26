class_name WorkshopSliceConfig
extends Resource

enum Mode { SWEEP, SPLIT_SWEEP, PROJECTILES, HAMMER, BOOMERANG, PULSE, DRIFT, THRUST, CANE, LOB, CANOPY, CLEAVE, POLYGON, TRACE }
enum Action { SWING, CROSS, WHIP, TIP_CAST, WIDE_CAST, SLAM, THROW, HAMMER_SLAM, THRUST, OPEN, CHOP, INSCRIBE }

@export_storage var board: BoardRules
@export_storage var starter_from: Vector2i
@export_storage var starter_to: Vector2i
@export_storage var waves: Array[Wave] = []
@export_storage var recovery_s: float
@export_storage var between_wave_heal: float
@export_storage var spawn_variation: float
@export_storage var thick_damage_bonus: float
@export_storage var thick_knockback_bonus: float
@export_storage var whip_step_deg: float
@export_storage var whip_max_steps: int
@export_storage var profiles: Dictionary[int, CombatProfile] = {}


class CombatProfile extends Resource:
	@export_storage var title: String
	@export_storage var summary: String
	@export_storage var color: Color
	@export_storage var mode: Mode
	@export_storage var damage: float
	@export_storage var side_damage: float
	@export_storage var reach: float
	@export_storage var cooldown: float
	@export_storage var knockback: float
	@export_storage var arc_deg: float
	@export_storage var offset_deg: float
	@export_storage var delay_s: float
	@export_storage var speed: float
	@export_storage var penetration: int
	@export_storage var shot_count: int
	@export_storage var spread_deg: float
	@export_storage var base_span: float
	@export_storage var cooldown_per_grid: float
	@export_storage var min_cooldown: float
	@export_storage var max_cooldown: float
	@export_storage var action: Action
	@export_storage var windup: float
	@export_storage var recovery: float
	@export_storage var impact_offset: float
	@export_storage var radius_px_per_sqrt_area: float
	@export_storage var downswing: float
	@export_storage var guard_time: float
	@export_storage var duration: float
	@export_storage var extension_grids: float
	@export_storage var slow_time: float
	@export_storage var sweep_time: float
	@export_storage var return_speed: float
	@export_storage var flight_bend: float


class Spawn extends Resource:
	@export_storage var at_s: float
	@export_storage var enemy_id: StringName
	@export_storage var side: StringName
	@export_storage var lane: float


class Wave extends Resource:
	@export_storage var seconds: float
	@export_storage var clear_ink: int
	@export_storage var hint: String
	@export_storage var spawns: Array[Spawn] = []


func profile(form: GridPatternRecognizer.Form) -> CombatProfile:
	return profiles.get(form)


func half_angle(profile_data: CombatProfile, identified: GridPatternRecognizer.MatchResult) -> float:
	var sweep: float = profile_data.arc_deg
	if identified.form == GridPatternRecognizer.Form.FALLBACK_WHIP:
		sweep += whip_step_deg * mini(identified.turns, whip_max_steps)
	return deg_to_rad(minf(sweep, 360.0) * 0.5)
