## Główny widok: mapa na środku, górny pasek wskaźników z czasem, lewe menu resortów,
## panel regionu po prawej, pasek wiadomości i tryby mapy na dole.
extends Node

const Style := preload("res://scripts/ui/style.gd")
const MapView := preload("res://scripts/ui/map_view.gd")
const MapOverlay := preload("res://scripts/ui/map_overlay.gd")
const BudgetPanel := preload("res://scripts/ui/budget_panel.gd")
const EconomyPanel := preload("res://scripts/ui/economy_panel.gd")
const CabinetScreen := preload("res://scripts/ui/cabinet_screen.gd")
const ParliamentPanel := preload("res://scripts/ui/parliament_panel.gd")
const Politics := preload("res://scripts/sim/politics.gd")
const Cal := preload("res://scripts/sim/calendar.gd")
const Budget := preload("res://scripts/sim/budget.gd")

const MINISTRIES := [
	["economy", "Gospodarka", true], ["budget", "Budżet i finanse", true],
	["nbp", "Bank centralny", false], ["energy", "Energia", false], ["trade", "Handel", false],
	["society", "Społeczeństwo", false], ["parliament", "Parlament", true], ["cabinet", "Rząd", true],
	["media", "Media i sondaże", false], ["diplomacy", "Dyplomacja", false], ["army", "Wojsko", false],
	["services", "Służby", false],
]

var map
var overlay
var ui: Control
var _date_label: Label
var _speed_btns: Array = []
var _pause_btn: Button
var _kpi := {}
var _prov_panel: PanelContainer
var _prov_box: VBoxContainer
var _news_label: RichTextLabel
var _mode_btns: Array = []
var _modal: Control
var _modal_panel: Control
var _menu_btns := {}


func _ready() -> void:
	map = MapView.new()
	map.name = "Map"
	add_child(map)
	var ol := CanvasLayer.new()
	ol.layer = 1
	add_child(ol)
	overlay = MapOverlay.new()
	ol.add_child(overlay)
	overlay.setup(map)
	var ul := CanvasLayer.new()
	ul.layer = 2
	add_child(ul)
	ui = Control.new()
	ui.theme = Style.theme()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ul.add_child(ui)
	_build_top_bar()
	_build_left_menu()
	_build_province_panel()
	_build_bottom()
	map.province_selected.connect(_on_province_selected)
	Game.day_passed.connect(_update_date)
	Game.month_passed.connect(_on_month)
	Game.speed_changed.connect(_on_speed)
	Game.news_added.connect(_update_news)
	Game.budget_changed.connect(_update_kpis)
	Game.government_changed.connect(_update_kpis)
	_update_date()
	_update_kpis()
	_update_news()
	_on_speed(Game.speed, Game.paused)
	if not Game.sim.pol.formed:
		_show_cabinet_formation()


var _formation: Control


func _show_cabinet_formation() -> void:
	_formation = CabinetScreen.new()
	_formation.set_anchors_preset(Control.PRESET_FULL_RECT)
	_formation.offset_left = 40
	_formation.offset_top = 74
	_formation.offset_right = -40
	_formation.offset_bottom = -56
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(dim)
	ui.add_child(_formation)
	_formation.country_chosen.connect(switch_country)
	_formation.sworn_in.connect(func():
		_formation.queue_free()
		dim.queue_free()
		_formation = null
		_update_kpis())


## Nowa gra w innym kraju: nowe dane i świeży widok (stary znika z całym interfejsem).
func switch_country(cid: String) -> void:
	if cid == Game.country_id:
		return
	Game.set_country(cid)
	var n: Node = get_script().new()
	n.name = name
	var parent := get_parent()
	queue_free()
	parent.add_child.call_deferred(n)


# ---------------------------------------------------------------- górny pasek

