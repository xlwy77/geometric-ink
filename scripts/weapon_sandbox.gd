class_name WeaponSandbox
extends Node2D

enum TargetKind { DUMMY, GUARD_FRONT, GUARD_BACK, DOT, SNIPER, BULWARK }
enum Preset { FRONT, FLANKS, RANGE_EDGE }

const TARGET_ENEMIES: Dictionary[TargetKind, StringName] = {
	TargetKind.DOT: &"enemy.dot",
	TargetKind.SNIPER: &"enemy.sniper",
	TargetKind.BULWARK: &"enemy.bulwark",
}

const START: Vector2 = Vector2(576, 398)
const MAX_TARGETS: int = 16
const ENEMY_SCENE: PackedScene = preload("res://scenes/actors/enemy.tscn")
const Stream = preload("res://scripts/progression/sandbox_stream.gd")

class Reading:
	var serial: int
	var target: Node2D
	var hits: int = 0
	var damage: float = 0.0

var config: WorkshopSliceConfig
var ledger: WorkshopLedger
var combat_weapon: WorkshopWeapon:
	get:
		return player.rack.main_hand
var editing: bool = false
var unlimited: bool = true
var _comparison_fold: bool = false
var _finite_ink: int = 24 * BoardRules.CENTI_PER_INK
var _placing: bool = false
var _next_serial: int = 1
var _readings: Dictionary[int, Reading] = {}
var _notice: String = "WASD 移动 · 按预设生成，或在场内点放目标。"
var _catalog: ContentCatalog
var stream := Stream.new()

@onready var player: InkPlayer = $Player
@onready var targets: Node2D = $Targets
@onready var stream_targets: Node2D = $StreamTargets
@onready var player_effects: Node2D = $PlayerEffects
@onready var enemy_shots: Node2D = $EnemyShots
@onready var tools: WeaponSandboxTools = $UI/Tools
@onready var editor: FreeWorkshop = $UI/FreeWorkshop


func _ready() -> void:
	if not ContentBootstrap.start(get_tree()):
		process_mode = Node.PROCESS_MODE_DISABLED
		return
	_catalog = ContentCatalog.current()
	config = _catalog.workshop_slice()
	ledger = WorkshopLedger.new(config.board, config.starter_from, config.starter_to, true)
	ledger.set_sandbox_budget(_finite_ink, unlimited)
	player.global_position = START
	player.health.died.connect(_restore_health)
	player.health.damaged.connect(_record_damage_taken)
	player.health.changed.connect(_on_player_health_changed)
	player.rack.mount(player, WorkshopAttack.resolve(config, ledger.recognize(), ledger.strokes()), player_effects)
	tools.workshop_requested.connect(_toggle_workshop)
	tools.fold_comparison_requested.connect(_set_comparison_fold)
	tools.budget_requested.connect(_set_budget)
	tools.budget_rejected.connect(_set_notice)
	tools.preset_requested.connect(_spawn_preset)
	tools.placement_changed.connect(_set_placement)
	tools.clear_requested.connect(clear_field)
	tools.reset_requested.connect(reset_player)
	tools.streaming_requested.connect(set_streaming)
	editor.departure_requested.connect(_apply)
	editor.cancel_requested.connect(_cancel)
	tools.sync_fold_comparison(_comparison_fold)
	tools.sync_budget(_finite_ink, unlimited)
	_refresh_stream()
	_refresh_status()


func _exit_tree() -> void:
	if editing:
		get_tree().paused = false


func _toggle_workshop() -> void:
	if editing:
		_cancel()
		return
	editing = true
	get_tree().paused = true
	tools.hide()
	editor.open_sandbox(ledger, config, unlimited, combat_weapon.attack, _comparison_fold)


func _apply(draft: WorkshopDraft) -> void:
	if not editing:
		return
	var result: WorkshopLedger.Quote = ledger.commit(draft)
	if not result.committed:
		editor.show_issue(result.error)
		return
	_clear_children(player_effects)
	player.rack.set_loadout(player, editor.equipped_attacks(draft), player_effects)
	tools.preset_picker.set_item_text(Preset.RANGE_EDGE,
			"主手射程内外" if player.rack.off_hand != null else "射程内外")
	if not unlimited:
		_finite_ink = ledger.balance
		tools.sync_budget(_finite_ink, unlimited)
	_set_notice("已原地换装 · 返 %s，花 %s。清场可重新计数。" % [
		BoardRules.format_ink(result.refunded), BoardRules.format_ink(result.spent)])
	_leave_editor()


