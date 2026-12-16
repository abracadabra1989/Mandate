## Stylizowany portret polityka (bez zdjęć): sylwetka na tle w kolorze partii i inicjały.
extends Control

const Style := preload("res://scripts/ui/style.gd")

var color := Color(0.5, 0.55, 0.6)
var initials := ""
var seed_value := 0


func setup(p_color: Color, name: String) -> void:
	color = p_color
	var parts := name.split(" ")
	initials = ""
	for p in parts:
		if p.length() > 0:
			initials += p[0]
	seed_value = abs(hash(name))
	queue_redraw()


func _draw() -> void:
	var r := minf(size.x, size.y) / 2.0
	var c := size / 2.0
	draw_circle(c, r, color.darkened(0.35))
	draw_circle(c, r - 2.0, color.darkened(0.1))
	# Sylwetka: ramiona i głowa, odcień zależny od osoby.
	var tone := Color(0.93, 0.86, 0.78).darkened(float(seed_value % 5) * 0.04)
	var suit := Color(0.12, 0.14, 0.18) if seed_value % 3 != 0 else Color(0.22, 0.24, 0.3)
	var pts := PackedVector2Array()
	for i in range(17):
		var a := PI + PI * i / 16.0
		pts.append(c + Vector2(cos(a) * r * 0.72, r * 0.98 + sin(a) * r * 0.62))
	draw_colored_polygon(pts, suit)
	draw_circle(c + Vector2(0, -r * 0.12), r * 0.34, tone)
	var hair := Color(0.18, 0.14, 0.1).lightened(float(seed_value % 7) * 0.08)
	draw_arc(c + Vector2(0, -r * 0.16), r * 0.34, PI * 1.05, PI * 1.95, 12, hair, r * 0.16)
	if r > 18.0:
		var f := Style.font_bold()
		var fs := int(r * 0.42)
		var w := f.get_string_size(initials, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(f, Vector2(c.x - w / 2.0, size.y - 3), initials, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(0, 0, 0, 0.6))
		draw_string(f, Vector2(c.x - w / 2.0, size.y - 3), initials, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
