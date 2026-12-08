class_name WorkshopAttackPreview
extends Control

var _data: WorkshopSliceConfig
var _shape: GridPatternRecognizer.MatchResult


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func show_attack(data: WorkshopSliceConfig, identified: GridPatternRecognizer.MatchResult) -> void:
	_data = data
	_shape = identified
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#f3efdf"))
	draw_rect(Rect2(Vector2.ZERO, size), Color("#c8bfa7"), false, 1.0)
	if _data == null or _shape == null:
		return
	var profile: WorkshopSliceConfig.CombatProfile = _data.profile(_shape.form)
	if profile == null:
		return
	var maximum_reach: float = profile.reach
	for candidate: WorkshopSliceConfig.CombatProfile in _data.profiles.values():
		maximum_reach = maxf(maximum_reach, candidate.reach)
	var origin: Vector2 = Vector2(size.x * 0.39, size.y * 0.50)
	var radius: float = profile.reach / maximum_reach * minf(size.x * 0.52, size.y * 1.23)
	var color: Color = profile.color
	InkArt.dashed(self, Vector2(16.0, origin.y), Vector2(size.x - 18.0, origin.y), Color("#bdb397"), 1.0, 5.0, 5.0)
	match profile.mode:
		WorkshopSliceConfig.Mode.SWEEP:
			_sector(origin, radius, 0.0, _data.half_angle(profile, _shape), color)
		WorkshopSliceConfig.Mode.SPLIT_SWEEP:
			var offset: float = deg_to_rad(profile.offset_deg)
			var half: float = _data.half_angle(profile, _shape)
			_sector(origin, radius, -offset, half, color)
			_sector(origin, radius, offset, half, Color(color, 0.58))
		WorkshopSliceConfig.Mode.HAMMER:
			draw_circle(origin, radius, Color(color, 0.17), true, -1.0, true)
			draw_circle(origin, radius, color, false, 2.0, true)
		WorkshopSliceConfig.Mode.PROJECTILES:
			for i: int in profile.shot_count:
				var degrees: float = 0.0 if profile.shot_count == 1 else lerpf(-profile.spread_deg * 0.5, profile.spread_deg * 0.5, float(i) / float(profile.shot_count - 1))
				var direction: Vector2 = Vector2.from_angle(deg_to_rad(degrees))
				var end: Vector2 = origin + direction * radius
				InkArt.stroke(self, origin + direction * 8.0, end, color, 2.5)
				InkArt.stroke(self, end, end - direction.rotated(0.52) * 8.0, color, 2.0)
				InkArt.stroke(self, end, end - direction.rotated(-0.52) * 8.0, color, 2.0)
	draw_circle(origin, 6.0, InkArt.PAPER, true, -1.0, true)
	draw_circle(origin, 6.0, InkArt.INK, false, 1.4, true)


func _sector(origin: Vector2, radius: float, axis: float, half: float, color: Color) -> void:
	var points: PackedVector2Array = [origin]
	for i: int in 33:
		points.append(origin + Vector2.from_angle(lerpf(axis - half, axis + half, float(i) / 32.0)) * radius)
	draw_colored_polygon(points, Color(color, 0.15 * color.a))
	InkArt.path(self, points, color, 1.6, true)
