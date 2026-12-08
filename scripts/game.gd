class_name InkGame
extends Node2D

const ENEMY_SCENE: PackedScene = preload("res://scenes/actors/enemy.tscn")
const PICKUP_SCENE: PackedScene = preload("res://scenes/world/ink_pickup.tscn")
const MAX_ACTIVE_ENEMIES: int = 78

var elapsed: float = 0.0
var wave: int = 1
var ink: int = 0
var level: int = 0
var kills: int = 0
var finished: bool = false
var _workshop_scheduled: bool = false
var _restarting: bool = false
var _spawn_left: float = 0.15
var _spawned: int = 0
var _shake_left: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _enemy_configs: Array[EnemyArchetype] = []

@onready var player: InkPlayer = $Player
@onready var enemies: Node2D = $Enemies
@onready var drops: Node2D = $Drops
@onready var shots: Node2D = $Shots
@onready var camera: Camera2D = $Camera
@onready var hud: InkHUD = $UI/HUD
@onready var workshop: UpgradeBoard = $UI/UpgradeBoard
@onready var result: RunResult = $UI/RunResult


func _ready() -> void:
	if not _setup_gameplay():
		return
	player.rack.add_slot()
	workshop.chosen.connect(_on_upgrade_chosen)
	_refresh_hud()


func _setup_gameplay() -> bool:
	if ContentCatalog.current() == null:
		process_mode = Node.PROCESS_MODE_DISABLED
		return false
	for id: StringName in EnemyArchetype.MVP_IDS:
		_enemy_configs.append(ContentCatalog.current().enemy(id))
	_rng.randomize()
	player.rack.shots = shots
	player.hit_feedback.connect(_on_player_hit)
	player.health.died.connect(_finish.bind(false))
	result.restart_requested.connect(_restart)
	return true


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


func _select_enemy() -> InkEnemy.Kind:
	if _spawned == 11:
		return InkEnemy.Kind.SNIPER
	if _spawned == 23:
		return InkEnemy.Kind.BULWARK
	var roll: float = _rng.randf()
	if elapsed >= 19.0 and roll < minf(0.12 + float(wave - 1) * 0.027, 0.28):
		return InkEnemy.Kind.BULWARK
	if elapsed >= 9.0 and roll > maxf(0.80 - float(wave - 1) * 0.027, 0.63):
		return InkEnemy.Kind.SNIPER
	return InkEnemy.Kind.DOT


func _spawn_enemy(kind: InkEnemy.Kind) -> void:
	_spawn_enemy_at(kind, _spawn_position(), _rng.randf())


func _spawn_enemy_at(kind: InkEnemy.Kind, point: Vector2, variation: float) -> void:
	var enemy: InkEnemy = ENEMY_SCENE.instantiate() as InkEnemy
	enemy.position = enemies.to_local(point)
	enemy.setup(kind, player, shots, wave, variation, _enemy_configs[kind])
	enemy.defeated.connect(_on_enemy_defeated)
	enemies.add_child(enemy)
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


func _on_enemy_defeated(point: Vector2, kind: InkEnemy.Kind) -> void:
	kills += 1
	var definition: EnemyArchetype = _enemy_configs[kind]
	var rare: bool = _rng.randf() < definition.rare_chance
	var pickup: InkPickup = PICKUP_SCENE.instantiate() as InkPickup
	pickup.position = drops.to_local(point)
	pickup.setup(player, rare, definition.rare_value if rare else definition.plain_value)
	pickup.collected.connect(_collect_ink)
	drops.add_child(pickup)
	InkSpark.spawn(shots, point, InkArt.VIOLET if rare else InkArt.MUTED, 12.0)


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


func _on_player_hit() -> void:
	_shake_left = 0.19


func _tick_shake(delta: float) -> void:
	_shake_left = maxf(0.0, _shake_left - delta)
	camera.offset = Vector2(sin(_shake_left * 118.0), cos(_shake_left * 171.0)) * (_shake_left * 23.0)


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


func _restart() -> void:
	if _restarting:
		return
	_restarting = true
	_reload.call_deferred()


func _reload() -> void:
	get_tree().paused = false
	var status: Error = get_tree().reload_current_scene()
	if status != OK:
		_restarting = false
		get_tree().paused = true
		push_error("无法重新加载主场景：%s" % error_string(status))
