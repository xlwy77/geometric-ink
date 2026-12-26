extends RefCounted
## One repeatable sandbox run. Pausing freezes the spawn clock only.
## Health events continue to count while the last enemies are being cleared.

const STAGE_SECONDS := 15.0
const INTERVALS := [1.12, 0.97, 0.83, 0.72, 0.61, 0.52, 0.44, 0.36]
const SAFE_DISTANCE := 235.0
const MAX_SNIPERS := 3
const MAX_BULWARKS := 5

var active := false
var started := false
var elapsed := 0.0
var stage := 1
var spawned := 0
var kills := 0
var damage := 0.0
var taken := 0.0
var defeats := 0
var first_defeat := -1.0
var _until_next := 0.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 3701


func limit() -> int:
	return 8 + 4 * stage


func due(delta: float, count: int) -> bool:
	if not active:
		return false
	elapsed += delta
	stage = mini(1 + floori((elapsed + 0.00001) / STAGE_SECONDS), INTERVALS.size())
	# No spawn debt at the cap. Refill one vacancy, never a backlog.
	_until_next -= delta
	if count >= limit():
		_until_next = maxf(0.0, _until_next)
		return false
	if _until_next > 0.00001:
		return false
	_until_next += INTERVALS[stage - 1]
	spawned += 1
	return true


func enemy_id(live: Node2D) -> StringName:
	var want_sniper := stage >= 2 and spawned % 11 == 0
	var want_bulwark := stage >= 3 and spawned % 13 == 0
	if want_sniper or want_bulwark:
		var snipers := 0
		var bulwarks := 0
		for enemy: InkEnemy in live.get_children():
			if enemy.kind == InkEnemy.Kind.SNIPER:
				snipers += 1
			elif enemy.kind == InkEnemy.Kind.BULWARK:
				bulwarks += 1
		if want_sniper and snipers < MAX_SNIPERS:
			return &"enemy.sniper"
		if want_bulwark and bulwarks < MAX_BULWARKS:
			return &"enemy.bulwark"
	return &"enemy.dot"


func entry(player: Vector2) -> Vector2:
	var bounds := InkRules.ARENA.grow(-27.0)
	var lane := _rng.randf_range(0.06, 0.94)
	var side := _rng.randi_range(0, 3)
	var point := bounds.position
	if side < 2:
		point.y += bounds.size.y * lane
		if side == 1:
			point.x = bounds.end.x
	else:
		point.x += bounds.size.x * lane
		if side == 3:
			point.y = bounds.end.y
	# Mirror instead of re-rolling so different routes keep the same later draws.
	if point.distance_to(player) < SAFE_DISTANCE:
		point = bounds.get_center() * 2.0 - point
	return point


func record_damage(amount: float) -> void:
	damage += amount


func record_kill(_point: Vector2, _definition: EnemyArchetype) -> void:
	kills += 1


func record_hit(amount: float, fatal: bool) -> void:
	if not started:
		return
	taken += amount
	if fatal:
		if defeats == 0:
			first_defeat = elapsed
		defeats += 1