func _build_top_bar() -> void:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Style.box(Style.BG, Style.BORDER, 0, 10, 0))
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.custom_minimum_size.y = 62
	ui.add_child(bar)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	bar.add_child(h)
	var logo := VBoxContainer.new()
	logo.add_theme_constant_override("separation", -2)
	logo.custom_minimum_size.x = 150
	h.add_child(logo)
	logo.add_child(Style.label("MANDATE", 20, Style.ACCENT, true))
	var flag := HBoxContainer.new()
	logo.add_child(flag)
	var fl := _Flag.new()
	fl.custom_minimum_size = Vector2(22, 14)
	fl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	flag.add_child(fl)
	flag.add_child(Style.label(String(Game.db.country.name_full), 12, Style.TEXT_DIM))
	h.add_child(_vsep())
	var kpis := [
		["gdp", "PKB r/r"], ["infl", "Inflacja"], ["unemp", "Bezrobocie"], ["deficit", "Saldo / PKB"],
		["debt", "Dług / PKB"], ["rate", "Stopa " + String(Game.db.country.currency.bank)],
		[ "eur", String(Game.db.country.currency.fx_label)], ["y10", "Obligacje 10L"],
		["support", "Poparcie rządu"], ["election", "Do wyborów"],
	]
	for k in kpis:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", -1)
		box.custom_minimum_size.x = 92
		box.mouse_filter = Control.MOUSE_FILTER_STOP
		h.add_child(box)
		box.add_child(Style.label(k[1], 11, Style.TEXT_DIM))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		box.add_child(row)
		var v := Style.label("", 17, Style.TEXT, true)
		row.add_child(v)
		var d := Style.label("", 11, Style.TEXT_DIM)
		d.size_flags_vertical = Control.SIZE_SHRINK_END
		row.add_child(d)
		_kpi[k[0]] = {"box": box, "value": v, "delta": d}
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(spacer)
	h.add_child(_vsep())
	var time := VBoxContainer.new()
	time.add_theme_constant_override("separation", 2)
	h.add_child(time)
	_date_label = Style.label("", 16, Style.TEXT, true)
	_date_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	time.add_child(_date_label)
	var ctr := HBoxContainer.new()
	ctr.add_theme_constant_override("separation", 3)
	time.add_child(ctr)
	_pause_btn = Button.new()
	_pause_btn.custom_minimum_size = Vector2(70, 24)
	_pause_btn.add_theme_font_size_override("font_size", 12)
	_pause_btn.tooltip_text = "Pauza / wznów (spacja)"
	_pause_btn.pressed.connect(Game.toggle_pause)
	ctr.add_child(_pause_btn)
	for i in range(5):
		var b := Button.new()
		b.text = str(i + 1)
		b.custom_minimum_size = Vector2(30, 24)
		b.add_theme_font_size_override("font_size", 12)
		b.tooltip_text = "Prędkość %d (klawisz %d)" % [i + 1, i + 1]
		var s := i + 1
		b.pressed.connect(func():
			Game.set_speed(s)
			Game.set_paused(false))
		ctr.add_child(b)
		_speed_btns.append(b)


func _vsep() -> Control:
	var s := VSeparator.new()
	s.add_theme_stylebox_override("separator", Style.box(Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), 0, 0))
	s.custom_minimum_size.x = 10
	return s


func _set_kpi(id: String, value: String, delta: String, delta_col: Color, tip: String, col: Color = Style.TEXT) -> void:
	var k: Dictionary = _kpi[id]
	k.value.text = value
	k.value.add_theme_color_override("font_color", col)
	k.delta.text = delta
	k.delta.add_theme_color_override("font_color", delta_col)
	k.box.tooltip_text = tip