func _cancel() -> void:
	if not editing:
		return
	ledger.discard()
	_leave_editor()


func _leave_editor() -> void:
	editor.close()
	tools.show()
	editing = false
	get_tree().paused = false


func _set_comparison_fold(enabled: bool) -> void:
	if editing or enabled == _comparison_fold:
		tools.sync_fold_comparison(_comparison_fold)
		return
	var equipped := player.rack.equipped_weapons()
	var hand := 0
	var changed := 0
	for slot in WorkshopDraft.WEAPON_SLOTS:
		var lines := ledger.slot_strokes(slot)
		if lines.is_empty():
			continue
		var weapon := equipped[hand]
		hand += 1
		if weapon.equipped_form == GridPatternRecognizer.Form.BEND:
			var match_result := GridPatternRecognizer.recognize(lines, ledger.rules())
			weapon.equip_attack(WorkshopAttack.resolve(config, match_result, lines, enabled), player_effects)
			changed += 1
	# A mixed loadout may still have projectiles from the unaffected hand.
	if changed > 0 and changed == equipped.size():
		_clear_children(player_effects)
	_comparison_fold = enabled
	tools.sync_fold_comparison(enabled)
	_set_notice("仅沙盒折角：两拍横扫对照。" if enabled else "仅沙盒折角：默认回旋镖。")


func _set_budget(amount: int, trial_unlimited: bool) -> void:
	if editing or not ledger.set_sandbox_budget(amount, trial_unlimited):
		return
	_finite_ink = amount
	unlimited = trial_unlimited
	tools.sync_budget(_finite_ink, unlimited)
	_set_notice("无限试画仍显示真实报价。" if unlimited else "有限黑墨已设置；装备和购买历史保留。")


func _set_placement(enabled: bool) -> void:
	_placing = enabled
	_set_notice("点击场地放置一个目标，右键取消。" if enabled else "已取消点放。")


func _unhandled_input(event: InputEvent) -> void:
	if not _placing or editing or not event is InputEventMouseButton or not event.pressed:
		return
	var point: Vector2 = get_canvas_transform().affine_inverse() * event.position
	if event.button_index == MOUSE_BUTTON_LEFT and InkRules.ARENA.has_point(point):
		_disarm()
		_spawn_group(tools.target_picker.get_selected_id() as TargetKind, [point], player.global_position)
		get_viewport().set_input_as_handled()
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		_disarm()
		_set_notice("已取消点放。")
		get_viewport().set_input_as_handled()


func _disarm() -> void:
	_placing = false
	tools.disarm()


func _spawn_preset(target_kind: int, preset: int) -> void:
	_disarm()
	var points: Array[Vector2]
	var attack := combat_weapon.attack
	var reach := attack.acquisition_reach()
	var front_distance := 52.0
	var inside := reach - 26.0
	if attack.mode in [WorkshopSliceConfig.Mode.PROJECTILES, WorkshopSliceConfig.Mode.PULSE, WorkshopSliceConfig.Mode.DRIFT]:
		front_distance = maxf(front_distance, attack.beats[0].origin.x + attack.star_radius + (40.0 if attack.form >= GridPatternRecognizer.Form.STAR else 20.0))
	elif attack.mode == WorkshopSliceConfig.Mode.HAMMER:
		front_distance = attack.beats[0].origin.length()
	elif attack.mode == WorkshopSliceConfig.Mode.TRACE:
		# At larger sizes the old fixed dummy can be wholly inside the
		# blind spot. Keep both presets within the trace's active band.
		var inner := attack.minimum_reach() + 10.0
		front_distance = minf(reach * 0.9, maxf(front_distance, inner))
		inside = maxf(inside, inner)
	elif attack.form in [GridPatternRecognizer.Form.SQUARE, GridPatternRecognizer.Form.RECTANGLE]:
		# Only the rim blocks or deals damage. The rectangle's reach
		# describes its half-width, not its forward displacement.
		var rim := WorkshopWeapon.PolygonField.outline(attack.form, attack.effect_radius)
		front_distance = rim[0].x
		inside = front_distance
		reach = front_distance + WorkshopWeapon.PolygonField.EDGE_RADIUS
	match preset:
		Preset.FLANKS:
			points = [START + Vector2(front_distance, 0.0), START + Vector2(40.0, -68.0), START + Vector2(40.0, 68.0)]
		Preset.RANGE_EDGE:
			# The reach is measured from the player, including the boomerang's
			# advertised forward limit, rather than from a projectile muzzle.
			var axis: Vector2 = _range_axis(reach + 26.0)
			if axis == Vector2.ZERO:
				_set_notice("此武器射程的外侧超出测试纸面，无法准确放置。")
				return
			points = [START + axis * inside, START + axis * (reach + 26.0)]
		_:
			points = [START + Vector2(front_distance, 0.0)]
	_spawn_group(target_kind as TargetKind, points, START)


