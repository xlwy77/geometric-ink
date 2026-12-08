class_name WorkshopAttackPreview
extends Control

var attack: WorkshopAttack
var _previous: WorkshopAttack


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func show_attack(resolved: WorkshopAttack, previous: WorkshopAttack) -> void:
	attack = resolved
	_previous = previous
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#f3efdf"))
	draw_rect(Rect2(Vector2.ZERO, size), Color("#c8bfa7"), false, 1.0)
	if attack == null or size.x <= 54.0 or size.y <= 36.0:
		return
	var bounds: Rect2 = _bounds(attack)
	if _previous != null:
		bounds = bounds.merge(_bounds(_previous))
	var scale_factor: float = minf((size.x - 54.0) / bounds.size.x, (size.y - 36.0) / bounds.size.y)
	var origin: Vector2 = size * 0.5 - bounds.get_center() * scale_factor
	var radius: float = attack.reach * scale_factor
	var color: Color = attack.color
	InkArt.dashed(self, Vector2(14.0, origin.y), Vector2(size.x - 14.0, origin.y), Color("#bdb397"), 1.0, 5.0, 5.0)
	for i: int in attack.beats.size():
		var beat: WorkshopAttack.Beat = attack.beats[i]
		var from: Vector2 = origin + beat.origin * scale_factor
		if attack.mode == WorkshopSliceConfig.Mode.BOOMERANG:
			_flight_path(origin, scale_factor)
		elif not attack.rays.is_empty():
			for ray: Vector2 in attack.rays:
				var end: Vector2 = from + ray * radius
				InkArt.stroke(self, from, end, color, 2.5)
				InkArt.stroke(self, end, end - ray.rotated(0.52) * 8.0, color, 2.0)
				InkArt.stroke(self, end, end - ray.rotated(-0.52) * 8.0, color, 2.0)
			draw_circle(from, 3.2, color, true, -1.0, true)
		elif beat.half_angle >= PI:
			draw_circle(from, radius, Color(color, 0.17), true, -1.0, true)
			draw_circle(from, radius, color, false, 2.0, true)
			draw_circle(from, 3.2, color, true, -1.0, true)
		else:
			_sector(from, radius, beat.offset, beat.half_angle, color if i == 0 else Color(color, 0.58))
			if attack.mode == WorkshopSliceConfig.Mode.SWEEP:
				for k: int in 3:
					var pose: Transform2D = attack.reference_pose(beat.at + attack.sweep_time * (k * 0.5))
					for j: int in attack.widths.size():
						InkArt.stroke(self, origin + (pose * attack.endpoints[j * 2]) * scale_factor,
							origin + (pose * attack.endpoints[j * 2 + 1]) * scale_factor, Color(color, 0.54), 1.7)
			if attack.beats.size() > 1:
				var mark: Vector2 = from + Vector2.from_angle(beat.offset) * radius * 0.70
				draw_string(InkType.font(), mark - Vector2(5.0, -5.0), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 10.0, 14, color)
	draw_circle(origin, 6.0, InkArt.PAPER, true, -1.0, true)
	draw_circle(origin, 6.0, InkArt.INK, false, 1.4, true)


func _bounds(resolved: WorkshopAttack) -> Rect2:
	var bounds: Rect2 = Rect2(-20.0, -20.0, 40.0, 40.0)
	if resolved.mode == WorkshopSliceConfig.Mode.BOOMERANG:
		for i: int in 33:
			var point: Vector2 = resolved.flight_point(i / 32.0)
			var rim: Vector2 = Vector2.ONE * resolved.flight_radius
			bounds = bounds.expand(point + rim).expand(point - rim)
		return bounds
	for beat: WorkshopAttack.Beat in resolved.beats:
		bounds = bounds.expand(beat.origin)
		if not resolved.rays.is_empty():
			for ray: Vector2 in resolved.rays:
				bounds = bounds.expand(beat.origin + ray * resolved.reach)
		else:
			for i: int in 65:
				var angle: float = lerpf(beat.offset - beat.half_angle, beat.offset + beat.half_angle, float(i) / 64.0)
				bounds = bounds.expand(beat.origin + Vector2.from_angle(angle) * resolved.reach)
	return bounds


func _flight_path(origin: Vector2, factor: float) -> void:
	var points: PackedVector2Array = []
	for i: int in 25:
		points.append(origin + attack.flight_point(i / 24.0) * factor)
	InkArt.path(self, points, Color(attack.color, 0.16), attack.flight_radius * 2.0 * factor)
	InkArt.path(self, points, attack.color, 2.0)
	InkArt.dashed(self, points[-1], points[0], Color(attack.color, 0.65), 2.0, 6.0, 4.0)
	for direction: int in [-1, 1]:
		var tip: Vector2 = points[12] if direction == 1 else points[0].lerp(points[-1], 0.40)
		for side: int in [-1, 1]:
			InkArt.stroke(self, tip, tip + Vector2(-direction * 8.0, side * 4.0), attack.color, 1.5)
	for point: Vector2 in [points[0], points[-1]]:
		draw_circle(point, 3.2, attack.color, true, -1.0, true)


func _sector(origin: Vector2, radius: float, axis: float, half: float, color: Color) -> void:
	var points: PackedVector2Array = [origin]
	for i: int in 33:
		points.append(origin + Vector2.from_angle(lerpf(axis - half, axis + half, float(i) / 32.0)) * radius)
	draw_colored_polygon(points, Color(color, 0.15 * color.a))
	InkArt.path(self, points, color, 1.6, true)