func _update_kpis() -> void:
	var sim = Game.sim
	var e: Dictionary = sim.e
	var h: Array = sim.history
	var prev: Dictionary = h[h.size() - 2] if h.size() >= 2 else h[h.size() - 1]
	var c: Dictionary = e.contrib
	_set_kpi("gdp", Style.pct(e.growth), _arrow(e.growth - prev.growth), _dcol(e.growth - prev.growth, false),
		"Wzrost PKB rok do roku: %s\nPKB: %s rocznie\n\nCo go napędza (pkt proc.):\n  konsumpcja  %s\n  inwestycje  %s\n  zakupy państwa  %s\n  eksport netto  %s" % [
			Style.pct(e.growth), Style.bln(e.gdp_nom, 0), Style.signed(c.C, 2), Style.signed(c.I, 2), Style.signed(c.G, 2), Style.signed(c.NX, 2)])
	var p: Dictionary = e.infl_parts
	_set_kpi("infl", Style.pct(e.infl_yoy), _arrow(e.infl_yoy - prev.infl), _dcol(e.infl_yoy - prev.infl, true),
		"Inflacja CPI rok do roku. Cel %s: %s\n\nSkładniki (pkt proc.):\n  oczekiwania ludzi  %s\n  popyt  %s\n  płace ponad wydajność  %s\n  import i kurs  %s\n  podatki (VAT, akcyza)  %s" % [
			sim.country.currency.bank, Style.pct(sim.target_inflation()),
			Style.num(p.expect, 2), Style.signed(p.demand, 2), Style.signed(p.wages, 2), Style.signed(p.imports, 2), Style.signed(p.taxes, 2)],
		Style.BAD if e.infl_yoy > 3.5 else (Style.WARN if e.infl_yoy > 3.0 else Style.TEXT))
	_set_kpi("unemp", Style.pct(e.unemp), _arrow(e.unemp - prev.unemp), _dcol(e.unemp - prev.unemp, true),
		"Stopa bezrobocia rejestrowanego\nNa starcie: %s\nNajwyższe: %s\nNajniższe: %s" % [Style.pct(sim.e0.unemp), _extreme_unemp(sim, true), _extreme_unemp(sim, false)])
	var bal: float = -sim.deficit_pct()
	_set_kpi("deficit", Style.signed(bal, 1, "%"), "", Style.TEXT_DIM,
		"Saldo finansów publicznych (rocznie)\nDochody: %s\nWydatki z odsetkami: %s\nReguła UE: deficyt najwyżej 3%% PKB" % [
			Style.bln(Budget.total(sim.revenue)), Style.bln(sim.total_spending())],
		Style.BAD if bal < -3.0 else (Style.WARN if bal < -1.5 else (Style.GOOD if bal >= 0.0 else Style.TEXT)))
	var dp: float = sim.debt_to_gdp()
	_set_kpi("debt", Style.pct(dp), _arrow(dp - prev.debt_pct), _dcol(dp - prev.debt_pct, true),
		"Dług publiczny (definicja UE): %s\n%s\nŚrednie oprocentowanie długu: %s\nOdsetki rocznie: %s" % [
			Style.bln(e.debt, 0), sim.country.debt_limit.text, Style.pct(e.debt_cost, 2), Style.bln(sim.interest)],
		Style.BAD if dp > float(sim.country.debt_limit.pct) - 5.0 else Style.TEXT)
	var cur: Dictionary = sim.country.currency
	if sim.euro:
		_set_kpi("rate", Style.pct(e.rate, 2), "", Style.TEXT_DIM,
			"Stopa %s (%s). Kraj jest w strefie euro: stopy ustala EBC dla całej strefy,\nwięc rząd nie ma własnej polityki pieniężnej ani kursu. Zostaje budżet." % [cur.bank, cur.bank_full])
		var eu: float = 1.0 / e.eurusd
		_set_kpi("eur", Style.num(eu, 3), "", Style.TEXT_DIM,
			"Kurs euro w dolarach. Kraj płaci w euro, więc kurs zależy od całej strefy, nie od rządu.")
	else:
		_set_kpi("rate", Style.pct(e.rate, 2), "", Style.TEXT_DIM,
			"Stopa referencyjna %s. Ustala ją %s co miesiąc, patrząc na inflację i koniunkturę." % [cur.bank, cur.council_full])
		_set_kpi("eur", Style.num(e.eur, 3), _arrow(e.eur - prev.eur, 3), _dcol(e.eur - prev.eur, true),
			"Kurs euro w walucie kraju. USD: %s\nSłabsza waluta pomaga eksportowi, ale droży import i podnosi inflację." % Style.num(e.usd, 3))
	_set_kpi("y10", Style.pct(e.y10, 2), "", Style.TEXT_DIM,
		"Rentowność obligacji 10-letnich: tyle rynek chce za pożyczanie państwu.\nRating: %s" % sim.RATINGS[e.rating])
	if sim.pol.formed:
		var sp: float = sim.pol.support
		var tip := "Poparcie dla partii rządzących (wynik twojej partii w wyborach: %s)\nRząd ma %s miejsc w parlamencie (potrzeba %s), większość: %s\n" % [
			Politics.pct(Politics.base_support(sim)), Politics.pct(Politics.coalition_share(sim)), Politics.pct(Politics.majority_pct(sim)), "tak" if Politics.has_majority(sim) else "NIE"]
		for k in sim.pol.support_parts:
			tip += "\n  %s  %s pkt" % [k, Style.signed(float(sim.pol.support_parts[k]), 1)]
		_set_kpi("support", Style.pct(sp), "", Style.TEXT_DIM, tip,
			Style.BAD if sp < 35.0 else (Style.WARN if sp < 40.0 else Style.TEXT))
	else:
		_set_kpi("support", "—", "", Style.TEXT_DIM, "Najpierw zaprzysięż rząd.", Style.TEXT_DIM)
	var days_left := _days_to_election(sim)
	var con: Dictionary = sim.country.constitution
	_set_kpi("election", "%d dni" % days_left, "", Style.TEXT_DIM, "Następne wybory parlamentarne: %s (kadencja %d lata)." % [con.next_election.text, int(con.term_years)], Style.TEXT_DIM)


