## Napisy i ikony na mapie, rysowane w przestrzeni ekranu (ostry tekst przy każdym przybliżeniu):
## nazwy krajów, województw, miasta i ikony specjalizacji regionów (kopalnie, fabryki, pola, porty...).
extends Node2D

const Style := preload("res://scripts/ui/style.gd")

var map  # MapView


func setup(p_map) -> void:
	map = p_map
	map.camera_changed.connect(queue_redraw)
	Game.month_passed.connect(queue_redraw)


func _draw() -> void:
	if map == null:
		return
	var z: float = map.camera.zoom.x
	var vp := get_viewport_rect()
	var f := Style.font_bold()
	var fr := Style.font()
	# Kraje: wielkie, rozstrzelone nazwy jak na mapach strategicznych.
	for id in map.countries:
		var c: Dictionary = map.countries[id]
		if id == Game.country_id and z > 2.2:
			continue
		var lm: float = c.label_min
		if lm > 1.5 + z * 2.2:
			continue
		var pos: Vector2 = map.world_to_screen(Vector2(c.label[0], c.label[1]))
		if not vp.grow(100).has_point(pos):
			continue
		var size := int(clampf(9.0 + z * 4.0 - (lm - 2.0) * 1.3, 9.0, 26.0))
		var text := _spaced(String(c.name).to_upper())
		var col := Color(0.12, 0.1, 0.09, 0.62) if id != Game.country_id else Color(0.25, 0.05, 0.05, 0.75)
		_text_center(f, pos, text, size, col)
	# Województwa
	if z > 2.2:
		for p in map.provinces:
			if p.country != Game.country_id:
				continue
			var pos: Vector2 = map.world_to_screen(p.center)
			if not vp.grow(60).has_point(pos):
				continue
			var size := int(clampf(7.0 + z * 1.6, 10.0, 18.0))
			_text_center(f, pos + Vector2(0, -6), String(p.name).to_upper(), size, Color(0.15, 0.04, 0.04, 0.78), Color(1, 0.95, 0.9, 0.25))
			_draw_icons(p, pos + Vector2(0, 12), z)
	# Miasta
	for c in map.cities:
		var pol: bool = c.country == Game.country_id
		if pol and z < 4.5 and not c.capital:
			continue
		if not pol and (z < 1.2 or not c.capital):
			continue
		if pol and int(c.pop) < 250000 and z < 5.0 and not c.capital:
			continue
		var pos: Vector2 = map.world_to_screen(Vector2(c.pos[0], c.pos[1]))
		if not vp.has_point(pos):
			continue
		var r := 3.4 if c.capital else 2.4
		draw_circle(pos, r + 1.2, Color(0.1, 0.08, 0.07, 0.85))
		draw_circle(pos, r, Color(0.98, 0.95, 0.88) if not c.capital else Style.ACCENT)
		var size := 12 if c.capital else 11
		_text(fr, pos + Vector2(6, 4), c.name, size, Color(0.08, 0.07, 0.06, 0.9), Color(1, 0.97, 0.9, 0.35))


func _draw_icons(p: Dictionary, pos: Vector2, z: float) -> void:
	var sim = Game.sim
	var pr: Dictionary = sim.province(p.id)
	if pr.is_empty():
		return
	var n := 3 if map.mode == map.Mode.SPECIALIZATION else 2
	var top: Array = sim.top_sectors(pr, n)
	var r := clampf(6.0 + z * 0.9, 8.0, 13.0)
	var x0 := pos.x - (top.size() - 1) * (r * 2.3) / 2.0
	for i in range(top.size()):
		var c := Vector2(x0 + i * r * 2.3, pos.y + r * 0.4)
		draw_circle(c, r + 1.5, Color(0.08, 0.07, 0.06, 0.8))
		draw_circle(c, r, map.SECTOR_COLORS.get(top[i], Color.GRAY).lightened(0.1))
		_glyph(top[i], c, r * 0.62)


