## Tworzenie gabinetu (start gry) i panel „Rząd” (rekonstrukcja w trakcie gry).
## live = false: wybór składu i zaprzysiężenie. live = true: zmiany od razu, poparcie i koalicja na żywo.
extends PanelContainer

const Style := preload("res://scripts/ui/style.gd")
const Portrait := preload("res://scripts/ui/portrait.gd")
const Politics := preload("res://scripts/sim/politics.gd")

signal closed
signal sworn_in
signal country_chosen(id: String)

var live := false
var picks := {}
var _left: VBoxContainer
var _rows: VBoxContainer
var _swear: Button
var _fict: CheckBox
var _hemi
var _intro_label: Label


func _ready() -> void:
	var sim = Game.sim
	picks = sim.pol.cabinet.duplicate()
	add_theme_stylebox_override("panel", Style.box(Style.BG_SOLID, Style.BORDER, 10, 18))
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	add_child(root)
	var head := HBoxContainer.new()
	root.add_child(head)
	var tt := VBoxContainer.new()
	tt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tt)
	if live:
		tt.add_child(Style.label("Rząd", 22, Style.ACCENT, true))
		tt.add_child(Style.label("Ministrowie, koalicja i poparcie. Zmiana ministra działa od razu, ale partie pamiętają odwołania.", 13, Style.TEXT_DIM))
		var close := Button.new()
		close.text = "  Zamknij  "
		close.pressed.connect(func(): closed.emit())
		head.add_child(close)
	else:
		tt.add_child(Style.label("Tworzenie rządu", 24, Style.ACCENT, true))
		var intro := Style.label(_intro(sim), 13, Style.TEXT_DIM)
		intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tt.add_child(intro)
		_intro_label = intro
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 18)
	root.add_child(cols)
	var lsc := ScrollContainer.new()
	lsc.custom_minimum_size.x = 440
	lsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cols.add_child(lsc)
	_left = VBoxContainer.new()
	_left.custom_minimum_size.x = 425
	_left.add_theme_constant_override("separation", 8)
	lsc.add_child(_left)
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cols.add_child(sc)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 8)
	sc.add_child(_rows)
	if not live:
		var foot := HBoxContainer.new()
		foot.add_theme_constant_override("separation", 12)
		root.add_child(foot)
		_fict = CheckBox.new()
		_fict.text = "Fikcyjne nazwiska polityków"
		_fict.toggled.connect(func(on):
			Game.sim.pol.fictional = on
			_rebuild())
		foot.add_child(_fict)
		var note := Style.label("Gra jest fikcją alternatywną od 1 stycznia 2020. Cechy polityków to założenia gry.", 12, Style.TEXT_DIM)
		note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		foot.add_child(note)
		var auto := Button.new()
		auto.text = "Dobierz skład automatycznie"
		auto.tooltip_text = "Koalicjanci dostają żądane resorty i stanowiska według liczby posłów, reszta najlepsi ludzie twojej partii."
		auto.pressed.connect(func():
			picks = Politics.auto_picks(Game.sim)
			_rebuild())
		foot.add_child(auto)
		_swear = Button.new()
		_swear.text = "  Zaprzysiężenie rządu  "
		_swear.add_theme_font_override("font", Style.font_bold())
		_swear.add_theme_font_size_override("font_size", 16)
		_swear.pressed.connect(_on_swear)
		foot.add_child(_swear)
	Game.government_changed.connect(_on_gov_changed)
	_rebuild()


func _on_gov_changed() -> void:
	if live:
		picks = Game.sim.pol.cabinet.duplicate()
		_rebuild()


func _on_swear() -> void:
	Game.form_cabinet(picks, _fict.button_pressed)
	sworn_in.emit()


func _intro(sim) -> String:
	if sim.pol.mode == "solo":
		return ("Twoja partia wygrała wybory " + String(sim.country.constitution.last_election) + " i ma samodzielną większość. Obsadź 10 resortów i zaprzysięż rząd.")
	return "Twoja partia wygrała wybory %s, ale do większości (%s miejsc) brakuje jej %s. Zaproś koalicjantów i obsadź 10 resortów." % [
		sim.country.constitution.last_election, Politics.pct(Politics.majority_pct(sim)), Politics.pct(Politics.majority_pct(sim) - Politics.share(sim, sim.db.politics.player_party))]


func _set_mode(mode: String) -> void:
	var sim = Game.sim
	Politics.set_mode(sim, mode)
	var pp: String = sim.db.politics.player_party
	for m in picks:
		if picks[m] != "" and Politics.politician(sim, picks[m]).party != pp:
			picks[m] = ""
	if _intro_label:
		_intro_label.text = _intro(sim)
	_rebuild()