func _days_to_election(sim) -> int:
	var ne: Dictionary = sim.country.constitution.next_election
	var d := 0
	var y: int = sim.date.y
	var m: int = sim.date.m
	var dd: int = sim.date.d
	while not (y == int(ne.y) and m == int(ne.m) and dd == int(ne.d)) and d < 4000:
		dd += 1
		if dd > Cal.days_in_month(y, m):
			dd = 1
			m += 1
			if m > 12:
				m = 1
				y += 1
		d += 1
	return d


func _extreme_unemp(sim, highest: bool) -> String:
	var best: Dictionary = sim.provinces[0]
	for p in sim.provinces:
		if (highest and p.unemp > best.unemp) or (not highest and p.unemp < best.unemp):
			best = p
	return "%s (%s)" % [best.name, Style.pct(best.unemp)]


func _arrow(d: float, dec: int = 1) -> String:
	if absf(d) < pow(10.0, -dec) * 0.5:
		return "="
	return ("▲" if d > 0.0 else "▼") + Style.num(absf(d), dec)


func _dcol(d: float, up_is_bad: bool) -> Color:
	if absf(d) < 0.01:
		return Style.TEXT_DIM
	var bad := (d > 0.0) == up_is_bad
	return Style.BAD if bad else Style.GOOD


func _update_date() -> void:
	var sim = Game.sim
	_date_label.text = "%s, %s" % [Cal.format(sim.date), Cal.WEEKDAYS[Cal.weekday(sim.date.y, sim.date.m, sim.date.d)]]


func _on_month() -> void:
	_update_kpis()
	map.recolor()
	if _prov_panel.visible and map.selected != "":
		_on_province_selected(map.selected)


func _on_speed(speed: int, paused: bool) -> void:
	_pause_btn.text = "PAUZA" if paused else "GRA"
	_pause_btn.add_theme_color_override("font_color", Style.WARN if paused else Style.GOOD)
	for i in range(_speed_btns.size()):
		var b: Button = _speed_btns[i]
		b.add_theme_color_override("font_color", Style.ACCENT if i < speed else Style.TEXT_DIM)


# ---------------------------------------------------------------- lewe menu resortów

func _build_left_menu() -> void:
	var p := PanelContainer.new()
	p.position = Vector2(10, 74)
	p.add_theme_stylebox_override("panel", Style.box(Style.BG, Style.BORDER, 8, 8))
	ui.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	v.add_child(Style.label("RESORTY", 11, Style.TEXT_DIM, true))
	for m in MINISTRIES:
		var b := Button.new()
		b.text = m[1]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(170, 30)
		b.add_theme_font_size_override("font_size", 13)
		b.disabled = not m[2]
		b.tooltip_text = "" if m[2] else "Wkrótce: ten resort pojawi się w kolejnych wersjach."
		var id: String = m[0]
		b.pressed.connect(func(): open_panel(id))
		v.add_child(b)
		_menu_btns[id] = b


func open_panel(id: String) -> void:
	close_panel()
	var panel: Control
	match id:
		"budget":
			panel = BudgetPanel.new()
		"economy":
			panel = EconomyPanel.new()
		"cabinet":
			panel = CabinetScreen.new()
			panel.live = true
		"parliament":
			panel = ParliamentPanel.new()
			panel.navigate.connect(func(to): open_panel.call_deferred(to))
		_:
			return
	_modal = ColorRect.new()
	_modal.color = Color(0, 0, 0, 0.35)
	_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(_modal)
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 196
	panel.offset_top = 74
	panel.offset_right = -24
	panel.offset_bottom = -56
	ui.add_child(panel)
	panel.closed.connect(close_panel)
	_modal_panel = panel