func _range_axis(distance: float) -> Vector2:
	var inner: Rect2 = InkRules.ARENA.grow(-25.0)
	if inner.has_point(START + Vector2.RIGHT * distance):
		return Vector2.RIGHT
	# Long shots may need the diagonal; never clamp an “outside” dummy inward.
	var corner: Vector2 = Vector2(inner.end.x - 1.0, inner.position.y + 1.0)
	return START.direction_to(corner) if START.distance_to(corner) >= distance else Vector2.ZERO


func _spawn_group(kind: TargetKind, points: Array[Vector2], reference: Vector2) -> void:
	if editing:
		return
	if targets.get_child_count() + points.size() > MAX_TARGETS:
		_set_notice("目标上限 %d；请先清场。" % MAX_TARGETS)
		return
	for point: Vector2 in points:
		var placed: Vector2 = InkRules.clamp_to_arena(point, 24.0)
		if TARGET_ENEMIES.has(kind):
			_spawn_enemy(TARGET_ENEMIES[kind], placed)
		else:
			_spawn_dummy(kind, placed, reference)
	var guide := "多持时，预设距离按主手。" if player.rack.off_hand != null else "预设以纸面十字为起点。"
	_set_notice("已生成 %d 个目标。%s 点放以当前位置为参照。" % [points.size(), guide])
	queue_redraw()


func _spawn_dummy(kind: TargetKind, point: Vector2, reference: Vector2) -> void:
	var dummy: SandboxDummy = SandboxDummy.new()
	var guard: EnemyArchetype = _catalog.enemy(&"enemy.bulwark") if kind != TargetKind.DUMMY else null
	var facing: Vector2 = point.direction_to(reference)
	if facing == Vector2.ZERO:
		facing = Vector2.LEFT
	dummy.setup(guard, -facing if kind == TargetKind.GUARD_BACK else facing)
	dummy.position = targets.to_local(point)
	targets.add_child(dummy)
	_track(dummy, dummy.health)


func _spawn_enemy(id: StringName, point: Vector2, automatic := false) -> void:
	var enemy: InkEnemy = ENEMY_SCENE.instantiate() as InkEnemy
	var parent := stream_targets if automatic else targets
	enemy.position = parent.to_local(point)
	enemy.setup(_catalog.enemy(id), player, enemy_shots, stream.stage if automatic else 1, config.spawn_variation)
	parent.add_child(enemy)
	if automatic:
		enemy.health.damaged.connect(stream.record_damage)
		enemy.defeated.connect(stream.record_kill)
	else:
		_track(enemy, enemy.health)


func set_streaming(enabled: bool) -> void:
	if editing:
		return
	_disarm()
	stream.active = enabled
	stream.started = stream.started or enabled
	_refresh_stream()
	if enabled:
		_set_notice("四边来敌，每 %d 秒加压至第 %d 档。清场重置。" % [Stream.STAGE_SECONDS, Stream.INTERVALS.size()])
	else:
		_set_notice("已暂停出怪，场上敌人仍会行动。")


func _record_damage_taken(amount: float) -> void:
	stream.record_hit(amount, player.health.current <= 0.0)


