class_name WorkshopAttack
extends RefCounted
## Resolved, equip-time snapshot. All geometry uses a +X reference aim axis.

signal effective_use(source: WorkshopAttack)

const GRIP_RADIUS: float = 32.0
const MAX_HELD_SPAN := 36.0
const MOON_CORE := 0.40
const MOON_RIB := 4.0
const LANTERN_ORBIT := 0.68
const LANTERN_RADIUS := 0.28
const LANTERN_FLARE := 0.10
const CHOP_LIFT := 0.67
const PAPER_RIM: float = 2.4
const House = preload("res://scripts/progression/crafting/inkhouse_recipe.gd")
const HOUSE_STEP := 110.0
const HOUSE_UNIT := 12.0
const HOUSE_DOOR := Vector2(0, 11)
const FLIGHT_SPINS_PER_S: float = 2.8

class Beat extends RefCounted:
	var at: float
	var offset: float
	var half_angle: float
	var radius: float
	var origin: Vector2

var form: GridPatternRecognizer.Form
var blueprint_id: StringName
var title: String
var summary: String
var color: Color
var mode: WorkshopSliceConfig.Mode
var action: WorkshopSliceConfig.Action
var span: float
var reach: float
var cooldown: float
var damage: float
var side_damage: float
var knockback: float
var thickness: int
var speed: float
var penetration: int
var recovery: float
var sweep_time: float
var return_speed: float
var effect_radius: float
var fuse_time: float
var star_radius: float
var thrust_distance: float
var held_scale := 1.0
var grip_local := Vector2.ZERO
var grip_socket := Vector2.ZERO
var canopy := PackedVector2Array()
var guard_time: float
var duration: float
var slow_time: float
var pulse_gap: float
var cleave_end: Vector2
var flight_radius: float
var flight_bend: float
var sweep_edge_angle: float
var beats: Array[Beat] = []
var rays: Array[Vector2] = []
var endpoints: PackedVector2Array = []
var widths: PackedFloat32Array = []
var flight_ink: PackedVector2Array = []
## Grip-to-junction vector in the same local pixel space as endpoints.
var hammer_handle: Vector2
var hammer_raised_at: float
var _tip: Vector2
var _flight_pivot: Vector2
var _turn_spin: float
var _inner_edge := 0.0


func report_use() -> void:
	effective_use.emit(self)


