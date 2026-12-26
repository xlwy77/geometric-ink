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
@export_storage var template_kinds: Array[int] = []
@export_storage var template_via: Array[int] = []
@export_storage var template_edges: Array[Vector2i] = []


func example(size: Vector2i) -> Array[BoardStroke]:
	var lines: Array[BoardStroke] = []
	for i in template_edges.size():
		var edge := template_edges[i]
		lines.append(BoardStroke.new(i + 1, template_points[edge.x], template_points[edge.y],
				0, 0, template_kinds[i] as BoardStroke.Kind, template_points[template_via[i]]))
	if lines.is_empty():
		return lines
	var box := lines[0].bounds()
	for line in lines:
		box = box.merge(line.bounds())
	var shift := Vector2i((Vector2(size - Vector2i.ONE) * 0.5 - box.get_center()).round())
	for line in lines:
		line.a += shift
		line.b += shift
		line.via += shift
	return lines
