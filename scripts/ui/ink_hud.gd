class_name InkHUD
extends Control

var hp: float = 100.0
var max_hp: float = 100.0
var ink: int = 0
var ink_target: int = 8
var elapsed: float = 0.0
var wave: int = 1
var kills: int = 0
var level: int = 0
var workshop_total: int = 0
var workshop_time: float = 0.0
var workshop_status: String = ""
var inkhouse_trial := false


func sync(new_hp: float, new_max_hp: float, new_ink: int, new_target: int, new_elapsed: float, new_wave: int, new_kills: int, new_level: int) -> void:
	hp = new_hp
	max_hp = new_max_hp
	ink = new_ink
	ink_target = new_target
	elapsed = new_elapsed
	wave = new_wave
	kills = new_kills
	level = new_level
	queue_redraw()


func _bar(point: Vector2, width: float, ratio: float, color: Color) -> void:
	var bar: Rect2 = Rect2(point, Vector2(width, 10.0))
	draw_rect(bar, Color("#dbd3bc"))
	draw_rect(Rect2(point, Vector2(width * clampf(ratio, 0.0, 1.0), 10.0)), color)
	draw_rect(bar, Color("#bcb197"), false, 1.0, true)


func _draw() -> void:
	var font: Font = InkType.font()
	draw_rect(Rect2(24.0, 17.0, 1104.0, 70.0), Color("#fcf8ed"))
	draw_rect(Rect2(24.0, 17.0, 1104.0, 70.0), Color("#c4b895"), false, 1.5, true)
	draw_string(font, Vector2(43.0, 50.0), "几何墨迹", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 24, InkArt.INK)
	var slice: bool = workshop_total > 0
	var mode := "四波试笔" if slice else "草稿 01"
	draw_string(font, Vector2(45.0, 73.0), ("墨屋试炼" if inkhouse_trial else mode) + "  /  WASD 移动", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, InkArt.MUTED)
	draw_string(font, Vector2(240.0, 48.0), "纸张耐久  %d / %d" % [ceili(hp), ceili(max_hp)], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, InkArt.INK)
	var ink_text: String = "墨水  %d / %d  ·  描线 %d" % [ink, ink_target, level]
	if slice:
		ink_text = "黑墨  %s  ·  直连一格 %s" % [BoardRules.format_ink(ink), BoardRules.format_ink(ink_target)]
	draw_string(font, Vector2(475.0, 48.0), ink_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, InkArt.INK)
	_bar(Vector2(241.0, 60.0), 191.0, hp / maxf(max_hp, 1.0), InkArt.RED)
	_bar(Vector2(476.0, 60.0), 201.0, float(ink) / float(maxi(ink_target, 1)), InkArt.TEAL)
	draw_string(font, Vector2(735.0, 49.0), "波次 %d / %d" % [wave, workshop_total if slice else InkRules.WAVE_COUNT], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 18, InkArt.INK)
	draw_string(font, Vector2(735.0, 72.0), "击败 %d" % kills, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, InkArt.MUTED)
	draw_string(font, Vector2(905.0, 52.0), InkRules.clock_text(ceilf(workshop_time) if slice else elapsed), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 24, InkArt.INK)
	if slice and workshop_status.contains("\n"):
		draw_multiline_string(font, Vector2(905, 65), workshop_status, HORIZONTAL_ALIGNMENT_LEFT, 222, 11, 2, InkArt.MUTED)
	else:
		draw_string(font, Vector2(905.0, 73.0), workshop_status if slice else "目标 " + InkRules.clock_text(InkRules.RUN_SECONDS), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, InkArt.MUTED)
	if elapsed < 9.0:
		var alpha: float = clampf((9.0 - elapsed) * 0.6, 0.0, 1.0)
		var hint: Rect2 = Rect2(304.0, 646.0, 544.0, 35.0)
		draw_rect(hint, Color(InkArt.PAPER, 0.92 * alpha))
		var tip: String = "移动与收墨  ·  自动攻击  ·  每波之间自由作画" if slice else "攻击自动触发  ·  靠近墨滴收集  ·  墨水装满就能描线"
		if inkhouse_trial:
			tip = "单波试炼  ·  移动建屋，绕屋引敌  ·  每座墨屋挡一弹" if "墨屋" in workshop_status else "单波试炼  ·  移动躲避追兵，留意狙击红线"
		draw_string(font, Vector2(hint.position.x, 669.0), tip, HORIZONTAL_ALIGNMENT_CENTER, hint.size.x, 15, Color(InkArt.MUTED, alpha))