static func resolve(config: WorkshopSliceConfig, identified: GridPatternRecognizer.MatchResult,
		strokes: Array[BoardStroke], comparison_fold: bool = false) -> WorkshopAttack:
	if identified == null:
		return null
	if identified.form == GridPatternRecognizer.Form.INKHOUSE:
		return _house(identified)
	var label: WorkshopSliceConfig.CombatProfile = config.profile(identified.form)
	if label == null:
		return null
	# Naming the staff “extended” never switches its combat curve.
	var profile: WorkshopSliceConfig.CombatProfile = config.profile(GridPatternRecognizer.Form.STICK) \
		if identified.form == GridPatternRecognizer.Form.LONG_STICK else label
	var result: WorkshopAttack = WorkshopAttack.new()
	result.form = identified.form
	result.blueprint_id = identified.blueprint_id
	result.title = label.title
	result.summary = label.summary
	result.color = label.color
	result.mode = profile.mode
	result.action = profile.action
	if comparison_fold and result.form == GridPatternRecognizer.Form.BEND:
		result.mode = WorkshopSliceConfig.Mode.SPLIT_SWEEP
		result.action = WorkshopSliceConfig.Action.CROSS
		result.title = "折角 · 两拍对照"
		result.summary = "沙盒旧版对照：先扫正前与一翼，再补另一翼。"
	result._build_ink(strokes, identified, config.board.world_px_per_grid)
	if result.endpoints.is_empty():
		return null
	# Keep authored world geometry intact. Only a held cast or throw is compact.
	if result.mode in [WorkshopSliceConfig.Mode.PROJECTILES, WorkshopSliceConfig.Mode.PULSE,
			WorkshopSliceConfig.Mode.DRIFT, WorkshopSliceConfig.Mode.LOB,
			WorkshopSliceConfig.Mode.BOOMERANG, WorkshopSliceConfig.Mode.CANE, WorkshopSliceConfig.Mode.POLYGON, WorkshopSliceConfig.Mode.TRACE]:
		result._fit_held_ink(config.board.world_px_per_grid)
	var effect_scale := config.board.world_px_per_grid / BoardRules.DEFAULT_WORLD_PX_PER_GRID
	if result.action == WorkshopSliceConfig.Action.HAMMER_SLAM:
		var area_radius := sqrt(identified.hammer_head_area) * profile.radius_px_per_sqrt_area * effect_scale
		result.reach = maxf(area_radius, _head_radius(strokes, identified, config.board.world_px_per_grid))
		result.hammer_raised_at = profile.windup
		result.cooldown = profile.cooldown
	else:
		var delta: float = result.span - profile.base_span
		result.cooldown = clampf(profile.cooldown + profile.cooldown_per_grid * delta, profile.min_cooldown, profile.max_cooldown)
		if result.mode in [WorkshopSliceConfig.Mode.SWEEP, WorkshopSliceConfig.Mode.SPLIT_SWEEP, WorkshopSliceConfig.Mode.CANOPY]:
			result._measure_sweep()
		else:
			var factor := result.span / profile.base_span
			# Large projected fields gain reach at a decreasing rate. Leave the
			# physical ink, raw span, price and timing on their original scales.
			if result.mode in [WorkshopSliceConfig.Mode.TRACE, WorkshopSliceConfig.Mode.POLYGON] and factor > 1.0:
				var extra := factor - 1.0
				factor = 1.0 + extra / (1.0 + 1.4 * extra)
			result.reach = profile.reach * factor * effect_scale
	if result.mode == WorkshopSliceConfig.Mode.POLYGON:
		result.guard_time = profile.guard_time
		result.effect_radius = result.reach
	if result.mode == WorkshopSliceConfig.Mode.TRACE:
		result.duration = profile.duration
	match result.form:
		GridPatternRecognizer.Form.FORK:
			result.thrust_distance = profile.extension_grids * config.board.world_px_per_grid
			result.reach = 0.0
			for i in result.endpoints.size():
				var edge := result.endpoints[i].x + result.widths[i >> 1] * 0.5
				result.reach = maxf(result.reach, GRIP_RADIUS + edge + result.thrust_distance)
		GridPatternRecognizer.Form.BOMB:
			result.effect_radius = (1.0 + identified.sketch.radius) * config.board.world_px_per_grid
			result.fuse_time = 0.11 * identified.sketch.fuse
		GridPatternRecognizer.Form.MORNING_STAR:
			result.effect_radius = (0.55 + identified.sketch.radius) * config.board.world_px_per_grid
		GridPatternRecognizer.Form.CANE:
			result.effect_radius = (0.75 + identified.sketch.radius) * config.board.world_px_per_grid
			result.slow_time = profile.slow_time
			result.pulse_gap = profile.delay_s
		GridPatternRecognizer.Form.UMBRELLA:
			result.guard_time = profile.guard_time
		GridPatternRecognizer.Form.BLADE:
			# Continue the spine past the tip. The drawn belly sets the cut width.
			var depth := 0.0
			for point in result.endpoints:
				depth = maxf(depth, absf(point.y))
			result.effect_radius = maxf(8.0 * effect_scale, depth * 0.65)
			result.cleave_end = Vector2.RIGHT * GRIP_RADIUS + result._tip * 1.55
			result.reach = result.cleave_end.x + result.effect_radius
	result.thickness = identified.thickness
	var multiplier := 1.0 + config.thick_damage_bonus * identified.thickness
	result.damage = profile.damage * multiplier
	result.side_damage = profile.side_damage * multiplier
	result.knockback = profile.knockback * (1.0 + config.thick_knockback_bonus * identified.thickness)
	result.speed = profile.speed
	result.penetration = profile.penetration
	result.recovery = profile.recovery
	result.sweep_time = profile.sweep_time
	result.return_speed = profile.return_speed
	result.flight_bend = profile.flight_bend * effect_scale
	var half: float = config.half_angle(profile, identified)
	match result.mode:
		WorkshopSliceConfig.Mode.PULSE:
			result._add_beat(profile.windup, 0.0, half, result._contact_pose() * result._tip)
		WorkshopSliceConfig.Mode.CANE, WorkshopSliceConfig.Mode.CLEAVE:
			result._add_beat(profile.windup, 0.0, 0.0)
		WorkshopSliceConfig.Mode.DRIFT, WorkshopSliceConfig.Mode.LOB:
			result._add_beat(profile.windup, 0.0, 0.0, result._contact_pose().origin)
		WorkshopSliceConfig.Mode.SPLIT_SWEEP:
			var offset: float = deg_to_rad(profile.offset_deg)
			result._add_beat(profile.windup, -offset, half)
			result._add_beat(profile.windup + profile.delay_s, offset, half)
		WorkshopSliceConfig.Mode.PROJECTILES:
			var muzzle := result._contact_pose().origin
			if result.form in [GridPatternRecognizer.Form.STAR, GridPatternRecognizer.Form.BRANCH]:
				result._add_beat(profile.windup, 0.0, 0.0, muzzle)
				for i in profile.shot_count:
					result.rays.append(Vector2.from_angle(deg_to_rad(profile.spread_deg) * i / profile.shot_count))
				return result
			result._add_beat(profile.windup, 0.0, 0.0, result._contact_pose() * result._tip)
			for i: int in profile.shot_count:
				var angle: float = 0.0 if profile.shot_count == 1 else lerpf(
					-profile.spread_deg * 0.5, profile.spread_deg * 0.5, float(i) / float(profile.shot_count - 1))
				result.rays.append(Vector2.from_angle(deg_to_rad(angle)))
		WorkshopSliceConfig.Mode.HAMMER:
			if result.action == WorkshopSliceConfig.Action.HAMMER_SLAM:
				var center := result._contact_pose() * result._tip
				result._add_beat(profile.windup + profile.downswing, 0.0, PI, center)
			else:
				var impact: Vector2 = result._outside_pose(0.0, Vector2(GRIP_RADIUS, 0.0)).origin + result._tip
				impact.x = maxf(impact.x, profile.impact_offset * effect_scale)
				result._add_beat(profile.windup, 0.0, PI, impact)
		WorkshopSliceConfig.Mode.BOOMERANG:
			result._prepare_flight(config.board.world_px_per_grid)
			if result.form == GridPatternRecognizer.Form.ANCHOR:
				result.effect_radius = result.flight_radius + 18.0 * effect_scale
			result._add_beat(profile.windup, 0.0, 0.0, result.catch_pose() * result._flight_pivot)
		_:
			result._add_beat(profile.windup, 0.0, half)
	if result.mode in [WorkshopSliceConfig.Mode.SWEEP, WorkshopSliceConfig.Mode.THRUST, WorkshopSliceConfig.Mode.BOOMERANG]:
		result._measure_inner_edge()
	elif result.mode == WorkshopSliceConfig.Mode.CLEAVE:
		result._inner_edge = maxf(0.0, GRIP_RADIUS - result.effect_radius)
	return result


