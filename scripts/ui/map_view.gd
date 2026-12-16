## Mapa świata: morze, prowincje (regiony krajów grywalnych + kraje świata), granice, kamera i wybór myszą.
## Etykiety i ikony rysuje osobno MapOverlay (w przestrzeni ekranu, żeby tekst był ostry).
extends Node2D

const Style := preload("res://scripts/ui/style.gd")

signal province_selected(id: String)
signal province_hovered(id: String)
signal camera_changed

enum Mode { POLITICAL, GDP_PC, UNEMPLOYMENT, SPECIALIZATION }

const MODE_NAMES := ["Polityczna", "PKB na osobę", "Bezrobocie", "Specjalizacja"]
const ZOOM_MIN := 0.22
const ZOOM_MAX := 24.0

# Stonowane kolory krajów (Natural Earth MAPCOLOR9 1..9).
const PALETTE := [
	Color(0.62, 0.57, 0.47), Color(0.55, 0.62, 0.5), Color(0.66, 0.53, 0.45), Color(0.52, 0.58, 0.64),
	Color(0.68, 0.62, 0.43), Color(0.58, 0.52, 0.6), Color(0.5, 0.61, 0.58), Color(0.66, 0.58, 0.52),
	Color(0.6, 0.6, 0.48),
]
const POLAND_COLOR := Color(0.72, 0.38, 0.37)
const SECTOR_COLORS := {
	"rol": Color(0.62, 0.74, 0.36), "gor": Color(0.35, 0.33, 0.34), "ene": Color(0.95, 0.78, 0.3),
	"cie": Color(0.55, 0.42, 0.36), "lek": Color(0.78, 0.55, 0.62), "mot": Color(0.42, 0.55, 0.78),
	"zbr": Color(0.45, 0.5, 0.36), "bud": Color(0.82, 0.6, 0.35), "han": Color(0.9, 0.5, 0.3),
	"tra": Color(0.3, 0.62, 0.7), "fin": Color(0.36, 0.42, 0.7), "usl": Color(0.55, 0.45, 0.8),
	"tur": Color(0.35, 0.72, 0.6), "pub": Color(0.6, 0.6, 0.6),
}

const LAND_SHADER := """
shader_type canvas_item;
varying vec2 wpos;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) { float v = 0.0; float a = 0.5; for (int i = 0; i < 4; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; } return v; }
void vertex() { wpos = VERTEX; }
void fragment() {
	float n = fbm(wpos * 0.035);
	float d = fbm(wpos * 0.4);
	COLOR.rgb *= 0.86 + 0.2 * n + 0.06 * d;
}
"""

const SEA_SHADER := """
shader_type canvas_item;
uniform vec2 world_size;
varying vec2 wpos;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) { float v = 0.0; float a = 0.5; for (int i = 0; i < 5; i++) { v += a * noise(p); p *= 2.0; a *= 0.5; } return v; }
void vertex() { wpos = VERTEX; }
void fragment() {
	float lat = wpos.y / world_size.y;
	vec3 deep = vec3(0.105, 0.2, 0.285);
	vec3 shallow = vec3(0.17, 0.31, 0.39);
	float n = fbm(wpos * 0.01 + vec2(3.0, 7.0));
	float w = fbm(wpos * vec2(0.09, 0.2));
	vec3 c = mix(deep, shallow, 0.35 + 0.5 * n);
	c *= 0.93 + 0.1 * w;
	c = mix(c, vec3(0.2, 0.26, 0.31), smoothstep(0.75, 1.0, abs(lat - 0.45) * 1.6));
	COLOR = vec4(c, 1.0);
}
"""

var mode: int = Mode.POLITICAL
var provinces: Array = []          # {id, country, name, rings: [PackedVector2Array], bbox, nodes: [Polygon2D], center}
var by_id := {}
var countries := {}
var lines := {}
var cities: Array = []
var world_size := Vector2.ZERO
var selected := ""
var hovered := ""
var camera: Camera2D
var _lines_node: Node2D
var _sel_node: Node2D
var _dragging := false
var _drag_moved := 0.0
var _last_zoom := 0.0


func _ready() -> void:
	build(Game.db.map)


