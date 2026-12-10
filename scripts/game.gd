class_name InkGame
extends "res://scripts/battle_run.gd"

const MAX_ACTIVE_ENEMIES: int = 78

var ink: int = 0
var level: int = 0
var _workshop_scheduled: bool = false
var _spawn_left: float = 0.15
var _spawned: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

@onready var workshop: UpgradeBoard = $UI/UpgradeBoard


func _ready() -> void:
	if not _setup_gameplay():
		return
	_rng.randomize()
	player.rack.shots = shots
	player.rack.add_slot()
	workshop.chosen.connect(_on_upgrade_chosen)
	_refresh_hud()


func _physics_process(delta: float) -> void:
	if finished:
		return
	elapsed = minf(elapsed + delta, InkRules.RUN_SECONDS)
	var new_wave: int = mini(1 + floori(elapsed / InkRules.WAVE_SECONDS), InkRules.WAVE_COUNT)
	if new_wave != wave:
		wave = new_wave
		player.health.heal(7.0)
	if elapsed >= InkRules.RUN_SECONDS - 0.0001:
		elapsed = InkRules.RUN_SECONDS
		_finish(true)
		return
	_spawn_left -= delta
	if _spawn_left <= 0.0:
		if enemies.get_child_count() < MAX_ACTIVE_ENEMIES:
			_spawn_enemy(_select_enemy())
		_spawn_left = maxf(0.28, 0.83 - float(wave - 1) * 0.093)
	_tick_shake(delta)
	_refresh_hud()


func _select_enemy() -> StringName:
	if _spawned == 11:
		return &"enemy.sniper"
	if _spawned == 23:
		return &"enemy.bulwark"
	var roll: float = _rng.randf()
	if elapsed >= 19.0 and roll < minf(0.12 + float(wave - 1) * 0.027, 0.28):
		return &"enemy.bulwark"
	if elapsed >= 9.0 and roll > maxf(0.80 - float(wave - 1) * 0.027, 0.63):
		return &"enemy.sniper"
	return &"enemy.dot"


func _spawn_enemy(id: StringName) -> void:
	_spawn_enemy_at(id, _spawn_position(), _rng.randf())
	_spawned += 1


func _spawn_position() -> Vector2:
	var inner: Rect2 = InkRules.ARENA.grow(-27.0)
	var best: Vector2 = inner.position
	for _attempt: int in range(5):
		var horizontal: float = _rng.randf_range(inner.position.x, inner.end.x)
		var vertical: float = _rng.randf_range(inner.position.y, inner.end.y)
		var edge: int = _rng.randi_range(0, 3)
		var point: Vector2
		match edge:
			0:
				point = Vector2(horizontal, inner.position.y)
			1:
				point = Vector2(inner.end.x, vertical)
			2:
				point = Vector2(horizontal, inner.end.y)
			_:
				point = Vector2(inner.position.x, vertical)
		if point.distance_to(player.global_position) > 226.0:
			return point
		if point.distance_squared_to(player.global_position) > best.distance_squared_to(player.global_position):
			best = point
	return best


func _on_enemy_defeated(point: Vector2, definition: EnemyArchetype) -> void:
	kills += 1
	var rare: bool = _rng.randf() < definition.rare_chance
	_drop_ink(point, rare, definition.rare_value if rare else definition.plain_value)


func _collect_ink(value: int) -> void:
	if finished:
		return
	ink += value
	_refresh_hud()
	_schedule_workshop()


func _schedule_workshop() -> void:
	if not _workshop_scheduled and not finished and not workshop.visible and ink >= InkRules.ink_cost(level):
		_workshop_scheduled = true
		_open_workshop.call_deferred()


func _open_workshop() -> void:
	_workshop_scheduled = false
	if finished or workshop.visible or ink < InkRules.ink_cost(level):
		return
	camera.offset = Vector2.ZERO
	get_tree().paused = true
	workshop.open(player.rack.slots, level, InkRules.ink_cost(level))


func _on_upgrade_chosen(choice: UpgradeBoard.Choice, slot: int, shape: WeaponRecipe) -> void:
	if finished or not workshop.visible or ink < InkRules.ink_cost(level):
		return
	if slot < 0 or slot >= player.rack.slots.size():
		return
	var weapon: InkWeapon = player.rack.slots[slot]
	match choice:
		UpgradeBoard.Choice.THICKEN:
			weapon.thicken()
		UpgradeBoard.Choice.EXTEND:
			weapon.extend_strokes()
		UpgradeBoard.Choice.PARALLEL:
			weapon.add_parallel()
		UpgradeBoard.Choice.ADD_SLOT:
			if player.rack.add_slot() == null:
				return
		UpgradeBoard.Choice.STROKE:
			if not RecipeBook.FORMULAS.has(shape) or not weapon.add_structural_stroke(shape):
				return
	ink -= InkRules.ink_cost(level)
	level += 1
	workshop.hide()
	get_tree().paused = false
	_refresh_hud()
	_schedule_workshop()


func _refresh_hud() -> void:
	hud.sync(player.health.current, player.health.maximum, ink, InkRules.ink_cost(level), elapsed, wave, kills, level)


func _finish(won: bool) -> void:
	if finished:
		return
	finished = true
	workshop.hide()
	camera.offset = Vector2.ZERO
	_refresh_hud()
	get_tree().paused = true
	result.present(won, elapsed, kills, level)