static func _house(identified: GridPatternRecognizer.MatchResult) -> WorkshopAttack:
	var source := ContentCatalog.current().weapon(House.OUTPUT)
	var result := WorkshopAttack.new()
	result.form = identified.form
	result.blueprint_id = identified.blueprint_id
	result.title = source.title
	result.summary = source.summary
	result.color = source.color
	result.mode = WorkshopSliceConfig.Mode.PROJECTILES
	result.action = WorkshopSliceConfig.Action.TIP_CAST
	result.thickness = identified.thickness
	result.damage = source.damage + 2 * result.thickness
	result.cooldown = 1.6
	result.pulse_gap = source.cooldown
	result.reach = source.reach
	result.speed = source.projectile_speed
	result.knockback = source.knockback
	result.penetration = source.penetration
	result.recovery = 0.22
	result.span = Vector2(2, 3).length()
	for i in House.WALL.size() - 1:
		for point in [House.WALL[i], House.WALL[i + 1]]:
			result.endpoints.append((Vector2(point) - Vector2(0, 0.5)) * HOUSE_UNIT)
		result.widths.append(2.5 + 0.5 * result.thickness)
	result.held_scale = 0.72
	var count := source.projectiles_per_fire
	for i in count:
		var angle := 0.0 if count == 1 else deg_to_rad(source.spread_deg) * (float(i) / (count - 1) - 0.5)
		result.rays.append(Vector2.from_angle(angle))
	result._add_beat(0.1, 0.0, 0.0, HOUSE_DOOR)
	return result


