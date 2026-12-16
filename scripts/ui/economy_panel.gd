## Panel „Gospodarka”: PKB i jego źródła, inflacja z rozbiciem, sektory, rynek pracy, wykresy.
extends PanelContainer

const Style := preload("res://scripts/ui/style.gd")
const LineChart := preload("res://scripts/ui/line_chart.gd")

signal closed

var _kpis: HBoxContainer
var _growth_box: VBoxContainer
var _infl_box: VBoxContainer
var _sectors: GridContainer
var _chart_growth
var _chart_rates


func _ready() -> void:
	add_theme_stylebox_override("panel", Style.box(Style.BG_SOLID, Style.BORDER, 10, 18))
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	add_child(root)
	var head := HBoxContainer.new()
	root.add_child(head)
	var tt := VBoxContainer.new()
	tt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tt)
	tt.add_child(Style.label("Gospodarka", 22, Style.ACCENT, true))
	tt.add_child(Style.label("Dane: %s i %s. Gospodarka" % [Game.db.country.stats_office, Game.db.country.currency.bank] + " liczy się co tydzień, statystyki co miesiąc.", 13, Style.TEXT_DIM))
	var close := Button.new()
	close.text = "  Zamknij  "
	close.pressed.connect(func(): closed.emit())
	head.add_child(close)
	_kpis = HBoxContainer.new()
	_kpis.add_theme_constant_override("separation", 10)
	root.add_child(_kpis)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 18)
	root.add_child(cols)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 380
	left.add_theme_constant_override("separation", 8)
	cols.add_child(left)
	left.add_child(Style.label("SKĄD WZROST PKB (pkt proc., r/r)", 13, Style.TEXT_DIM, true))
	_growth_box = VBoxContainer.new()
	left.add_child(_growth_box)
	left.add_child(HSeparator.new())
	left.add_child(Style.label("SKĄD INFLACJA (pkt proc.)", 13, Style.TEXT_DIM, true))
	_infl_box = VBoxContainer.new()
	left.add_child(_infl_box)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	cols.add_child(right)
	right.add_child(Style.label("SEKTORY GOSPODARKI", 13, Style.TEXT_DIM, true))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(sc)
	_sectors = GridContainer.new()
	_sectors.columns = 5
	_sectors.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sectors.add_theme_constant_override("h_separation", 18)
	_sectors.add_theme_constant_override("v_separation", 4)
	sc.add_child(_sectors)
	var charts := HBoxContainer.new()
	charts.custom_minimum_size.y = 190
	charts.add_theme_constant_override("separation", 12)
	root.add_child(charts)
	_chart_growth = LineChart.new()
	_chart_growth.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	charts.add_child(_chart_growth)
	_chart_rates = LineChart.new()
	_chart_rates.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	charts.add_child(_chart_rates)
	Game.month_passed.connect(refresh)
	Game.budget_changed.connect(refresh)
	refresh()


func refresh() -> void:
	var sim = Game.sim
	var e: Dictionary = sim.e
	for c in _kpis.get_children():
		c.queue_free()
	_kpi("PKB (rocznie)", Style.bln(e.gdp_nom, 0))
	_kpi("Wzrost PKB r/r", Style.pct(e.growth))
	_kpi("Inflacja r/r", Style.pct(e.infl_yoy))
	_kpi("Bezrobocie", Style.pct(e.unemp))
	_kpi("Przeciętna płaca", Style.num(e.avg_wage, 0) + " " + Game.sim.cur())
	_kpi("Wzrost płac", Style.pct(e.wage_growth))
	_kpi("Stopa " + String(Game.db.country.currency.bank), Style.pct(e.rate, 2))
	if Game.sim.euro:
		_kpi("EUR/USD", Style.num(1.0 / e.eurusd, 4))
	else:
		_kpi(String(Game.db.country.currency.fx_label), Style.num(e.eur, 4))
	_bars(_growth_box, [
		["Konsumpcja", e.contrib.C], ["Inwestycje", e.contrib.I], ["Zakupy państwa", e.contrib.G],
		["Eksport netto", e.contrib.NX], ["Razem (wzrost PKB)", e.growth]], 4.0)
	var p: Dictionary = e.infl_parts
	_bars(_infl_box, [
		["Oczekiwania ludzi", p.expect], ["Popyt (koniunktura)", p.demand], ["Płace ponad wydajność", p.wages],
		["Import i kurs waluty", p.imports], ["Podatki (VAT, akcyza)", p.taxes], ["Inflacja r/r", e.infl_yoy]], 5.0)
	_fill_sectors(sim)
	var h: Array = sim.history
	var labels: Array = []
	var g: Array = []
	var inf: Array = []
	var u: Array = []
	var r: Array = []
	var y: Array = []
	for s in h:
		labels.append(s.label)
		g.append(s.growth)
		inf.append(s.infl)
		u.append(s.unemp)
		r.append(s.rate)
		y.append(s.y10)
	_chart_growth.set_data([
		{"name": "PKB r/r", "color": Style.ACCENT, "values": g},
		{"name": "inflacja", "color": Style.BAD, "values": inf},
		{"name": "bezrobocie", "color": Style.BLUE, "values": u}], labels, "%", "Wzrost, inflacja, bezrobocie (%)")
	_chart_rates.set_data([
		{"name": "stopa " + String(Game.db.country.currency.bank), "color": Style.ACCENT, "values": r},
		{"name": "obligacje 10L", "color": Style.GOOD, "values": y}], labels, "%", "Stopy procentowe (%)")


