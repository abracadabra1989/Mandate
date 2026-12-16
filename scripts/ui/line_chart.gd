## Prosty wykres liniowy z historii miesięcznej (jedna lub kilka serii).
extends Control

const Style := preload("res://scripts/ui/style.gd")

var series: Array = []   # [{name, color, values: Array[float]}]
var labels: Array = []   # podpisy osi X (np. "01.2020")
var unit := "%"
var title := ""


func set_data(p_series: Array, p_labels: Array, p_unit: String = "%", p_title: String = "") -> void:
	series = p_series
	labels = p_labels
	unit = p_unit
	title = p_title
	queue_redraw()


func _draw() -> void:
	var f := Style.font()
	var r := Rect2(Vector2(44, 22), size - Vector2(56, 44))
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.025))
	if title != "":
		draw_string(Style.font_bold(), Vector2(8, 15), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Style.TEXT_DIM)
	var lo := INF
	var hi := -INF
	var n := 0
	for s in series:
		for v in s.values:
			lo = minf(lo, v)
			hi = maxf(hi, v)
		n = maxi(n, s.values.size())
	if n < 2:
		draw_string(f, r.get_center() - Vector2(60, 0), "Za mało danych", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Style.TEXT_DIM)
		return
	if hi - lo < 0.5:
		var mid := (hi + lo) / 2.0
		lo = mid - 0.25
		hi = mid + 0.25
	var pad := (hi - lo) * 0.1
	lo -= pad
	hi += pad
	for k in range(5):
		var v := lo + (hi - lo) * k / 4.0
		var y := r.end.y - r.size.y * k / 4.0
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(1, 1, 1, 0.06))
		draw_string(f, Vector2(2, y + 4), Style.num(v, 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Style.TEXT_DIM)
	if lo < 0.0 and hi > 0.0:
		var y0 := r.end.y - r.size.y * (0.0 - lo) / (hi - lo)
		draw_line(Vector2(r.position.x, y0), Vector2(r.end.x, y0), Color(1, 1, 1, 0.2))
	var step := maxi(1, n / 6)
	for i in range(0, n, step):
		if i < labels.size():
			var x := r.position.x + r.size.x * i / float(n - 1)
			draw_string(f, Vector2(x - 18, size.y - 6), labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Style.TEXT_DIM)
	var ly := 15.0
	var lx := size.x - 8.0
	for s in series:
		var pts := PackedVector2Array()
		var vals: Array = s.values
		for i in range(vals.size()):
			var x := r.position.x + r.size.x * i / float(n - 1)
			var y := r.end.y - r.size.y * (float(vals[i]) - lo) / (hi - lo)
			pts.append(Vector2(x, y))
		draw_polyline(pts, s.color, 2.0, true)
		if pts.size() > 0:
			draw_circle(pts[pts.size() - 1], 3.0, s.color)
		var nm: String = s.name
		var w := f.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		lx -= w
		draw_string(f, Vector2(lx, ly), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, s.color)
		lx -= 14.0