func _add_beat(at: float, offset: float, half: float, origin: Vector2 = Vector2.ZERO) -> void:
	var beat: Beat = Beat.new()
	beat.at = at
	beat.radius = reach
	beat.offset = offset
	beat.half_angle = half
	beat.origin = origin
	beats.append(beat)


func _build_ink(strokes: Array[BoardStroke], identified: GridPatternRecognizer.MatchResult, px_per_grid: float) -> void:
	var points: Array[Vector2] = []
	var live: Array[BoardStroke] = []
	for line: BoardStroke in strokes:
		if line.id not in identified.usable_strokes:
			continue
		live.append(line)
		for point in line.path():
			if line.kind != BoardStroke.Kind.LINE or point not in points:
				points.append(point)
	if points.size() > 32:
		# Only the convex hull can contain a diameter. This keeps preview
		# quotes cheap even when many full circles share the board.
		points.assign(Geometry2D.convex_hull(PackedVector2Array(points)))
		points.pop_back()
	points.sort_custom(func(a: Vector2, b: Vector2): return a.x < b.x or (a.x == b.x and a.y < b.y))
	if points.size() < 2:
		return
	var root: Vector2 = Vector2(points[0])
	var end: Vector2 = Vector2(points[1])
	var diameter_squared: float = 0.0
	for i: int in points.size():
		for j: int in range(i + 1, points.size()):
			var distance: float = Vector2(points[i] - points[j]).length_squared()
			if distance > diameter_squared:
				diameter_squared = distance
				root = Vector2(points[i])
				end = Vector2(points[j])
	span = sqrt(diameter_squared)
	if not identified.sketch.is_empty() and not identified.rule_id.is_empty():
		root = identified.sketch.grip
		end = identified.sketch.tip
	elif mode == WorkshopSliceConfig.Mode.PROJECTILES:
		var lattice: Array[Vector2i] = []
		for point in points:
			lattice.append(Vector2i(point))
		var corners: Array[Vector2i] = _corners(live, lattice)
		if corners.size() == 3:
			var best_dot: float = -INF
			for i: int in 3:
				var apex: Vector2 = Vector2(corners[i])
				var left: Vector2 = Vector2(corners[(i + 1) % 3])
				var right: Vector2 = Vector2(corners[(i + 2) % 3])
				var dot: float = apex.direction_to(left).dot(apex.direction_to(right))
				if dot > best_dot + 0.00001:
					best_dot = dot
					root = (left + right) * 0.5
					end = apex
	var angle: float = -(end - root).angle()
	if action == WorkshopSliceConfig.Action.HAMMER_SLAM:
		hammer_handle = (identified.hammer_junction - root).rotated(angle) * px_per_grid
	if form == GridPatternRecognizer.Form.UMBRELLA:
		for point: Vector2i in identified.sketch.rim:
			canopy.append((Vector2(point) - root).rotated(angle) * px_per_grid)
	_tip = (end - root).rotated(angle) * px_per_grid
	if form == GridPatternRecognizer.Form.STAR:
		star_radius = identified.sketch.radius * px_per_grid
		var star := GridPatternRecognizer.Sketch.star_outline(star_radius)
		for i in 10:
			endpoints.append(star[i])
			endpoints.append(star[i + 1])
			widths.append((3.4 + identified.thickness * 1.15) * px_per_grid / BoardRules.DEFAULT_WORLD_PX_PER_GRID)
		return
	for line: BoardStroke in live:
		var path := line.path()
		for i in range(1, path.size()):
			endpoints.append((path[i - 1] - root).rotated(angle) * px_per_grid)
			endpoints.append((path[i] - root).rotated(angle) * px_per_grid)
			widths.append(line.ink_width(px_per_grid))


func _fit_held_ink(px_per_grid: float) -> void:
	# Centered shapes (e.g. a star) need a socket on the actual contour.
	var diameter := maxf(span * px_per_grid, star_radius * 2.0)
	held_scale = minf(1.0, MAX_HELD_SPAN / diameter)
	star_radius *= held_scale
	for point in endpoints:
		grip_local.x = minf(grip_local.x, point.x)
	grip_socket = endpoints[0]
	for i in widths.size():
		var near := Geometry2D.get_closest_point_to_segment(grip_local, endpoints[i * 2], endpoints[i * 2 + 1])
		if near.distance_squared_to(grip_local) < grip_socket.distance_squared_to(grip_local):
			grip_socket = near


