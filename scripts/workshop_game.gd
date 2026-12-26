class_name WorkshopGame
extends "res://scripts/battle_run.gd"

enum Phase { BATTLE, RECOVERY, WORKSHOP, FINISHED }

const CLOCK_EPSILON: float = 0.00001
const BlueprintBook = preload("res://scripts/blueprints/blueprint_book.gd")

var blueprint_path := BlueprintBook.PROFILE
var blueprints: BlueprintBook
var _notice: Label
var _notice_left := 0.0
var phase: Phase = Phase.BATTLE
var config: WorkshopSliceConfig
var ledger: WorkshopLedger
var combat_weapon: WorkshopWeapon:
	get:
		return player.rack.main_hand
var wave_elapsed: float = 0.0
var _recovery_left: float = 0.0
var _next_spawn: int = 0
var _ending_battle: bool = false

@onready var editor: FreeWorkshop = $UI/FreeWorkshop


func _ready() -> void:
	if not _setup_gameplay():
		return
	config = ContentCatalog.current().workshop_slice()
	ledger = WorkshopLedger.new(config.board, config.starter_from, config.starter_to)
	blueprints = BlueprintBook.new(config.board, blueprint_path)
	blueprints.discovered.connect(_discovered)
	blueprints.save_failed.connect(_notify)
	editor.blueprints = blueprints
	_notice = Label.new()
	_notice.theme = InkType.theme()
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.add_theme_color_override(&"font_color", InkArt.TEAL)
	_notice.add_theme_stylebox_override(&"normal", InkType.box(InkArt.PAPER, InkArt.TEAL))
	$UI.add_child(_notice)
	_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_notice.offset_left = -220
	_notice.offset_right = 220
	_notice.offset_top = 98
	_notice.offset_bottom = 134
	_notice.hide()
	editor.departure_requested.connect(_depart)
	player.rack.mount(player, WorkshopAttack.resolve(config, ledger.recognize(), ledger.strokes()), shots)
	_watch_equipped()
	hud.workshop_total = config.waves.size()
	_refresh_hud()


func _physics_process(delta: float) -> void:
	if _notice_left > 0.0:
		_notice_left -= delta
		if _notice_left <= 0.0:
			_notice.hide()
	match phase:
		Phase.BATTLE:
			_battle(delta)
		Phase.RECOVERY:
			_recovery_left = maxf(0.0, _recovery_left - delta)
			if _recovery_left <= CLOCK_EPSILON or drops.get_child_count() == 0:
				_finish_recovery()
		_:
			return
	_tick_shake(delta)
	_refresh_hud()


func _battle(delta: float) -> void:
	if _ending_battle:
		return
	var current: WorkshopSliceConfig.Wave = config.waves[wave - 1]
	var next_time: float = minf(wave_elapsed + delta, current.seconds)
	if current.seconds - next_time <= CLOCK_EPSILON:
		next_time = current.seconds
	elapsed += next_time - wave_elapsed
	wave_elapsed = next_time
	while _next_spawn < current.spawns.size() and current.spawns[_next_spawn].at_s <= wave_elapsed + CLOCK_EPSILON:
		var entry: WorkshopSliceConfig.Spawn = current.spawns[_next_spawn]
		_next_spawn += 1
		_spawn_enemy_at(entry.enemy_id, _entry_point(entry), config.spawn_variation)
	if wave_elapsed >= current.seconds:
		_ending_battle = true
		# A lethal hit later in this physics frame wins over the wave clear.
		_finish_battle.call_deferred(wave)


func _entry_point(entry: WorkshopSliceConfig.Spawn) -> Vector2:
	var inner: Rect2 = InkRules.ARENA.grow(-27.0)
	var x: float = lerpf(inner.position.x, inner.end.x, entry.lane)
	var y: float = lerpf(inner.position.y, inner.end.y, entry.lane)
	match entry.side:
		&"left":
			return Vector2(inner.position.x, y)
		&"right":
			return Vector2(inner.end.x, y)
		&"top":
			return Vector2(x, inner.position.y)
		_:
			return Vector2(x, inner.end.y)


func _on_enemy_defeated(point: Vector2, definition: EnemyArchetype) -> void:
	if phase != Phase.BATTLE:
		return
	kills += 1
	_drop_ink(point, false, definition.plain_value)