func _rename(t: String) -> void:
	t = t.strip_edges()
	if t != "" and t != Game.sim.pol.player_name:
		Game.sim.pol.player_name = t
		_rebuild()


func _pick(mid: String, pid: String) -> void:
	if live:
		Game.appoint(mid, pid)
		return
	for m in picks:
		if picks[m] == pid:
			picks[m] = ""
	picks[mid] = pid if picks.get(mid, "") != pid else ""
	_rebuild()


# ---------------------------------------------------------------- budowa

func _rebuild() -> void:
	for c in _left.get_children():
		c.queue_free()
	for c in _rows.get_children():
		c.queue_free()
	var sim = Game.sim
	var saved: Dictionary = sim.pol.cabinet
	if not live:
		sim.pol.cabinet = picks  # podgląd zadowolenia koalicjantów przy tym składzie
	_build_left(sim)
	for m in sim.db.politics.ministries:
		_rows.add_child(_ministry_row(sim, m))
	sim.pol.cabinet = saved
	if _swear:
		var filled := 0
		for m in picks:
			if picks[m] != "":
				filled += 1
		var maj := Politics.has_majority(sim)
		_swear.disabled = filled < picks.size() or not maj
		if not maj:
			_swear.tooltip_text = "Rząd potrzebuje %s miejsc w parlamencie: zaproś koalicjantów." % Politics.pct(Politics.majority_pct(sim))
		elif filled < picks.size():
			_swear.tooltip_text = "Obsadź wszystkie resorty (%d z %d)." % [filled, picks.size()]
		else:
			_swear.tooltip_text = ""


func _build_left(sim) -> void:
	var d: Dictionary = sim.db.politics
	if live:
		var sup := HBoxContainer.new()
		_left.add_child(sup)
		var a := Style.label("Poparcie rządu", 14, Style.TEXT_DIM)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sup.add_child(a)
		sup.add_child(Style.label(Style.pct(sim.pol.support), 22, Style.ACCENT, true))
		var parts: Dictionary = sim.pol.support_parts
		for k in parts:
			_left.add_child(_kv("    " + String(k), Style.signed(float(parts[k]), 1, " pkt"), Style.GOOD if float(parts[k]) >= 0.0 else Style.BAD))
		_left.add_child(HSeparator.new())
	if not live:
		_left.add_child(Style.label("KRAJ", 12, Style.TEXT_DIM, true))
		var ch := HBoxContainer.new()
		ch.add_theme_constant_override("separation", 6)
		_left.add_child(ch)
		for c in Game.countries():
			var cb := Button.new()
			cb.text = String(c.name)
			cb.toggle_mode = true
			cb.button_pressed = c.id == Game.country_id
			cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cb.tooltip_text = "Nowa gra w tym kraju: jego gospodarka, budżet, partie, politycy i prawo z 2020 roku."
			var cid: String = c.id
			cb.pressed.connect(func(): country_chosen.emit(cid))
			ch.add_child(cb)
		_left.add_child(Style.label("JAK RZĄDZISZ PO WYBORACH", 12, Style.TEXT_DIM, true))
		var mh := HBoxContainer.new()
		mh.add_theme_constant_override("separation", 6)
		_left.add_child(mh)
		for mode in ["solo", "coalition"]:
			var mb := Button.new()
			mb.text = String(d.start_modes[mode].name)
			mb.toggle_mode = true
			mb.button_pressed = sim.pol.mode == mode
			mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			mb.tooltip_text = String(d.start_modes[mode].text)
			mb.pressed.connect(func(): _set_mode(mode))
			mh.add_child(mb)
		var mt := Style.label(String(d.start_modes[sim.pol.mode].text), 12, Style.TEXT_DIM)
		mt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_left.add_child(mt)
		_left.add_child(HSeparator.new())
		var nh := HBoxContainer.new()
		_left.add_child(nh)
		var nl := Style.label("Nazwa twojej partii", 13, Style.TEXT_DIM)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nh.add_child(nl)
		var le := LineEdit.new()
		le.text = sim.pol.player_name
		le.custom_minimum_size.x = 220
		le.max_length = 40
		le.text_submitted.connect(func(t): _rename(t))
		le.focus_exited.connect(func(): _rename(le.text))
		nh.add_child(le)
	_left.add_child(Style.label(String(sim.country.constitution.lower.name).to_upper() + ": UDZIAŁ MIEJSC W PROCENTACH", 12, Style.TEXT_DIM, true))
	_hemi = _Hemicycle.new()
	_hemi.custom_minimum_size = Vector2(420, 200)
	_hemi.setup(sim)
	_left.add_child(_hemi)
	var seats := Politics.coalition_share(sim)
	var maj := Politics.majority_pct(sim)
	_left.add_child(_kv("Rząd w parlamencie", "%s / %s potrzebnych" % [Politics.pct(seats), Politics.pct(maj)], Style.GOOD if seats >= maj - 0.001 else Style.BAD))
	_left.add_child(HSeparator.new())
	if sim.pol.mode == "solo" and sim.pol.coalition.size() <= 1 and sim.pol.left.is_empty():
		var solo := Style.label("Rządzisz sam: wszystkie resorty obsadzasz ludźmi swojej partii, a nikt nie stawia ci żądań. Pilnuj lojalności posłów, bo bunt może odebrać większość.", 12, Style.TEXT_DIM)
		solo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_left.add_child(solo)
		return
	_left.add_child(Style.label("KOALICJANCI I ICH ŻĄDANIA" if live else "PARTIE: ZAPROŚ DO KOALICJI", 12, Style.TEXT_DIM, true))
	for p in d.partners:
		var pid: String = p.party
		var pr := Politics.party(sim, pid)
		if live and not (pid in sim.pol.coalition) and not (pid in sim.pol.left):
			continue
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Style.box(Style.BG_ROW, Color(pr.color).darkened(0.2), 6, 8))
		_left.add_child(card)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		card.add_child(v)
		var h := HBoxContainer.new()
		v.add_child(h)
		var in_coal: bool = pid in sim.pol.coalition
		if not live:
			var cb := CheckBox.new()
			cb.button_pressed = in_coal
			cb.tooltip_text = "Zaproś do koalicji"
			cb.toggled.connect(func(on):
				Politics.toggle_partner(Game.sim, pid, on)
				for m in picks:
					if picks[m] != "" and Politics.politician(Game.sim, picks[m]).party == pid and not on:
						picks[m] = ""
				_rebuild())
			h.add_child(cb)
		var nm := Style.label("%s  (%s miejsc)" % [pr.name, Politics.pct(Politics.share(sim, pid))], 14, Style.TEXT, true)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nm)
		var sat: float = sim.pol.partners[pid].sat if live else Politics.partner_target(sim, p)
		if not in_coal:
			h.add_child(Style.label("poza koalicją" if live else "", 13, Style.BAD, true))
		else:
			h.add_child(Style.label("zadowolenie %d" % int(round(sat)), 13, Style.scale_color(1.0 - sat / 100.0), true))
		if in_coal:
			v.add_child(Style.label("Oczekuje stanowisk: %d, ma: %d" % [Politics.expected_posts(sim, pid), Politics.posts_of(sim, pid)], 12, Style.TEXT_DIM))
		for dm in p.demands:
			var met := Politics.demand_met(sim, pid, dm)
			var l := Style.label(("✓  " if met else "✗  ") + String(dm.text), 12, (Style.GOOD if met else Style.BAD) if in_coal else Style.TEXT_DIM)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(l)