func _measure_sweep() -> void:
	for i: int in endpoints.size():
		var point := Vector2.RIGHT * GRIP_RADIUS + endpoints[i]
		var outer := point.length() + widths[i >> 1] * 0.5
		if outer > reach:
			reach = outer
			sweep_edge_angle = point.angle()


func _measure_inner_edge() -> void:
	# The smallest forward projection bounds the inner radius of a
	# rotating stroke too. A slanted tooth can extend behind the grip.
	var pose := catch_pose() if mode == WorkshopSliceConfig.Mode.BOOMERANG else _swing_pose(0.0)
	var edge := INF
	for i in endpoints.size():
		edge = minf(edge, (pose * endpoints[i]).x - widths[i >> 1] * 0.5)
	_inner_edge = maxf(0.0, edge)


static func _head_radius(strokes: Array[BoardStroke], identified: GridPatternRecognizer.MatchResult,
		px_per_grid: float) -> float:
	var grip := Vector2i(identified.hammer_grip)
	var joint := Vector2i(identified.hammer_junction)
	var center := identified.hammer_head_center
	var radius := 0.0
	for line in strokes:
		if line.id not in identified.usable_strokes:
			continue
		# Recognize subdivided shaft strokes on the integer lattice before
		# measuring the head and its round caps in world pixels.
		if BoardStroke.on_segment(line.a, grip, joint) and BoardStroke.on_segment(line.b, grip, joint):
			continue
		var edge := maxf(Vector2(line.a).distance_to(center), Vector2(line.b).distance_to(center))
		radius = maxf(radius, edge * px_per_grid + line.ink_width(px_per_grid) * 0.5)
	return radius


func _prepare_flight(px_per_grid: float) -> void:
	var bounds := Rect2(endpoints[0], Vector2.ZERO)
	for point in endpoints:
		bounds = bounds.expand(point)
	_flight_pivot = bounds.get_center()
	var turn_angle := 0.0
	for i: int in endpoints.size():
		var point := endpoints[i] - _flight_pivot
		flight_ink.append(point)
		var outer := point.length() + widths[i >> 1] * 0.5
		if outer > flight_radius:
			flight_radius = outer
			turn_angle = -point.angle()
	# Let the center travel at least one cell even if a custom profile gives
	# a range smaller than the outline. The turning tip faces downrange.
	reach = maxf(reach, flight_radius + px_per_grid)
	_turn_spin = spin_to_bearing(0.0, turn_angle, (reach - flight_radius) / speed)


static func spin_to_bearing(start: float, bearing: float, duration: float) -> float:
	var advance := fposmod(bearing - start, TAU)
	var turns := maxf(0.0, roundf(duration * FLIGHT_SPINS_PER_S - advance / TAU))
	return start + advance + turns * TAU


func _corners(lines: Array[BoardStroke], points: Array[Vector2i]) -> Array[Vector2i]:
	var corners: Array[Vector2i] = []
	for point: Vector2i in points:
		var adjacent: Array[Vector2i] = []
		for line: BoardStroke in lines:
			if line.a == point:
				adjacent.append(line.b)
			elif line.b == point:
				adjacent.append(line.a)
		if adjacent.size() != 2 or not BoardStroke.on_segment(point, adjacent[0], adjacent[1]):
			corners.append(point)
	return corners


func action_duration() -> float:
	return beats[-1].at + sweep_time + guard_time + recovery


## Inner edge of a cast at rest. A throw can still hit on the return.
func minimum_reach() -> float:
	match form:
		GridPatternRecognizer.Form.MOON:
			return maxf(0.0, reach * MOON_CORE - MOON_RIB)
		GridPatternRecognizer.Form.LANTERN:
			return reach * (LANTERN_ORBIT - LANTERN_RADIUS - LANTERN_FLARE)
		GridPatternRecognizer.Form.SUN:
			return maxf(0.0, reach * 0.16 - 6.0)
		GridPatternRecognizer.Form.ROTOR:
			return maxf(0.0, reach * 0.20 - 4.5)
		GridPatternRecognizer.Form.STAIR:
			return reach * (1.0 / 3.0 - 0.21)
	return _inner_edge


func acquisition_reach() -> float:
	return reach + beats[0].origin.x + star_radius


