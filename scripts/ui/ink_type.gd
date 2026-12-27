class_name InkType
extends RefCounted

static var _font: SystemFont
static var _theme: Theme


static func font() -> Font:
	if _font == null:
		_font = SystemFont.new()
		_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "PingFang SC", "WenQuanYi Zen Hei", "SimHei", "DengXian"])
		_font.allow_system_fallback = true
	return _font


static func box(fill: Color, edge: Color, thickness: int = 1, corner: int = 7) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(thickness)
	style.set_corner_radius_all(corner)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	return style


static func theme() -> Theme:
	if _theme == null:
		_theme = Theme.new()
		_theme.default_font = font()
		_theme.default_font_size = 16
		_theme.set_color(&"font_color", &"Label", InkArt.INK)
		# The engine's translucent tooltip otherwise inherits our dark label ink.
		_theme.set_stylebox(&"panel", &"TooltipPanel", box(InkArt.PAPER, InkArt.INK, 1, 5))
		_theme.set_color(&"font_color", &"TooltipLabel", InkArt.INK)
		_theme.set_color(&"font_color", &"Button", InkArt.INK)
		_theme.set_color(&"font_hover_color", &"Button", InkArt.INK)
		_theme.set_color(&"font_pressed_color", &"Button", InkArt.INK)
		_theme.set_color(&"font_focus_color", &"Button", InkArt.INK)
		_theme.set_color(&"font_disabled_color", &"Button", InkArt.MUTED)
		_theme.set_stylebox(&"normal", &"Button", box(Color("#fffaf0"), Color("#c8bea5")))
		_theme.set_stylebox(&"hover", &"Button", box(Color("#e8f1e5"), InkArt.TEAL, 2))
		_theme.set_stylebox(&"pressed", &"Button", box(Color("#d4e5d6"), InkArt.TEAL, 2))
		_theme.set_stylebox(&"disabled", &"Button", box(Color("#eee9db"), Color("#dad1bb")))
		var focus: StyleBoxFlat = box(Color.TRANSPARENT, InkArt.TEAL, 2)
		_theme.set_stylebox(&"focus", &"Button", focus)
		_theme.set_stylebox(&"panel", &"Panel", box(Color("#fdf9ec"), InkArt.INK, 2, 12))
	return _theme


static func wrap(text: String, font_size: int, width: float, max_lines: int = 4) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	var current: String = ""
	for index: int in range(text.length()):
		var candidate: String = current + text[index]
		if not current.is_empty() and font().get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x > width:
			lines.append(current)
			current = text[index]
		else:
			current = candidate
		if lines.size() == max_lines:
			return lines
	if not current.is_empty():
		lines.append(current)
	return lines
