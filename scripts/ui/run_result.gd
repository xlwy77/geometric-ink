class_name RunResult
extends Control

signal restart_requested

@onready var heading: Label = $Sheet/Heading
@onready var stats: Label = $Sheet/Stats
@onready var hint: Label = $Sheet/Hint
@onready var restart_button: Button = $Sheet/Restart


func _ready() -> void:
	theme = InkType.theme()
	heading.add_theme_font_size_override(&"font_size", 33)
	hint.add_theme_color_override(&"font_color", InkArt.MUTED)
	restart_button.pressed.connect(_request_restart)


func present(won: bool, elapsed: float, kills: int, level: int, workshop_waves: int = 0) -> void:
	heading.text = "草稿完成" if won else "纸面已破损"
	stats.text = "%s  存活     %d  击败     %d  描线" % [InkRules.clock_text(elapsed), kills, level]
	if workshop_waves > 0:
		heading.text = "试笔完成" if won else "纸面已破损"
		hint.text = "守住了 %d 波。下一页试试不同画法和走位。" % workshop_waves if won else "再试一页：可以保留折角，也可以画成三角。"
	else:
		hint.text = "守住了 %d 波。下一页试试另一条闭合路线。" % InkRules.WAVE_COUNT if won else "墨水和武器从头开始；试试更早添一个画框。"
	show()
	restart_button.grab_focus()


func _request_restart() -> void:
	restart_requested.emit()