func range_label() -> String:
	if form == GridPatternRecognizer.Form.INKHOUSE:
		return "屋门射程 %.0f px" % reach
	match mode:
		WorkshopSliceConfig.Mode.TRACE:
			if minimum_reach() > 0.0:
				return "索敌 %.0f–%.0f px · %.2f 秒" % [minimum_reach(), reach, duration]
			return "施放距离 %.0f px · %.2f 秒" % [reach, duration]
		WorkshopSliceConfig.Mode.POLYGON:
			if form == GridPatternRecognizer.Form.RECTANGLE:
				return "挡面宽 %.0f px · %.2f 秒" % [effect_radius * 2.0, guard_time]
			return "外接半径 %.0f px · %.2f 秒" % [effect_radius, guard_time]
		WorkshopSliceConfig.Mode.PULSE:
			return "光波 %.0f px" % reach
		WorkshopSliceConfig.Mode.CANE:
			return "施法 %.0f · 墨圈半径 %.0f px" % [reach, effect_radius]
		WorkshopSliceConfig.Mode.CANOPY:
			return "推开 %.0f px · 格挡 %.2f 秒" % [reach, guard_time]
		WorkshopSliceConfig.Mode.CLEAVE:
			return "刀痕 %.0f × %.0f px" % [reach, effect_radius * 2.0]
		WorkshopSliceConfig.Mode.DRIFT, WorkshopSliceConfig.Mode.LOB:
			return "投程 %.0f · 半径 %.0f px" % [reach, effect_radius]
		WorkshopSliceConfig.Mode.THRUST:
			return "突刺前缘 %.0f px" % reach
		WorkshopSliceConfig.Mode.HAMMER:
			return "落点 %.0f px · 冲击半径 %.0f px" % [beats[0].origin.length(), reach]
		WorkshopSliceConfig.Mode.PROJECTILES:
			return "枪口起算弹程 %.0f px" % reach
		WorkshopSliceConfig.Mode.BOOMERANG:
			return "投掷前缘 %.0f px" % acquisition_reach()
		_:
			return "扫击外缘 %.0f px" % reach


func _contact_pose() -> Transform2D:
	# The tip is transformed by the same pose used to draw the held weapon.
	return _outside_pose(0.0, Vector2(GRIP_RADIUS, 0.0))


func catch_pose() -> Transform2D:
	return _contact_pose()


func flight_point(progress: float) -> Vector2:
	var start := beats[0].origin
	var turn := Vector2(acquisition_reach() - flight_radius, 0.0)
	return start.lerp(turn, progress) + Vector2.DOWN * sin(progress * PI) * flight_bend


func flight_spin(progress: float) -> float:
	return progress * _turn_spin


func flight_pose(progress: float) -> Transform2D:
	var factor := lerpf(held_scale, 1.0, smoothstep(0.0, 0.35, progress))
	return Transform2D(flight_spin(progress), flight_point(progress)).scaled_local(Vector2.ONE * factor)


func sweep_angle(age: float) -> float:
	var beat: Beat = beats[0]
	var progress: float = clampf((age - beat.at) / sweep_time, 0.0, 1.0)
	return beat.offset + lerpf(-beat.half_angle, beat.half_angle, progress)


func effort_at(age: float) -> float:
	if age < 0.0 or age >= action_duration():
		return 0.0
	if mode == WorkshopSliceConfig.Mode.CANOPY:
		if age < beats[0].at:
			return -sin(PI * age / beats[0].at)
		return 1.0 - smoothstep(beats[0].at + guard_time, action_duration(), age)
	if action == WorkshopSliceConfig.Action.HAMMER_SLAM:
		if age <= hammer_raised_at:
			return -smoothstep(0.0, hammer_raised_at, age)
		if age <= beats[0].at:
			return lerpf(-1.0, 1.0, smoothstep(hammer_raised_at, beats[0].at, age))
		return 1.0 - smoothstep(beats[0].at, action_duration(), age)
	if mode == WorkshopSliceConfig.Mode.CLEAVE and age < beats[0].at:
		var lift := beats[0].at * CHOP_LIFT
		if age <= lift:
			return -smoothstep(0.0, lift, age)
		return lerpf(-1.0, 1.0, smoothstep(lift, beats[0].at, age))
	var last: float = beats[-1].at + sweep_time
	if sweep_time > 0.0 and age >= beats[0].at and age <= last:
		return lerpf(-1.0, 1.0, (age - beats[0].at) / sweep_time)
	if action == WorkshopSliceConfig.Action.CROSS and age >= beats[0].at and age < last:
		var next: float = (age - beats[0].at) / (last - beats[0].at)
		return cos(next * TAU)
	if age < beats[0].at:
		return -sin(age / beats[0].at * PI * 0.5)
	return 1.0 - clampf((age - last) / recovery, 0.0, 1.0)