func build(map: Dictionary) -> void:
	world_size = Vector2(map.size[0], map.size[1])
	for c in map.countries:
		countries[c.id] = c
	cities = map.cities
	for k in map.lines:
		var arr: Array = []
		for flat in map.lines[k]:
			var pts := PackedVector2Array()
			for i in range(0, flat.size(), 2):
				pts.append(Vector2(flat[i], flat[i + 1]))
			if pts.size() >= 2:
				arr.append(pts)
		lines[k] = arr
	var sea := Polygon2D.new()
	var pad := 4000.0
	sea.polygon = PackedVector2Array([Vector2(-pad, -pad), Vector2(world_size.x + pad, -pad),
		Vector2(world_size.x + pad, world_size.y + pad), Vector2(-pad, world_size.y + pad)])
	var sea_mat := ShaderMaterial.new()
	var sea_sh := Shader.new()
	sea_sh.code = SEA_SHADER
	sea_mat.shader = sea_sh
	sea_mat.set_shader_parameter("world_size", world_size)
	sea.material = sea_mat
	add_child(sea)
	var land_mat := ShaderMaterial.new()
	var land_sh := Shader.new()
	land_sh.code = LAND_SHADER
	land_mat.shader = land_sh
	var land := Node2D.new()
	land.name = "Land"
	add_child(land)
	for p in map.provinces:
		var rings: Array = []
		var nodes: Array = []
		var bbox := Rect2()
		var first := true
		for flat in p.polys:
			var pts := PackedVector2Array()
			for i in range(0, flat.size(), 2):
				pts.append(Vector2(flat[i], flat[i + 1]))
			if Geometry2D.triangulate_polygon(pts).is_empty():
				continue
			rings.append(pts)
			var r := Rect2(pts[0], Vector2.ZERO)
			for v in pts:
				r = r.expand(v)
			bbox = r if first else bbox.merge(r)
			first = false
			var poly := Polygon2D.new()
			poly.polygon = pts
			poly.material = land_mat
			poly.antialiased = false
			land.add_child(poly)
			nodes.append(poly)
		if rings.is_empty():
			continue
		var center: Vector2 = bbox.get_center()
		if p.has("center"):
			center = Vector2(p.center[0], p.center[1])
		var pr := {"id": p.id, "country": p.country, "name": p.name, "rings": rings, "bbox": bbox,
			"nodes": nodes, "center": center}
		by_id[p.id] = provinces.size()
		provinces.append(pr)
	_lines_node = Node2D.new()
	_lines_node.draw.connect(_draw_lines)
	add_child(_lines_node)
	_sel_node = Node2D.new()
	_sel_node.draw.connect(_draw_selection)
	add_child(_sel_node)
	camera = Camera2D.new()
	add_child(camera)
	camera.make_current()
	focus_home()
	recolor()


func focus_home() -> void:
	var r := Rect2()
	var first := true
	for p in provinces:
		if p.country == Game.country_id:
			r = p.bbox if first else r.merge(p.bbox)
			first = false
	camera.position = r.get_center() + Vector2(10, 0)
	camera.zoom = Vector2.ONE * 3.0
	_on_camera_moved()


func set_mode(m: int) -> void:
	mode = m
	recolor()


func recolor() -> void:
	var sim = Game.sim
	for p in provinces:
		var c := province_color(p, sim)
		if p.id == hovered:
			c = c.lightened(0.14)
		for n in p.nodes:
			n.color = c
	_sel_node.queue_redraw()


func province_color(p: Dictionary, sim) -> Color:
	var base: Color
	if p.country == Game.country_id:
		var h := float(hash(p.id) % 100) / 100.0
		base = POLAND_COLOR.lightened(0.03 + 0.07 * h)
	else:
		var ci: int = int(countries[p.country].color) if countries.has(p.country) else 1
		base = PALETTE[(ci - 1) % PALETTE.size()]
	if mode == Mode.POLITICAL or p.country != Game.country_id:
		if mode != Mode.POLITICAL:
			var g := base.get_luminance()
			return Color(g, g, g).lerp(base, 0.25).darkened(0.25)
		return base
	var pr: Dictionary = sim.province(p.id)
	if pr.is_empty():
		return base
	match mode:
		Mode.GDP_PC:
			# Względem średniej kraju, żeby skala pasowała do każdej waluty.
			var v: float = sim.province_gdp_pc(pr) / (sim.e.gdp_nom / float(sim.db.economy.macro.population))
			var t := clampf((v - 0.6) / 1.25, 0.0, 1.0)
			return Color(0.25, 0.3, 0.42).lerp(Color(0.95, 0.83, 0.45), pow(t, 0.7))
		Mode.UNEMPLOYMENT:
			return Style.scale_color((pr.unemp - 2.5) / 7.0).darkened(0.1)
		Mode.SPECIALIZATION:
			var top: Array = sim.top_sectors(pr, 1)
			return SECTOR_COLORS.get(top[0], base) if top.size() > 0 else base
	return base