func _ministry_row(sim, m: Dictionary) -> Control:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Style.box(Style.BG_ROW, Color(0, 0, 0, 0), 6, 8))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	box.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var nm := Style.label(String(m.name).to_upper(), 13, Style.ACCENT, true)
	nm.custom_minimum_size.x = 170
	h.add_child(nm)
	var ef := Style.label(m.effect, 12, Style.TEXT_DIM)
	ef.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(ef)
	var mid: String = m.id
	if live and picks.get(mid, "") != "":
		var fire := Button.new()
		fire.text = "Odwołaj"
		fire.add_theme_font_size_override("font_size", 12)
		fire.pressed.connect(func(): Game.appoint(mid, ""))
		h.add_child(fire)
		var q := Politics.eff(sim, mid)
		if int(sim.pol.sabotage.get(mid, 0)) > 0:
			h.add_child(Style.label("  sabotaż w resorcie", 12, Style.BAD, true))
		elif q < -0.3:
			h.add_child(Style.label("  resort działa słabo", 12, Style.WARN))
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 6)
	chips.add_theme_constant_override("v_separation", 6)
	v.add_child(chips)
	for p in Politics.candidates(sim, mid):
		chips.add_child(_chip(sim, mid, p))
	return box


func _chip(sim, mid: String, p: Dictionary) -> Control:
	var pid: String = p.id
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = picks.get(mid, "") == pid
	var elsewhere := ""
	for m in picks:
		if m != mid and picks[m] == pid:
			elsewhere = m
	b.custom_minimum_size = Vector2(218, 62)
	b.pressed.connect(func(): _pick(mid, pid))
	var pr := Politics.party(sim, p.party)
	var name := Politics.display_name(sim, pid)
	var loy := Politics.loyalty(sim, pid)
	b.tooltip_text = "%s\n%s, w 2020: %s\n\nKompetencja %d   Lojalność %d   Popularność %d\nPoglądy: gospodarka %s, obyczaje %s%s" % [
		name, pr.short if p.party != "" else "fachowiec bezpartyjny", p.role if not sim.pol.fictional or p.get("fictional", false) else "polityk",
		int(p.competence), int(loy), int(p.popularity), _econ_word(float(p.econ)), _soc_word(float(p.social)),
		("\nTeraz w resorcie: " + Politics.ministry(sim, elsewhere).name) if elsewhere != "" else ""]
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 6
	h.offset_top = 5
	h.offset_right = -6
	h.offset_bottom = -5
	h.add_theme_constant_override("separation", 8)
	b.add_child(h)
	var por := Portrait.new()
	por.custom_minimum_size = Vector2(46, 46)
	por.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	por.mouse_filter = Control.MOUSE_FILTER_IGNORE
	por.setup(Color(pr.color), name)
	h.add_child(por)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var nl := Style.label(name, 13, Style.TEXT if elsewhere == "" else Style.TEXT_DIM, true)
	nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nl.clip_text = true
	v.add_child(nl)
	var tag := Style.label(pr.short if p.party != "" else "fachowiec", 11, Color(pr.color).lightened(0.35))
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(tag)
	var bars := _Traits.new()
	bars.values = [float(p.competence), loy, float(p.popularity)]
	bars.custom_minimum_size = Vector2(140, 10)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(bars)
	return b