func _kpi(title: String, value: String) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Style.box(Style.BG_ROW, Color(1, 1, 1, 0.06), 6, 10))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	v.add_child(Style.label(title, 12, Style.TEXT_DIM))
	v.add_child(Style.label(value, 17, Style.TEXT, true))
	_kpis.add_child(p)


func _bars(box: VBoxContainer, rows: Array, scale_max: float) -> void:
	for c in box.get_children():
		c.queue_free()
	for i in range(rows.size()):
		var row := HBoxContainer.new()
		box.add_child(row)
		var last := i == rows.size() - 1
		var nm := Style.label(rows[i][0], 13, Style.TEXT if last else Style.TEXT_DIM, last)
		nm.custom_minimum_size.x = 170
		row.add_child(nm)
		var bar := _Bar.new()
		bar.value = float(rows[i][1])
		bar.max_abs = scale_max
		bar.custom_minimum_size = Vector2(130, 16)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		var v := Style.label(Style.signed(float(rows[i][1]), 2), 13, Style.TEXT, last)
		v.custom_minimum_size.x = 60
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(v)


func _fill_sectors(sim) -> void:
	for c in _sectors.get_children():
		c.queue_free()
	for h in ["Sektor", "Produkcja (mld %s)" % Game.sim.cur(), "Udział", "Zmiana od startu", "Pracujący (tys.)"]:
		_sectors.add_child(Style.label(h, 12, Style.TEXT_DIM))
	var tot: Dictionary = sim.sector_totals()
	var all := 0.0
	for sid in tot:
		all += tot[sid].y
	var rows: Array = []
	for sid in tot:
		rows.append([sid, tot[sid]])
	rows.sort_custom(func(a, b): return a[1].y > b[1].y)
	for r in rows:
		var sid: String = r[0]
		var d: Dictionary = r[1]
		var nm := Style.label(sim.sector_name(sid), 14)
		_sectors.add_child(nm)
		_sectors.add_child(Style.label(Style.num(d.y * sim.e.price, 1), 14))
		_sectors.add_child(Style.label(Style.pct(100.0 * d.y / all), 14, Style.TEXT_DIM))
		var ch: float = 100.0 * (d.y / d.y0 - 1.0)
		_sectors.add_child(Style.label(Style.signed(ch, 1, "%"), 14, Style.GOOD if ch >= 0.0 else Style.BAD))
		_sectors.add_child(Style.label(Style.num(d.jobs, 0), 14, Style.TEXT_DIM))


class _Bar extends Control:
	var value := 0.0
	var max_abs := 4.0

	func _draw() -> void:
		var mid := size.x / 2.0
		draw_rect(Rect2(0, size.y / 2.0 - 1, size.x, 2), Color(1, 1, 1, 0.06))
		draw_line(Vector2(mid, 0), Vector2(mid, size.y), Color(1, 1, 1, 0.25))
		var w := clampf(value / max_abs, -1.0, 1.0) * mid
		var col := Color(0.42, 0.8, 0.55) if value >= 0.0 else Color(0.94, 0.42, 0.38)
		draw_rect(Rect2(mid + minf(w, 0.0), 3, absf(w), size.y - 6), col)
