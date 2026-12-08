class_name WorkshopGame
extends InkGame

enum Phase { BATTLE, RECOVERY, WORKSHOP, FINISHED }

const CLOCK_EPSILON: float = 0.00001
var phase: Phase = Phase.BATTLE
var config: WorkshopSliceConfig
var ledger: WorkshopLedger
var combat_weapon: WorkshopWeapon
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
	workshop.process_mode = Node.PROCESS_MODE_DISABLED
	editor.departure_requested.connect(_depart)
	combat_weapon = WorkshopWeapon.new()
	player.rack.add_child(combat_weapon)
	combat_weapon.equip(config, ledger.recognize(), ledger.strokes(), shots)
	hud.workshop_total = config.waves.size()
	_refresh_hud()


func _physics_process(delta: float) -> void:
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
		var kind: InkEnemy.Kind = EnemyArchetype.MVP_IDS.find(entry.enemy_id) as InkEnemy.Kind
		_spawn_enemy_at(kind, _entry_point(entry), config.spawn_variation)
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


func _on_enemy_defeated(point: Vector2, kind: InkEnemy.Kind) -> void:
	if phase != Phase.BATTLE:
		return
	kills += 1
	var drop: InkPickup = PICKUP_SCENE.instantiate() as InkPickup
	drop.position = drops.to_local(point)
	drop.setup(player, false, _enemy_configs[kind].plain_value)
	drop.collected.connect(_collect_ink)
	drops.add_child(drop)
	InkSpark.spawn(shots, point, InkArt.MUTED, 12.0)


func _collect_ink(value: int) -> void:
	if phase == Phase.BATTLE or phase == Phase.RECOVERY:
		ledger.credit(value * BoardRules.CENTI_PER_INK)
		_refresh_hud()


func _finish_battle(expected_wave: int) -> void:
	if phase != Phase.BATTLE or expected_wave != wave or finished:
		return
	phase = Phase.RECOVERY
	combat_weapon.set_physics_process(false)
	combat_weapon.reset_attack()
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
	var resolved: WorkshopAttack = editor.attack_for(draft)
	if resolved != null:
		combat_weapon.equip_attack(resolved, shots)
	else:
		combat_weapon.equip(config, committed.match_result, ledger.strokes(), shots)
	wave += 1
	wave_elapsed = 0.0
	_next_spawn = 0
	_ending_battle = false
	phase = Phase.BATTLE
	player.health.heal(config.between_wave_heal)
	combat_weapon.set_physics_process(true)
	editor.close()
	get_tree().paused = false
	_refresh_hud()


func _refresh_hud() -> void:
	if ledger == null:
		return
	ink = ledger.balance
	level = ledger.purchases
	hud.workshop_time = _recovery_left if phase == Phase.RECOVERY else maxf(0.0, config.waves[wave - 1].seconds - wave_elapsed)
	match phase:
		Phase.BATTLE:
			hud.workshop_status = "本波剩余  /  " + combat_weapon.attack.title
		Phase.RECOVERY:
			hud.workshop_status = "安全回收：走近墨滴"
		Phase.WORKSHOP:
			hud.workshop_status = "波间自由画板"
		Phase.FINISHED:
			hud.workshop_status = "本局结束"
	hud.sync(player.health.current, player.health.maximum, ink,
		config.board.structure_cost(Vector2i.ZERO, Vector2i.RIGHT), elapsed, wave, kills, level)


func _finish(won: bool) -> void:
	if finished:
		return
	finished = true
	phase = Phase.FINISHED
	ledger.discard()
	editor.close()
	camera.offset = Vector2.ZERO
	get_tree().paused = true
	_refresh_hud()
	result.present(won, elapsed, kills, level, config.waves.size())


func _remove_children(parent: Node) -> void:
	for child: Node in parent.get_children():
		parent.remove_child(child)
		child.queue_free()