func reference_pose(age: float) -> Transform2D:
	if action == WorkshopSliceConfig.Action.HAMMER_SLAM:
		return _hammer_pose(age)
	const IDLE_ANGLE: float = -0.42
	var radial := mode in [WorkshopSliceConfig.Mode.SWEEP, WorkshopSliceConfig.Mode.SPLIT_SWEEP,
		WorkshopSliceConfig.Mode.CANOPY, WorkshopSliceConfig.Mode.CLEAVE]
	var idle := _swing_pose(IDLE_ANGLE) if radial else _outside_pose(IDLE_ANGLE, Vector2(GRIP_RADIUS, 7.0))
	if age < 0.0 or age >= action_duration():
		return idle
	var first: Beat = beats[0]
	var wind: float = clampf(age / first.at, 0.0, 1.0)
	var follow: float = clampf((age - beats[-1].at - sweep_time) / recovery, 0.0, 1.0)
	if mode == WorkshopSliceConfig.Mode.CANOPY:
		var fold := sin(PI * wind) if age < first.at else 0.0
		var retract := smoothstep(first.at + guard_time, action_duration(), age)
		var angle := IDLE_ANGLE * (1.0 - wind + retract)
		return _swing_pose(angle).scaled_local(Vector2(1.0, 1.0 - 0.84 * fold))
	if mode == WorkshopSliceConfig.Mode.CLEAVE:
		var lift := first.at * CHOP_LIFT
		if age < lift:
			return _swing_pose(lerpf(IDLE_ANGLE, -1.55, smoothstep(0.0, lift, age)))
		if age < first.at:
			return _swing_pose(lerpf(-1.55, 0.0, pow(inverse_lerp(lift, first.at, age), 2)))
		return _swing_pose(IDLE_ANGLE * smoothstep(0.0, 1.0, follow))
	if mode == WorkshopSliceConfig.Mode.THRUST:
		var drawn := Transform2D(0.0, Vector2(GRIP_RADIUS, 0.0))
		if age < first.at:
			return idle.interpolate_with(drawn, wind)
		var extension := smoothstep(first.at, first.at + sweep_time, age)
		drawn.origin.x += extension * thrust_distance
		return drawn.interpolate_with(idle, follow)
	if mode == WorkshopSliceConfig.Mode.CANE:
		var angle := IDLE_ANGLE * (1.0 - wind + follow) - sin(PI * wind)
		return _outside_pose(angle, Vector2.RIGHT * GRIP_RADIUS)
	if mode == WorkshopSliceConfig.Mode.SWEEP:
		if age < first.at:
			return _swing_pose(lerpf(IDLE_ANGLE, first.offset - first.half_angle, smoothstep(0.0, 1.0, wind)))
		if age <= first.at + sweep_time:
			return _swing_pose(sweep_angle(age))
		return _swing_pose(lerp_angle(first.offset + first.half_angle, IDLE_ANGLE, follow))
	match action:
		WorkshopSliceConfig.Action.TIP_CAST, WorkshopSliceConfig.Action.WIDE_CAST:
			var ready: Transform2D = _outside_pose(-0.62 if action == WorkshopSliceConfig.Action.TIP_CAST else 0.72, Vector2(GRIP_RADIUS + 1.0, -17.0 if action == WorkshopSliceConfig.Action.TIP_CAST else 19.0))
			var contact: Transform2D = _contact_pose()
			if age <= first.at:
				return _swing_between(idle, ready, contact, wind)
			var recoil: Transform2D = _outside_pose(-0.63 if action == WorkshopSliceConfig.Action.TIP_CAST else 0.58, Vector2(GRIP_RADIUS, -9.0))
			return _safe(contact.interpolate_with(recoil, follow * 3.0) if follow < 1.0 / 3.0 else recoil.interpolate_with(idle, (follow * 3.0 - 1.0) * 0.5))
		WorkshopSliceConfig.Action.SLAM:
			var raised: Transform2D = _outside_pose(-1.25, Vector2(GRIP_RADIUS + 6.0, -20.0))
			var landed: Transform2D = Transform2D(0.0, first.origin - _tip)
			if age <= first.at:
				return _swing_between(idle, raised, landed, wind)
			return _safe(landed.interpolate_with(idle, follow))
		WorkshopSliceConfig.Action.THROW:
			var raised: Transform2D = _outside_pose(-0.95, Vector2(GRIP_RADIUS, -23.0))
			if age <= first.at:
				return _swing_between(idle, raised, catch_pose(), wind)
			return _safe(catch_pose().interpolate_with(idle, follow))
		_:
			# Historical two-sector action, exposed only by the sandbox.
			var sweep: float = first.half_angle
			var windup: float = first.offset - sweep * 0.86
			var contact: float = first.offset + sweep * 0.56
			if age <= first.at:
				return _swing_pose(lerpf(IDLE_ANGLE, windup, wind * 2.0) if wind < 0.5 else lerpf(windup, contact, wind * 2.0 - 1.0))
			if age <= beats[1].at:
				var progress: float = (age - first.at) / (beats[1].at - first.at)
				var other_ready: float = beats[1].offset + sweep * 0.86
				var other_finish: float = beats[1].offset - sweep * 0.56
				return _swing_pose(lerpf(contact, other_ready, progress * 2.0) if progress < 0.5 else lerpf(other_ready, other_finish, progress * 2.0 - 1.0))
			return _swing_pose(lerpf(beats[1].offset - sweep * 0.56, IDLE_ANGLE, follow))