func close_panel() -> void:
	if _modal_panel:
		_modal_panel.queue_free()
		_modal_panel = null
	if _modal:
		_modal.queue_free()
		_modal = null


# ---------------------------------------------------------------- panel województwa

func _build_province_panel() -> void:
	_prov_panel = PanelContainer.new()
	_prov_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_prov_panel.offset_left = -370
	_prov_panel.offset_right = -10
	_prov_panel.offset_top = 74
	_prov_panel.visible = false
	ui.add_child(_prov_panel)
	_prov_box = VBoxContainer.new()
	_prov_box.add_theme_constant_override("separation", 6)
	_prov_panel.add_child(_prov_box)


func _on_province_selected(id: String) -> void:
	for c in _prov_box.get_children():
		c.queue_free()
	if id == "":
		_prov_panel.visible = false
		return
	_prov_panel.visible = true
	_prov_panel.size = Vector2(360, 0)
	var info: Dictionary = map.province_info(id)
	var sim = Game.sim
	var head := HBoxContainer.new()
	_prov_box.add_child(head)
	var t := VBoxContainer.new()
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var close := Button.new()
	close.text = "×"
	close.custom_minimum_size = Vector2(28, 28)
	close.pressed.connect(func(): map.select(""))
	head.add_child(close)
	if info.country != Game.country_id:
		var c: Dictionary = map.countries.get(info.country, {})
		t.add_child(Style.label(String(c.get("name", info.name)), 20, Style.ACCENT, true))
		t.add_child(Style.label("Państwo" if String(c.get("name", "")) == String(info.name) else "Państwo · region: " + String(info.name), 12, Style.TEXT_DIM))
		if not c.is_empty():
			_prov_box.add_child(_row("Ludność (szac.)", Style.num(float(c.pop) / 1e6, 1) + " mln"))
		_prov_box.add_child(Style.label("Gospodarki i polityka innych krajów pojawią się w kolejnych wersjach.", 12, Style.TEXT_DIM))
		return
	var pr: Dictionary = sim.province(id)
	t.add_child(Style.label(String(pr.name).capitalize() if Game.country_id == "POL" else String(pr.name), 20, Style.ACCENT, true))
	t.add_child(Style.label(String(sim.country.region.one) + " " + String(pr.name), 12, Style.TEXT_DIM))
	var gdp: float = pr.gdp_real * sim.e.price
	_prov_box.add_child(_row("Ludność", Style.num(pr.pop, 2) + " mln"))
	_prov_box.add_child(_row("PKB regionu", Style.bln(gdp, 1) + " (" + Style.pct(100.0 * pr.gdp_real / sim.e.gdp_real) + " kraju)"))
	_prov_box.add_child(_row("PKB na osobę", Style.num(sim.province_gdp_pc(pr), 1) + " tys. " + sim.cur()))
	var du: float = pr.unemp - pr.unemp0
	_prov_box.add_child(_row("Bezrobocie", Style.pct(pr.unemp) + "  (" + Style.signed(du, 1, " od startu") + ")",
		Style.scale_color((pr.unemp - 2.5) / 7.0)))
	_prov_box.add_child(_row("Przeciętna płaca", Style.num(sim.e.avg_wage * pr.wage_rel, 0) + " " + sim.cur()))
	_prov_box.add_child(HSeparator.new())
	_prov_box.add_child(Style.label("SPECJALIZACJA", 12, Style.TEXT_DIM, true))
	var tags := HFlowContainer.new()
	tags.add_theme_constant_override("h_separation", 6)
	tags.add_theme_constant_override("v_separation", 6)
	_prov_box.add_child(tags)
	for a in pr.assets:
		var tag := PanelContainer.new()
		tag.add_theme_stylebox_override("panel", Style.box(Color(0.89, 0.76, 0.48, 0.12), Style.ACCENT.darkened(0.4), 10, 8))
		tag.add_child(Style.label(a, 12, Style.ACCENT))
		tags.add_child(tag)
	_prov_box.add_child(HSeparator.new())
	_prov_box.add_child(Style.label("SEKTORY (udział w produkcji regionu)", 12, Style.TEXT_DIM, true))
	var rows: Array = []
	for sid in sim.sector_ids:
		rows.append([sid, pr.y[sid]])
	rows.sort_custom(func(a, b): return a[1] > b[1])
	for i in range(mini(8, rows.size())):
		var sid: String = rows[i][0]
		var share: float = rows[i][1] / pr.gdp_real
		var r := HBoxContainer.new()
		_prov_box.add_child(r)
		var nm := Style.label(sim.sector_name(sid), 13)
		nm.custom_minimum_size.x = 150
		r.add_child(nm)
		var bar := _ShareBar.new()
		bar.value = share
		bar.color = map.SECTOR_COLORS.get(sid, Color.GRAY)
		bar.custom_minimum_size = Vector2(110, 12)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(bar)
		var v := Style.label(Style.pct(100.0 * share), 13, Style.TEXT_DIM)
		v.custom_minimum_size.x = 56
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r.add_child(v)
		r.tooltip_text = "%s: %s tys. pracujących" % [sim.sector_name(sid), Style.num(pr.jobs[sid], 0)]
		r.mouse_filter = Control.MOUSE_FILTER_STOP


