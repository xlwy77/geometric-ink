class_name WorkshopPatternRule
extends Resource

@export_storage var id: StringName
@export_storage var shape_id: StringName
@export_storage var variant_id: StringName
@export_storage var blueprint_id: StringName
@export_storage var priority: int
@export_storage var geometry_rule_id: StringName
@export_storage var form: int
@export_storage var template_grid_size: Vector2i
@export_storage var template_points: Array[Vector2i] = []
@export_storage var template_edges: Array[Vector2i] = []