## Proste symbole sektorów rysowane wektorowo.
func _glyph(sid: String, c: Vector2, s: float) -> void:
	var ink := Color(0.08, 0.07, 0.06, 0.92)
	var w := maxf(1.4, s * 0.2)
	match sid:
		"gor":  # kilof
			draw_line(c + Vector2(-s * 0.7, s * 0.8), c + Vector2(s * 0.5, -s * 0.4), Color(0.95, 0.9, 0.8), w + 0.4)
			draw_arc(c + Vector2(s * 0.15, s * 0.1), s * 0.95, -PI * 0.92, -PI * 0.08, 8, Color(0.95, 0.9, 0.8), w + 0.4)
		"ene":  # błyskawica
			draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.2, -s), c + Vector2(-s * 0.55, s * 0.15),
				c + Vector2(-s * 0.05, s * 0.15), c + Vector2(-s * 0.25, s), c + Vector2(s * 0.55, -s * 0.2),
				c + Vector2(s * 0.05, -s * 0.2)]), ink)
		"cie", "lek":  # fabryka
			var base := PackedVector2Array([c + Vector2(-s, s * 0.8), c + Vector2(-s, -s * 0.1), c + Vector2(-s * 0.4, s * 0.25),
				c + Vector2(-s * 0.4, -s * 0.1), c + Vector2(s * 0.2, s * 0.25), c + Vector2(s * 0.2, -s * 0.9),
				c + Vector2(s * 0.6, -s * 0.9), c + Vector2(s * 0.6, s * 0.8)])
			draw_colored_polygon(base, ink)
		"mot":  # auto
			draw_rect(Rect2(c + Vector2(-s, -s * 0.15), Vector2(s * 2.0, s * 0.6)), ink)
			draw_rect(Rect2(c + Vector2(-s * 0.5, -s * 0.6), Vector2(s * 1.0, s * 0.5)), ink)
			draw_circle(c + Vector2(-s * 0.5, s * 0.5), s * 0.28, ink)
			draw_circle(c + Vector2(s * 0.5, s * 0.5), s * 0.28, ink)
		"zbr":  # tarcza
			draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.8, -s * 0.8), c + Vector2(s * 0.8, -s * 0.8),
				c + Vector2(s * 0.7, s * 0.2), c + Vector2(0, s), c + Vector2(-s * 0.7, s * 0.2)]), ink)
		"rol":  # kłos
			draw_line(c + Vector2(0, s), c + Vector2(0, -s), ink, w)
			for k in range(3):
				var y := -s * 0.6 + k * s * 0.5
				draw_line(c + Vector2(0, y + s * 0.3), c + Vector2(-s * 0.5, y), ink, w)
				draw_line(c + Vector2(0, y + s * 0.3), c + Vector2(s * 0.5, y), ink, w)
		"tra":  # kotwica
			draw_line(c + Vector2(0, -s * 0.8), c + Vector2(0, s * 0.8), ink, w)
			draw_line(c + Vector2(-s * 0.45, -s * 0.4), c + Vector2(s * 0.45, -s * 0.4), ink, w)
			draw_arc(c + Vector2(0, s * 0.1), s * 0.75, PI * 0.15, PI * 0.85, 8, ink, w)
			draw_circle(c + Vector2(0, -s * 0.85), s * 0.2, ink)
		"fin":  # moneta
			draw_arc(c, s * 0.85, 0, TAU, 16, ink, w)
			draw_string(Style.font_bold(), c + Vector2(-s * 0.55, s * 0.38), Game.sim.cur(), HORIZONTAL_ALIGNMENT_LEFT, -1, int(s * 1.05), ink)
		"usl":  # laptop
			draw_rect(Rect2(c + Vector2(-s * 0.7, -s * 0.7), Vector2(s * 1.4, s * 1.0)), ink, false, w)
			draw_line(c + Vector2(-s, s * 0.55), c + Vector2(s, s * 0.55), ink, w + 0.5)
		"tur":  # słońce
			draw_circle(c, s * 0.42, ink)
			for k in range(8):
				var a := k * TAU / 8.0
				draw_line(c + Vector2.from_angle(a) * s * 0.62, c + Vector2.from_angle(a) * s * 0.98, ink, w * 0.8)
		"han":  # torba
			draw_rect(Rect2(c + Vector2(-s * 0.7, -s * 0.3), Vector2(s * 1.4, s * 1.1)), ink)
			draw_arc(c + Vector2(0, -s * 0.3), s * 0.4, PI, TAU, 8, ink, w)
		"bud":  # dźwig
			draw_line(c + Vector2(-s * 0.3, s), c + Vector2(-s * 0.3, -s * 0.8), ink, w)
			draw_line(c + Vector2(-s * 0.8, -s * 0.8), c + Vector2(s * 0.9, -s * 0.8), ink, w)
			draw_line(c + Vector2(s * 0.7, -s * 0.8), c + Vector2(s * 0.7, s * 0.1), ink, w * 0.7)
		_:
			draw_circle(c, s * 0.4, ink)


func _spaced(t: String) -> String:
	var out := ""
	for i in range(t.length()):
		out += t[i]
		if i < t.length() - 1:
			out += " " if t[i] != " " else "  "
	return out


func _text_center(f: Font, pos: Vector2, text: String, size: int, col: Color, halo: Color = Color(1, 1, 1, 0.0)) -> void:
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_text(f, pos - Vector2(w / 2.0, -size * 0.35), text, size, col, halo)


func _text(f: Font, pos: Vector2, text: String, size: int, col: Color, halo: Color = Color(1, 1, 1, 0.0)) -> void:
	if halo.a > 0.0:
		draw_string_outline(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, halo)
	draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