func _collect_ink(value: int) -> void:
	if phase == Phase.BATTLE or phase == Phase.RECOVERY:
		ledger.credit(value * BoardRules.CENTI_PER_INK)
		_refresh_hud()


func _finish_battle(expected_wave: int) -> void:
	if phase != Phase.BATTLE or expected_wave != wave or finished:
		return
	phase = Phase.RECOVERY
	for weapon in player.rack.equipped_weapons():
		weapon.set_physics_process(false)
		weapon.reset_attack()
	_remove_children(enemies)
	_remove_children(shots)
	_recovery_left = config.recovery_s
	if drops.get_child_count() == 0 or _recovery_left <= CLOCK_EPSILON:
		_finish_recovery()
	_refresh_hud()


func _finish_recovery() -> void:
	if phase != Phase.RECOVERY or finished:
		return
	_remove_children(drops)
	ledger.credit(config.waves[wave - 1].clear_ink * BoardRules.CENTI_PER_INK)
	if wave == config.waves.size():
		_finish(true)
		return
	phase = Phase.WORKSHOP
	_notice.hide()
	camera.offset = Vector2.ZERO
	_shake_left = 0.0
	get_tree().paused = true
	editor.open(ledger, config, wave + 1, combat_weapon.attack)
	_refresh_hud()


func _depart(draft: WorkshopDraft) -> void:
	if phase != Phase.WORKSHOP or finished:
		return
	var committed: WorkshopLedger.Quote = ledger.commit(draft)
	if not committed.committed:
		editor.show_issue(committed.error)
		return
	player.rack.set_loadout(player, editor.equipped_attacks(draft), shots)
	_watch_equipped()
	wave += 1
	wave_elapsed = 0.0
	_next_spawn = 0
	_ending_battle = false
	phase = Phase.BATTLE
	player.health.heal(config.between_wave_heal)
	for weapon in player.rack.equipped_weapons():
		weapon.set_physics_process(true)
	editor.close()
	get_tree().paused = false
	_refresh_hud()


func _watch_equipped() -> void:
	for weapon in player.rack.equipped_weapons():
		var source := weapon.attack
		if source.blueprint_id.is_empty() or blueprints.knows(source.blueprint_id):
			continue
		if not source.effective_use.is_connected(_record_effect):
			source.effective_use.connect(_record_effect)


func _record_effect(source: WorkshopAttack) -> void:
	if phase != Phase.BATTLE or finished:
		return
	for weapon in player.rack.equipped_weapons():
		if weapon.attack == source:
			source.effective_use.disconnect(_record_effect)
			blueprints.record(source.blueprint_id)
			return


func _discovered(id: StringName) -> void:
	if phase == Phase.BATTLE:
		var prefix := "已解锁图纸  ·  "
		if _notice.visible and _notice.text.begins_with(prefix):
			prefix = _notice.text + "、"
		_notify(prefix + config.profile(blueprints.rules[id].form).title)


func _notify(message: String) -> void:
	if phase == Phase.BATTLE:
		_notice.text = message
		_notice.show()
		_notice_left = 2.4


func _refresh_hud() -> void:
	if ledger == null:
		return
	hud.workshop_time = _recovery_left if phase == Phase.RECOVERY else maxf(0.0, config.waves[wave - 1].seconds - wave_elapsed)
	match phase:
		Phase.BATTLE:
			var prefix := "本波剩余  /  " if player.rack.off_hand == null else ""
			hud.workshop_status = prefix + player.rack.loadout_summary()
		Phase.RECOVERY:
			hud.workshop_status = "安全回收：走近墨滴"
		Phase.WORKSHOP:
			hud.workshop_status = "波间自由画板"
		Phase.FINISHED:
			hud.workshop_status = "本局结束"
	hud.sync(player.health.current, player.health.maximum, ledger.balance,
		config.board.structure_cost(Vector2i.ZERO, Vector2i.RIGHT), elapsed, wave, kills, ledger.purchases)


func _finish(won: bool) -> void:
	if finished:
		return
	finished = true
	phase = Phase.FINISHED
	_notice.hide()
	if not blueprints.issue.is_empty():
		blueprints.retry()
	ledger.discard()
	editor.close()
	camera.offset = Vector2.ZERO
	get_tree().paused = true
	_refresh_hud()
	result.present(won, elapsed, kills, ledger.purchases, config.waves.size())


func _remove_children(parent: Node) -> void:
	for child: Node in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
