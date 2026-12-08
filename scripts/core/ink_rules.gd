class_name InkRules
extends RefCounted

const ARENA: Rect2 = Rect2(24.0, 100.0, 1104.0, 596.0)
const PLAYER_BODY: int = 1 << 0
const ENEMY_BODY: int = 1 << 1
const PLAYER_HIT: int = 1 << 2
const ENEMY_HIT: int = 1 << 3
const PLAYER_HURT: int = 1 << 4
const ENEMY_HURT: int = 1 << 5
const ENEMY_SHOT: int = 1 << 6
const SHIELD: int = 1 << 7
const INK_PICKUP: int = 1 << 8
const MAX_SLOTS: int = 3
const WAVE_SECONDS: float = 30.0
const WAVE_COUNT: int = 6
const RUN_SECONDS: float = WAVE_SECONDS * float(WAVE_COUNT)


static func clamp_to_arena(point: Vector2, margin: float) -> Vector2:
	var inner: Rect2 = ARENA.grow(-margin)
	return point.clamp(inner.position, inner.end)


static func ink_cost(level: int) -> int:
	return mini(8 + level * 2, 22)


static func clock_text(total_seconds: float) -> String:
	var seconds: int = floori(total_seconds + 0.0001)
	return "%02d:%02d" % [floori(float(seconds) / 60.0), seconds % 60]