# ---------------------------------------------------------------- rysowanie granic

func _draw_lines() -> void:
	var z := camera.zoom.x
	var n := _lines_node
	for pts in lines.coast:
		n.draw_polyline(pts, Color(0.08, 0.13, 0.17, 0.75), 1.3 / z, true)
	for pts in lines.province:
		n.draw_polyline(pts, Color(0.3, 0.1, 0.1, 0.6), 1.0 / z, true)
	for pts in lines.country:
		n.draw_polyline(pts, Color(0.12, 0.1, 0.09, 0.9), 1.7 / z, true)


func _draw_selection() -> void:
	var z := camera.zoom.x
	for id in [hovered, selected]:
		if id == "" or not by_id.has(id):
			continue
		var p: Dictionary = provinces[by_id[id]]
		var col := Style.ACCENT if id == selected else Color(1, 1, 1, 0.55)
		var w := (2.6 if id == selected else 1.6) / z
		for ring in p.rings:
			var closed: PackedVector2Array = ring.duplicate()
			closed.append(ring[0])
			_sel_node.draw_polyline(closed, col, w, true)


func _view_rect() -> Rect2:
	var vs := get_viewport_rect().size / camera.zoom
	return Rect2(camera.position - vs / 2.0, vs)


# ---------------------------------------------------------------- kamera i mysz

func _on_camera_moved() -> void:
	var lim_x := world_size.x
	camera.position.x = clampf(camera.position.x, 0.0, lim_x)
	camera.position.y = clampf(camera.position.y, 0.0, world_size.y)
	if absf(camera.zoom.x - _last_zoom) > 0.0001:
		_last_zoom = camera.zoom.x
		_lines_node.queue_redraw()
		_sel_node.queue_redraw()
	camera_changed.emit()


func world_to_screen(p: Vector2) -> Vector2:
	return (p - camera.position) * camera.zoom + get_viewport_rect().size / 2.0


func screen_to_world(p: Vector2) -> Vector2:
	return (p - get_viewport_rect().size / 2.0) / camera.zoom + camera.position


func zoom_at(screen_pos: Vector2, factor: float) -> void:
	var before := screen_to_world(screen_pos)
	var z := clampf(camera.zoom.x * factor, ZOOM_MIN, ZOOM_MAX)
	camera.zoom = Vector2(z, z)
	var after := screen_to_world(screen_pos)
	camera.position += before - after
	_on_camera_moved()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_at(mb.position, 1.15)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_at(mb.position, 1.0 / 1.15)
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if mb.pressed:
				_dragging = true
				_drag_moved = 0.0
			else:
				_dragging = false
				if mb.button_index == MOUSE_BUTTON_LEFT and _drag_moved < 6.0:
					select(pick(screen_to_world(mb.position)))
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			_drag_moved += mm.relative.length()
			if _drag_moved >= 6.0:
				camera.position -= mm.relative / camera.zoom
				_on_camera_moved()
		var h := pick(screen_to_world(mm.position))
		if h != hovered:
			hovered = h
			recolor()
			province_hovered.emit(h)


func _process(delta: float) -> void:
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		v.x -= 1
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		v.x += 1
	if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
		v.y -= 1
	if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
		v.y += 1
	if v != Vector2.ZERO:
		camera.position += v.normalized() * 700.0 * delta / camera.zoom.x
		_on_camera_moved()


func pick(world: Vector2) -> String:
	# Najpierw województwa (mniejsze), potem kraje.
	for p in provinces:
		if not p.bbox.has_point(world):
			continue
		for ring in p.rings:
			if Geometry2D.is_point_in_polygon(world, ring):
				return p.id
	return ""


func select(id: String) -> void:
	selected = id
	_sel_node.queue_redraw()
	province_selected.emit(id)


func province_info(id: String) -> Dictionary:
	return provinces[by_id[id]] if by_id.has(id) else {}