func _hammer_pose(age: float) -> Transform2D:
	var idle := _outside_pose(-0.52, Vector2(GRIP_RADIUS, 6.0))
	if age < 0.0 or age >= action_duration():
		return idle
	var raised := _outside_pose(-1.52, Vector2(GRIP_RADIUS, -22.0))
	if age <= hammer_raised_at:
		return _safe(idle.interpolate_with(raised, smoothstep(0.0, hammer_raised_at, age)))
	var impact := beats[0]
	var landed := Transform2D(0.0, impact.origin - _tip)
	if age <= impact.at:
		var swing := inverse_lerp(hammer_raised_at, impact.at, age)
		return _safe(raised.interpolate_with(landed, swing * swing))
	return _safe(landed.interpolate_with(idle, smoothstep(impact.at, action_duration(), age)))


func _swing_pose(angle: float) -> Transform2D:
	return Transform2D(angle, Vector2.from_angle(angle) * GRIP_RADIUS)


func _safe(pose: Transform2D) -> Transform2D:
	return _outside_pose(pose.get_rotation(), pose.origin)


func _swing_between(idle: Transform2D, ready: Transform2D, contact: Transform2D, t: float) -> Transform2D:
	return _safe(idle.interpolate_with(ready, t * 2.0) if t < 0.5 else ready.interpolate_with(contact, t * 2.0 - 1.0))


func _outside_pose(angle: float, point: Vector2) -> Transform2D:
	if held_scale < 1.0 or grip_local.x < 0.0:
		var pose := _swing_pose(angle).scaled_local(Vector2.ONE * held_scale)
		pose.origin -= pose.basis_xform(grip_local)
		return pose
	var pose := Transform2D(angle, point)
	var shift := 0.0
	for i: int in widths.size():
		var a := pose * endpoints[2 * i]
		var b := pose * endpoints[2 * i + 1]
		shift = maxf(shift, maxf(_body_clearance_x(a), _body_clearance_x(b)))
		var edge := b - a
		if not is_zero_approx(edge.y):
			# The extreme clearance on a segment occurs at an end or where
			# the character circle is tangent to the segment. A wide hammer
			# already above the head should never push the grip far ahead.
			var tangent_y := -signf(edge.y) * edge.normalized().x * GRIP_RADIUS
			var t := (tangent_y - a.y) / edge.y
			if t > 0.0 and t < 1.0:
				shift = maxf(shift, _body_clearance_x(a.lerp(b, t)))
	pose.origin.x += shift
	pose.origin = pose.origin.limit_length(40.0)
	return pose


func _body_clearance_x(point: Vector2) -> float:
	if absf(point.y) > GRIP_RADIUS:
		return 0.0
	return sqrt(maxf(0.0, GRIP_RADIUS * GRIP_RADIUS - point.y * point.y)) - point.x
