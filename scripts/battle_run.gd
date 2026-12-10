@abstract
extends Node2D

const ENEMY_SCENE: PackedScene = preload("res://scenes/actors/enemy.tscn")
const PICKUP_SCENE: PackedScene = preload("res://scenes/world/ink_pickup.tscn")

var elapsed: float = 0.0
var wave: int = 1
var kills: int = 0
var finished: bool = false
var _restarting: bool = false
var _shake_left: float = 0.0

@onready var player: InkPlayer = $Player
@onready var enemies: Node2D = $Enemies
@onready var drops: Node2D = $Drops
@onready var shots: Node2D = $Shots
@onready var camera: Camera2D = $Camera
@onready var hud: InkHUD = $UI/HUD
@onready var result: RunResult = $UI/RunResult


func _setup_gameplay() -> bool:
	if not ContentBootstrap.start(get_tree()):
		process_mode = Node.PROCESS_MODE_DISABLED
		return false
	player.hit_feedback.connect(_on_player_hit)
	player.health.died.connect(_finish.bind(false))
	result.restart_requested.connect(_restart)
	return true


func _spawn_enemy_at(id: StringName, point: Vector2, variation: float) -> void:
	var enemy: InkEnemy = ENEMY_SCENE.instantiate() as InkEnemy
	enemy.position = enemies.to_local(point)
	enemy.setup(ContentCatalog.current().enemy(id), player, shots, wave, variation)
	enemy.defeated.connect(_on_enemy_defeated)
	enemies.add_child(enemy)


func _drop_ink(point: Vector2, rare: bool, value: int) -> void:
	var pickup: InkPickup = PICKUP_SCENE.instantiate() as InkPickup
	pickup.position = drops.to_local(point)
	pickup.setup(player, rare, value)
	pickup.collected.connect(_collect_ink)
	drops.add_child(pickup)
	InkSpark.spawn(shots, point, InkArt.VIOLET if rare else InkArt.MUTED, 12.0)


@abstract func _on_enemy_defeated(point: Vector2, definition: EnemyArchetype) -> void
@abstract func _collect_ink(value: int) -> void
@abstract func _finish(won: bool) -> void


func _on_player_hit() -> void:
	_shake_left = 0.19


func _tick_shake(delta: float) -> void:
	_shake_left = maxf(0.0, _shake_left - delta)
	camera.offset = Vector2(sin(_shake_left * 118.0), cos(_shake_left * 171.0)) * (_shake_left * 23.0)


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
