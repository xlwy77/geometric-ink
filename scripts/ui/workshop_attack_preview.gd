class_name WorkshopAttackPreview
extends Control

const InkTrace = preload("res://scripts/combat/ink_trace.gd")
const PolygonField = preload("res://scripts/combat/polygon_field.gd")

var attack: WorkshopAttack
var _previous: WorkshopAttack
var _grid_pixels: float
var _reserve: bool
var _fusion: bool


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func show_attack(resolved: WorkshopAttack, previous: WorkshopAttack, grid_pixels: float, reserve := false, fusion := false) -> void:
	attack = resolved
	_previous = previous
	_grid_pixels = grid_pixels
	_reserve = reserve
	_fusion = fusion
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#f3efdf"))
	draw_rect(Rect2(Vector2.ZERO, size), Color("#c8bfa7"), false, 1.0)
	if size.x < 140.0 or size.y < 55.0:
		return
	if attack == null and _previous == null:
		draw_string(InkType.font(), Vector2(0, size.y * 0.5 + 5), "画出第一笔后预览效果", HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, InkArt.MUTED)
		return
	var bounds := _bounds(_previous if _previous != null else attack)
	if _previous != null and attack != null and attack != _previous:
		bounds = bounds.merge(_bounds(attack))
	var width := size.x * 0.5
	var factor := minf((width - 18.0) / bounds.size.x, (size.y - 36.0) / bounds.size.y)
	var origin := Vector2(width * 0.5, (size.y + 22.0) * 0.5) - bounds.get_center() * factor
	draw_line(Vector2(width, 0), Vector2(width, size.y), Color("#c8bfa7"))
	var before := "原素材" if _reserve else "已装备"
	var after := "素材预演" if _reserve else "当前草稿"
	_draw_panel(_previous, origin, factor, 0.0, "固定件" if _fusion else before)
	_draw_panel(attack, origin + Vector2.RIGHT * width, factor, width, "融合后" if _fusion else after)