func _refresh_stream() -> void:
	var stats := "  %s   强度 %d/%d   场上 %d/%d   击杀 %d   倒下 %d" % [
		InkRules.clock_text(stream.elapsed), stream.stage, Stream.INTERVALS.size(), stream.spawned - stream.kills,
		stream.limit(), stream.kills, stream.defeats]
	var totals := "入场 %d    实伤 %.0f    承伤 %.0f    首次倒下 %s" % [
		stream.spawned, stream.damage, stream.taken,
		InkRules.clock_text(stream.first_defeat) if stream.defeats else "—"]
	tools.sync_stream(stream.active, stream.started, stats, totals)


func _track(target: Node2D, health: HealthComponent) -> void:
	var reading: Reading = Reading.new()
	reading.serial = _next_serial
	_next_serial += 1
	reading.target = target
	_readings[reading.serial] = reading
	health.damaged.connect(_on_hit.bind(reading))
	target.tree_exited.connect(_forget.bind(reading.serial))


func _forget(serial: int) -> void:
	_readings.erase(serial)
	queue_redraw()


func _on_hit(amount: float, reading: Reading) -> void:
	reading.hits += 1
	reading.damage += amount
	var point: Vector2 = reading.target.global_position
	_set_notice("#%02d (%d, %d) · 命中 %d 次 · 实扣 %.1f（本次 %.1f）" % [
		reading.serial, roundi(point.x), roundi(point.y), reading.hits, reading.damage, amount])


func clear_field() -> void:
	if editing:
		return
	_disarm()
	_clear_children(targets)
	_clear_children(stream_targets)
	stream = Stream.new()
	_refresh_stream()
	_clear_children(player_effects)
	_clear_children(enemy_shots)
	for weapon in player.rack.equipped_weapons():
		weapon.reset_attack()
	_next_serial = 1
	_set_notice("已清场，保留武器和黑墨。")
	queue_redraw()


func reset_player() -> void:
	if editing:
		return
	_disarm()
	player.global_position = START
	player.drive = Vector2.ZERO
	player.impulse = Vector2.ZERO
	player.velocity = Vector2.ZERO
	player.facing = 1.0
	player.health.immunity_left = 0.0
	player.flash = 0.0
	_restore_health()
	_set_notice("玩家已回到十字起点；目标保留。")


func _restore_health() -> void:
	player.health.current = player.health.maximum
	_refresh_status()


func _on_player_health_changed(_current: float, _maximum: float) -> void:
	_refresh_status()


func _set_notice(message: String) -> void:
	_notice = message
	_refresh_status()


func _refresh_status() -> void:
	tools.show_summary("%s · 耐久 %.0f/%.0f · %s  |  %s" % [
		player.rack.loadout_summary(true), player.health.current, player.health.maximum,
		"无限试画" if unlimited else "黑墨 %s" % BoardRules.format_ink(ledger.balance), _notice])


func _physics_process(delta: float) -> void:
	if stream.due(delta, stream_targets.get_child_count()):
		_spawn_enemy(stream.enemy_id(stream_targets), stream.entry(player.global_position), true)
	if stream.started and Engine.get_physics_frames() % 6 == 0:
		_refresh_stream()
	if not _readings.is_empty():
		queue_redraw()


func _draw() -> void:
	var start: Vector2 = to_local(START)
	draw_line(start - Vector2(10.0, 0.0), start + Vector2(10.0, 0.0), InkArt.MUTED, 1.0)
	draw_line(start - Vector2(0.0, 10.0), start + Vector2(0.0, 10.0), InkArt.MUTED, 1.0)
	for reading: Reading in _readings.values():
		if not is_instance_valid(reading.target):
			continue
		var point: Vector2 = reading.target.global_position
		var caption: Vector2 = InkRules.clamp_to_arena(point + Vector2(0.0, 38.0), 24.0)
		draw_string(InkType.font(), to_local(caption) - Vector2(69.0, 0.0),
			"#%02d  (%d, %d)" % [reading.serial, roundi(point.x), roundi(point.y)],
			HORIZONTAL_ALIGNMENT_CENTER, 138.0, 12, InkArt.MUTED)
		draw_string(InkType.font(), to_local(caption) - Vector2(69.0, -15.0),
			"%d击 / %.1f伤" % [reading.hits, reading.damage],
			HORIZONTAL_ALIGNMENT_CENTER, 138.0, 13, InkArt.INK)


func _clear_children(parent: Node) -> void:
	for child: Node in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
