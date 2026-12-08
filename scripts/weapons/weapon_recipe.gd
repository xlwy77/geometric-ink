class_name WeaponRecipe
extends Resource

enum Kind { STICK, RIFLE, SHIELD, RUNE }

@export var id: StringName = &""
@export var title: String = ""
@export_multiline var summary: String = ""
@export var kind: Kind = Kind.STICK
@export_range(1, 16) var required_strokes: int = 1
@export var closed_topology: bool = false
@export var tier: int = 1
@export var slot_weight: int = 1
@export var color: Color = InkArt.INK
@export_storage var name_key: String
@export_storage var description_key: String
@export_storage var tags: Array[StringName] = []
@export_storage var upgrade_profile_id: StringName
@export_storage var visual_profile_id: StringName
@export_storage var evolution_from_ids: Array[StringName] = []
@export_storage var target_policy_id: StringName
@export_storage var damage_kind: StringName
@export_storage var topology_points: PackedVector2Array
@export_storage var topology_strokes: Array[TopologyStroke] = []
@export_storage var topology_parts: Array[TopologyPart] = []
@export var damage: float
@export var cooldown: float
@export var reach: float
@export var knockback: float
@export var sweep_half_angle: float
@export var sweep_max_hits: int
@export var projectile_speed: float = 0.0
@export var penetration: int = 1
@export_storage var spread_deg: float
@export_storage var projectiles_per_fire: int
@export var orbit_radius: float = 0.0
@export var orbit_speed: float = 0.0
@export var intercepts_projectiles: bool = true
@export var field_duration: float = 0.0
@export var tick_interval: float = 0.0
@export var slow_duration: float = 0.0
@export_storage var slow_factor: float
@export var component_ids: Array[StringName] = []
## Optional normalised edges for a composite sketch, in start/end pairs.
@export var composition_edges: PackedVector2Array = PackedVector2Array()

class TopologyStroke extends Resource:
	@export_storage var kind: StringName
	@export_storage var from_index: int
	@export_storage var to_index: int
	@export_storage var center_index: int = -1
	@export_storage var sweep_deg: float


class TopologyPart extends Resource:
	@export_storage var shape_id: StringName
	@export_storage var offset: Vector2
	@export_storage var rotation_deg: float
	@export_storage var scale: float


func matches_components(ids: Array[StringName]) -> bool:
	if component_ids.is_empty() or component_ids.size() != ids.size():
		return false
	var expected: Array[StringName] = component_ids.duplicate()
	for item: StringName in ids:
		if not expected.has(item):
			return false
		expected.erase(item)
	return expected.is_empty()


func preview(next_strokes: int = -1) -> PackedVector2Array:
	var count: int = required_strokes if next_strokes < 0 else next_strokes
	return composition_edges.slice(0, mini(count * 2, composition_edges.size() - composition_edges.size() % 2))