func _draw_panel(resolved: WorkshopAttack, origin: Vector2, factor: float, left: float, title: String) -> void:
	draw_string(InkType.font(), Vector2(left + 8.0, 17.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, InkArt.MUTED)
	var bar_end := Vector2(left + size.x * 0.5 - 8.0, 13.0)
	var bar_start := bar_end - Vector2.RIGHT * _grid_pixels * factor
	draw_line(bar_start, bar_end, InkArt.MUTED)
	for tip: Vector2 in [bar_start, bar_end]:
		draw_line(tip - Vector2.DOWN * 3.0, tip + Vector2.DOWN * 3.0, InkArt.MUTED)
	draw_string(InkType.font(), bar_start - Vector2(26.0, -4.0), "1格", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, InkArt.MUTED)
	if resolved == null:
		draw_string(InkType.font(), Vector2(left, size.y * 0.55), "空位", HORIZONTAL_ALIGNMENT_CENTER, size.x * 0.5, 14, InkArt.MUTED)
		return
	var color := resolved.color
	for beat: WorkshopAttack.Beat in resolved.beats:
		var from := origin + beat.origin * factor
		var radius := beat.radius * factor
		match resolved.mode:
			WorkshopSliceConfig.Mode.TRACE:
				for i in 11:
					var sample := InkTrace.sample(resolved, i * 0.1, resolved.reach, Vector2.ZERO)
					sample.paint(self, origin, factor, color if i == 5 else Color(color, 0.17))
				_draw_ink(resolved, resolved.endpoints, origin, factor, resolved.reference_pose(beat.at), color)
			WorkshopSliceConfig.Mode.POLYGON:
				var boundary := PackedVector2Array()
				for point in PolygonField.outline(resolved.form, resolved.effect_radius):
					boundary.append(origin + point * factor)
				if boundary.size() > 2:
					if resolved.form == GridPatternRecognizer.Form.OCTAGON:
						draw_colored_polygon(boundary, Color(color, 0.15))
					boundary.append(boundary[0])
				draw_polyline(boundary, color, maxf(1.5, PolygonField.EDGE_RADIUS * 2.0 * factor), true)
				_draw_ink(resolved, resolved.endpoints, origin, factor, resolved.reference_pose(beat.at), color)
			WorkshopSliceConfig.Mode.THRUST, WorkshopSliceConfig.Mode.SWEEP:
				for k in 17:
					var progress := k / 16.0
					var pose := resolved.reference_pose(beat.at + resolved.sweep_time * progress)
					_draw_ink(resolved, resolved.endpoints, origin, factor, pose, color if k == 8 else Color(color, 0.18))
					if resolved.mode == WorkshopSliceConfig.Mode.THRUST and k == 16:
						InkArt.stroke(self, origin + Vector2.RIGHT * WorkshopAttack.GRIP_RADIUS * factor,
							origin + pose.origin * factor, color, 1.8)
			WorkshopSliceConfig.Mode.CLEAVE:
				var start := origin + Vector2.RIGHT * WorkshopAttack.GRIP_RADIUS * factor
				var end := origin + resolved.cleave_end * factor
				InkArt.stroke(self, start, end, Color(color, 0.24), resolved.effect_radius * factor * 2.0)
				InkArt.stroke(self, start, end, color, 1.4)
				_draw_ink(resolved, resolved.endpoints, origin, factor, resolved.reference_pose(beat.at * WorkshopAttack.CHOP_LIFT), Color(color, 0.35))
				_draw_ink(resolved, resolved.endpoints, origin, factor, resolved.reference_pose(beat.at), color)
			WorkshopSliceConfig.Mode.CANE:
				var end := origin + Vector2.RIGHT * radius
				InkArt.dashed(self, origin, end, color, 1.2, 4.0, 3.0)
				_sector(end, resolved.effect_radius * factor, 0.0, PI, color)
				draw_circle(end, resolved.effect_radius * factor * 0.55, color, false, 1.2, true)
				_draw_ink(resolved, resolved.endpoints, origin, factor, resolved.reference_pose(beat.at), color)
			WorkshopSliceConfig.Mode.PULSE, WorkshopSliceConfig.Mode.CANOPY, WorkshopSliceConfig.Mode.SPLIT_SWEEP:
				_sector(from, radius, beat.offset, beat.half_angle, Color(color, 0.64))
				_draw_ink(resolved, resolved.endpoints, origin, factor, resolved.reference_pose(beat.at), color)
				if resolved.mode == WorkshopSliceConfig.Mode.CANOPY:
					var face := resolved.reference_pose(beat.at) * resolved.canopy
					draw_colored_polygon(Transform2D(0.0, origin).scaled_local(Vector2.ONE * factor) * face, Color(color, 0.35))
					continue
				var mark := from + Vector2.from_angle(beat.offset) * radius * 0.72
				draw_string(InkType.font(), mark, str(resolved.beats.find(beat) + 1), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, color)
			WorkshopSliceConfig.Mode.PROJECTILES:
				for ray in resolved.rays:
					var launch := from + ray * resolved.star_radius * factor
					var end := launch + ray * radius
					InkArt.stroke(self, launch, end, Color(color, 0.58), 1.2)
					InkArt.stroke(self, end, end - ray.rotated(0.52) * 5.0, color, 1.2)
					InkArt.stroke(self, end, end - ray.rotated(-0.52) * 5.0, color, 1.2)
				var deployed := resolved.form == GridPatternRecognizer.Form.INKHOUSE
				_draw_ink(resolved, resolved.endpoints, origin, factor,
						Transform2D.IDENTITY if deployed else resolved.reference_pose(beat.at), color)
			WorkshopSliceConfig.Mode.HAMMER:
				draw_circle(from, radius, Color(color, 0.13), true, -1.0, true)
				draw_circle(from, radius, Color(color, 0.75), false, 1.3, true)
				if resolved.action == WorkshopSliceConfig.Action.HAMMER_SLAM:
					_draw_ink(resolved, resolved.endpoints, origin, factor, resolved.reference_pose(resolved.hammer_raised_at), Color(color, 0.25))
				_draw_ink(resolved, resolved.endpoints, origin, factor, resolved.reference_pose(beat.at), color)
				draw_circle(from, 2.2, color, true, -1.0, true)
			WorkshopSliceConfig.Mode.BOOMERANG:
				_flight_path(resolved, origin, factor)
				if resolved.effect_radius > 0.0:
					draw_circle(origin + resolved.flight_point(1.0) * factor, resolved.effect_radius * factor, color, false, 1.5, true)
			WorkshopSliceConfig.Mode.DRIFT, WorkshopSliceConfig.Mode.LOB:
				var end := from + Vector2.RIGHT * radius
				InkArt.dashed(self, from, end, color, 1.4, 4.0, 3.0)
				for t in ([0.0, 0.5, 1.0] if resolved.mode == WorkshopSliceConfig.Mode.DRIFT else [1.0]):
					var center := from.lerp(end, t)
					draw_circle(center, resolved.effect_radius * factor, Color(color, 0.12))
					draw_circle(center, resolved.effect_radius * factor, color, false, 1.3, true)
				_draw_ink(resolved, resolved.endpoints, origin, factor, resolved.reference_pose(beat.at), color)
	var marker := maxf(2.0, 6.0 * factor)
	draw_circle(origin, marker, InkArt.PAPER, true, -1.0, true)
	draw_circle(origin, marker, InkArt.INK, false, 1.2, true)


func _bounds(resolved: WorkshopAttack) -> Rect2:
	var bounds := Rect2(-20.0, -20.0, 40.0, 40.0)
	for beat: WorkshopAttack.Beat in resolved.beats:
		var pose := Transform2D.IDENTITY if resolved.form == GridPatternRecognizer.Form.INKHOUSE else resolved.reference_pose(beat.at)
		for point in resolved.endpoints:
			bounds = bounds.expand(pose * point)
		if resolved.action == WorkshopSliceConfig.Action.HAMMER_SLAM:
			var raised := resolved.reference_pose(resolved.hammer_raised_at)
			for point in resolved.endpoints:
				bounds = bounds.expand(raised * point)
		match resolved.mode:
			WorkshopSliceConfig.Mode.TRACE:
				for i in 11:
					var sample := InkTrace.sample(resolved, i * 0.1, resolved.reach, Vector2.ZERO)
					for j in sample.segments.size():
						var rim := Vector2.ONE * sample.radii[j >> 1]
						var point := sample.segments[j]
						bounds = bounds.expand(point - rim).expand(point + rim)
			WorkshopSliceConfig.Mode.POLYGON:
				for point in PolygonField.outline(resolved.form, resolved.effect_radius):
					bounds = bounds.expand(point)
			WorkshopSliceConfig.Mode.BOOMERANG:
				for i in 33:
					var center := resolved.flight_point(i / 32.0)
					var rim := Vector2.ONE * maxf(resolved.flight_radius, resolved.effect_radius)
					bounds = bounds.expand(center + rim).expand(center - rim)
			WorkshopSliceConfig.Mode.PROJECTILES:
				for ray in resolved.rays:
					bounds = bounds.expand(beat.origin + ray * (resolved.reach + resolved.star_radius))
			WorkshopSliceConfig.Mode.THRUST, WorkshopSliceConfig.Mode.SWEEP:
				for k in 17:
					var swept := resolved.reference_pose(beat.at + resolved.sweep_time * k / 16.0)
					for point in resolved.endpoints:
						bounds = bounds.expand(swept * point)
			WorkshopSliceConfig.Mode.CLEAVE:
				var raised := resolved.reference_pose(beat.at * WorkshopAttack.CHOP_LIFT)
				for point in resolved.endpoints:
					bounds = bounds.expand(raised * point)
				var rim := Vector2.ONE * resolved.effect_radius
				bounds = bounds.expand(resolved.cleave_end + rim).expand(Vector2.RIGHT * WorkshopAttack.GRIP_RADIUS - rim)
			WorkshopSliceConfig.Mode.DRIFT, WorkshopSliceConfig.Mode.LOB, WorkshopSliceConfig.Mode.CANE:
				var outer := Vector2.ONE * resolved.effect_radius
				bounds = bounds.expand(beat.origin - outer).expand(beat.origin + Vector2.RIGHT * resolved.reach + outer)
			_:
				for i in 65:
					var angle := lerpf(beat.offset - beat.half_angle, beat.offset + beat.half_angle, i / 64.0)
					bounds = bounds.expand(beat.origin + Vector2.from_angle(angle) * beat.radius)
	return bounds.grow(4.0)


func _draw_ink(resolved: WorkshopAttack, points: PackedVector2Array, origin: Vector2, factor: float, pose: Transform2D, color: Color) -> void:
	for i in resolved.widths.size():
		InkArt.stroke(self, origin + (pose * points[2 * i]) * factor,
			origin + (pose * points[2 * i + 1]) * factor, color, maxf(1.0, resolved.widths[i] * factor * pose.x.length()))


func _flight_path(resolved: WorkshopAttack, origin: Vector2, factor: float) -> void:
	var points := PackedVector2Array()
	for i in 25:
		points.append(origin + resolved.flight_point(i / 24.0) * factor)
	InkArt.path(self, points, Color(resolved.color, 0.58), 1.2)
	InkArt.dashed(self, points[-1], points[0], Color(resolved.color, 0.52), 1.0, 4.0, 4.0)
	for progress: float in [0.0, 0.5, 1.0]:
		var color := resolved.color if progress == 0.0 else Color(resolved.color, 0.55)
		_draw_ink(resolved, resolved.flight_ink, origin, factor, resolved.flight_pose(progress), color)


func _sector(origin: Vector2, radius: float, axis: float, half: float, color: Color) -> void:
	if half >= PI:
		draw_circle(origin, radius, Color(color, 0.15 * color.a))
		draw_circle(origin, radius, color, false, 1.5, true)
		return
	var points := PackedVector2Array([origin])
	for i in 33:
		points.append(origin + Vector2.from_angle(lerpf(axis - half, axis + half, i / 32.0)) * radius)
	draw_colored_polygon(points, Color(color, 0.15 * color.a))
	InkArt.path(self, points, color, 1.2, true)
