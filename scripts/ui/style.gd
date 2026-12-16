## Wygląd interfejsu: kolory, czcionki, motyw. Nowoczesny, spokojny, ciemny granat z akcentem złota.
extends RefCounted

const BG := Color(0.075, 0.105, 0.145, 0.95)
const BG_SOLID := Color(0.075, 0.105, 0.145)
const BG_LIGHT := Color(0.12, 0.165, 0.22, 0.97)
const BG_ROW := Color(1, 1, 1, 0.035)
const BORDER := Color(0.27, 0.34, 0.42, 0.9)
const TEXT := Color(0.91, 0.93, 0.95)
const TEXT_DIM := Color(0.6, 0.66, 0.73)
const ACCENT := Color(0.89, 0.76, 0.48)
const GOOD := Color(0.42, 0.8, 0.55)
const WARN := Color(0.95, 0.78, 0.35)
const BAD := Color(0.94, 0.42, 0.38)
const BLUE := Color(0.45, 0.68, 0.92)

const SimScript := preload("res://scripts/sim/sim.gd")
const FONT_PATH := "res://assets/fonts/Inter.ttf"

static var _font: Font
static var _font_bold: Font
static var _theme: Theme


static func font() -> Font:
	if _font == null:
		var base: FontFile = load(FONT_PATH)
		var f := FontVariation.new()
		f.base_font = base
		f.variation_opentype = {"wght": 420}
		_font = f
	return _font


static func font_bold() -> Font:
	if _font_bold == null:
		var base: FontFile = load(FONT_PATH)
		var f := FontVariation.new()
		f.base_font = base
		f.variation_opentype = {"wght": 650}
		_font_bold = f
	return _font_bold


static func box(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 6, pad: int = 10, bw: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw if border.a > 0.0 else 0)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.7
	s.content_margin_bottom = pad * 0.7
	s.anti_aliasing = true
	return s


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 15
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("panel", "PanelContainer", box(BG, BORDER, 8, 12))
	t.set_stylebox("panel", "TooltipPanel", box(Color(0.05, 0.075, 0.1, 0.98), ACCENT.darkened(0.3), 6, 10))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font("font", "TooltipLabel", font())
	t.set_font_size("font_size", "TooltipLabel", 14)
	var b_norm := box(Color(0.14, 0.19, 0.25), BORDER, 6, 10)
	var b_hover := box(Color(0.19, 0.25, 0.32), ACCENT.darkened(0.2), 6, 10)
	var b_press := box(Color(0.24, 0.21, 0.13), ACCENT, 6, 10)
	var b_dis := box(Color(0.1, 0.13, 0.17), Color(0.2, 0.24, 0.29), 6, 10)
	t.set_stylebox("normal", "Button", b_norm)
	t.set_stylebox("hover", "Button", b_hover)
	t.set_stylebox("pressed", "Button", b_press)
	t.set_stylebox("hover_pressed", "Button", b_press)
	t.set_stylebox("disabled", "Button", b_dis)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", ACCENT)
	t.set_color("font_hover_pressed_color", "Button", ACCENT)
	t.set_color("font_disabled_color", "Button", Color(0.42, 0.47, 0.53))
	t.set_stylebox("normal", "LineEdit", box(Color(0.06, 0.085, 0.115), BORDER, 4, 6))
	t.set_stylebox("focus", "LineEdit", box(Color(0.06, 0.085, 0.115), ACCENT, 4, 6))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	t.set_stylebox("separator", "HSeparator", _line())
	t.set_constant("separation", "HSeparator", 10)
	t.set_stylebox("grabber_area", "HSlider", box(ACCENT.darkened(0.25), Color(0, 0, 0, 0), 3, 0))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(ACCENT, Color(0, 0, 0, 0), 3, 0))
	t.set_stylebox("slider", "HSlider", box(Color(0.2, 0.25, 0.31), Color(0, 0, 0, 0), 3, 0))
	t.set_stylebox("panel", "TabContainer", box(BG_LIGHT, BORDER, 6, 12))
	t.set_stylebox("tab_selected", "TabContainer", box(BG_LIGHT, ACCENT.darkened(0.2), 6, 10))
	t.set_stylebox("tab_unselected", "TabContainer", box(Color(0.1, 0.13, 0.17), BORDER, 6, 10))
	t.set_stylebox("tab_hovered", "TabContainer", box(Color(0.15, 0.19, 0.24), BORDER, 6, 10))
	t.set_color("font_selected_color", "TabContainer", ACCENT)
	t.set_color("font_unselected_color", "TabContainer", TEXT_DIM)
	t.set_color("font_hovered_color", "TabContainer", TEXT)
	t.set_stylebox("panel", "CheckBox", StyleBoxEmpty.new())
	_theme = t
	return t


static func _line() -> StyleBoxLine:
	var l := StyleBoxLine.new()
	l.color = Color(1, 1, 1, 0.08)
	l.thickness = 1
	return l


static func label(text: String, size: int = 15, color: Color = TEXT, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if bold:
		l.add_theme_font_override("font", font_bold())
	return l


## Liczba po polsku: przecinek dziesiętny, spacje co trzy cyfry.
static func num(v: float, decimals: int = 1) -> String:
	var neg := v < 0.0
	var s := ("%." + str(decimals) + "f") % absf(v)
	var parts := s.split(".")
	var ip: String = parts[0]
	var grouped := ""
	var c := 0
	for i in range(ip.length() - 1, -1, -1):
		grouped = ip[i] + grouped
		c += 1
		if c % 3 == 0 and i > 0:
			grouped = " " + grouped
	var out := grouped
	if parts.size() > 1:
		out += "," + parts[1]
	return ("−" if neg else "") + out


static func pct(v: float, decimals: int = 1) -> String:
	return num(v, decimals) + "%"


## Kwota w mld waluty kraju gracza (zł, €).
static func bln(v: float, decimals: int = 1) -> String:
	return num(v, decimals) + " mld " + SimScript.money


static func signed(v: float, decimals: int = 1, suffix: String = "") -> String:
	return ("+" if v >= 0.0 else "") + num(v, decimals) + suffix


## Kolor skali: 0 = dobry (zielony), 1 = zły (czerwony), przez żółty.
static func scale_color(t: float) -> Color:
	t = clampf(t, 0.0, 1.0)
	if t < 0.5:
		return GOOD.lerp(WARN, t * 2.0)
	return WARN.lerp(BAD, (t - 0.5) * 2.0)