func _row(k: String, v: String, col: Color = Style.TEXT) -> Control:
	var h := HBoxContainer.new()
	var a := Style.label(k, 13, Style.TEXT_DIM)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(a)
	h.add_child(Style.label(v, 14, col, true))
	return h


# ---------------------------------------------------------------- dół: wiadomości i tryby mapy

func _build_bottom() -> void:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Style.box(Style.BG, Style.BORDER, 0, 10, 0))
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -44
	ui.add_child(bar)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	bar.add_child(h)
	var tag := Style.label("WIADOMOŚCI", 12, Style.BAD, true)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(tag)
	_news_label = RichTextLabel.new()
	_news_label.bbcode_enabled = true
	_news_label.scroll_active = false
	_news_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_news_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_news_label.custom_minimum_size.y = 24
	_news_label.add_theme_font_override("normal_font", Style.font())
	_news_label.add_theme_font_size_override("normal_font_size", 14)
	_news_label.mouse_filter = Control.MOUSE_FILTER_STOP
	h.add_child(_news_label)
	h.add_child(Style.label("Mapa:", 12, Style.TEXT_DIM))
	for i in range(map.MODE_NAMES.size()):
		var b := Button.new()
		b.text = map.MODE_NAMES[i]
		b.toggle_mode = true
		b.button_pressed = i == 0
		b.add_theme_font_size_override("font_size", 12)
		var m := i
		b.pressed.connect(func(): _set_mode(m))
		h.add_child(b)
		_mode_btns.append(b)
	var sat := Button.new()
	sat.text = "Satelitarna"
	sat.disabled = true
	sat.tooltip_text = "Wkrótce: prawdziwy teren z nakładkami danych."
	sat.add_theme_font_size_override("font_size", 12)
	h.add_child(sat)


func _set_mode(m: int) -> void:
	for i in range(_mode_btns.size()):
		_mode_btns[i].button_pressed = i == m
	map.set_mode(m)
	overlay.queue_redraw()


func _update_news() -> void:
	var n: Array = Game.sim.news
	if n.is_empty():
		return
	var last: Dictionary = n[n.size() - 1]
	var col := Style.TEXT
	match String(last.kind):
		"nbp":
			col = Style.ACCENT
		"budget":
			col = Style.BLUE
		"alarm":
			col = Style.BAD
	_news_label.text = "[color=#%s]%s[/color]   %s" % [Style.TEXT_DIM.to_html(false), last.date, last.text]
	_news_label.add_theme_color_override("default_color", col)
	var tip := ""
	for i in range(n.size() - 1, maxi(-1, n.size() - 13), -1):
		tip += "%s — %s\n" % [n[i].date, n[i].text]
	_news_label.tooltip_text = tip.strip_edges()


class _ShareBar extends Control:
	var value := 0.0
	var color := Color.WHITE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.06))
		draw_rect(Rect2(Vector2.ZERO, Vector2(size.x * clampf(value / 0.35, 0.0, 1.0), size.y)), color)


## Flaga z poziomych pasów (kolory z danych kraju).
class _Flag extends Control:
	func _draw() -> void:
		var cols: Array = Game.db.country.flag
		var h: float = size.y / float(cols.size())
		for i in range(cols.size()):
			draw_rect(Rect2(Vector2(0, h * i), Vector2(size.x, h)), Color(String(cols[i])))
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.4), false, 1.0)