func _econ_word(v: float) -> String:
	return "rynkowe" if v > 25.0 else ("socjalne" if v < -25.0 else "umiarkowane")


func _soc_word(v: float) -> String:
	return "konserwatywne" if v > 50.0 else ("liberalne" if v < -20.0 else "umiarkowane")


func _kv(k: String, v: String, col: Color = Style.TEXT) -> Control:
	var h := HBoxContainer.new()
	var a := Style.label(k, 13, Style.TEXT_DIM)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(a)
	h.add_child(Style.label(v, 14, col, true))
	return h


## Trzy paski cech: kompetencja (złoty), lojalność (niebieski), popularność (zielony).
class _Traits extends Control:
	var values: Array = []

	func _draw() -> void:
		var cols := [Color(0.89, 0.76, 0.48), Color(0.45, 0.68, 0.92), Color(0.42, 0.8, 0.55)]
		var w := (size.x - 8.0) / 3.0
		for i in range(values.size()):
			var x := i * (w + 4.0)
			draw_rect(Rect2(x, 2, w, size.y - 4), Color(1, 1, 1, 0.08))
			draw_rect(Rect2(x, 2, w * clampf(float(values[i]) / 100.0, 0.0, 1.0), size.y - 4), cols[i])


## Półkole parlamentu: 200 kropek po 0,5% miejsc, kolory partii od lewej do prawej.
class _Hemicycle extends Control:
	var seats: Array = []  # [kolor, w_koalicji]

	func setup(sim) -> void:
		seats = []
		var colors := {"niez": Color(0.6, 0.6, 0.6)}
		for p in sim.db.politics.parties:
			colors[p.id] = Color(p.color)
		for pid in sim.db.politics.seat_order:
			for i in range(int(round(float(sim.pol.shares.get(pid, 0.0)) * 2.0))):
				seats.append([colors.get(pid, Color.GRAY), pid in sim.pol.coalition])
		queue_redraw()

	func _draw() -> void:
		var n := seats.size()
		if n == 0:
			return
		var rows := 10
		var c := Vector2(size.x / 2.0, size.y - 6.0)
		var r_out := minf(size.x / 2.0 - 6.0, size.y - 12.0)
		var r_in := r_out * 0.42
		var radii: Array = []
		var tot := 0.0
		for i in range(rows):
			var r := r_in + (r_out - r_in) * i / float(rows - 1)
			radii.append(r)
			tot += r
		var pos: Array = []
		var placed := 0
		for i in range(rows):
			var k := int(round(n * radii[i] / tot)) if i < rows - 1 else n - placed
			placed += k
			for j in range(k):
				var a := PI - PI * (j + 0.5) / float(k)
				pos.append([a, c + Vector2(cos(a), -sin(a)) * radii[i]])
		pos.sort_custom(func(a, b): return a[0] > b[0])
		var dot := (r_out - r_in) / rows * 0.36
		for i in range(mini(n, pos.size())):
			var s: Array = seats[i]
			draw_circle(pos[i][1], dot, s[0] if s[1] else Color(s[0]).darkened(0.45))
