## Panel „Budżet i finanse”: gracz ustawia każdy podatek i każdą pozycję wydatków.
## Minister finansów pokazuje prognozę skutków przed wprowadzeniem zmian.
extends PanelContainer

const Style := preload("res://scripts/ui/style.gd")
const Budget := preload("res://scripts/sim/budget.gd")
const Politics := preload("res://scripts/sim/politics.gd")
const Parliament := preload("res://scripts/sim/parliament.gd")

signal closed

var draft_taxes := {}
var draft_spend := {}
var _base_spend := {}
var _summary: HBoxContainer
var _tax_rev_labels := {}
var _spend_now_labels := {}
var _spins := {}
var _forecast: RichTextLabel
var _apply_btn: Button
var _auto_cb: CheckBox
var _building := false


func _ready() -> void:
	add_theme_stylebox_override("panel", Style.box(Style.BG_SOLID, Style.BORDER, 10, 18))
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	add_child(root)
	var head := HBoxContainer.new()
	root.add_child(head)
	var tt := VBoxContainer.new()
	tt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tt)
	tt.add_child(Style.label("Budżet i finanse publiczne", 22, Style.ACCENT, true))
	tt.add_child(Style.label(String(Game.db.country.budget_note), 13, Style.TEXT_DIM))
	var close := Button.new()
	close.text = "  Zamknij  "
	close.pressed.connect(func(): closed.emit())
	head.add_child(close)
	_summary = HBoxContainer.new()
	_summary.add_theme_constant_override("separation", 10)
	root.add_child(_summary)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 16)
	root.add_child(cols)
	cols.add_child(_column("Dochody", _build_taxes))
	cols.add_child(_column("Wydatki", _build_spending))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	root.add_child(foot)
	var fp := PanelContainer.new()
	fp.add_theme_stylebox_override("panel", Style.box(Color(0.1, 0.09, 0.06, 0.9), Style.ACCENT.darkened(0.45), 6, 10))
	fp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(fp)
	_forecast = RichTextLabel.new()
	_forecast.bbcode_enabled = true
	_forecast.fit_content = true
	_forecast.scroll_active = false
	_forecast.add_theme_font_override("normal_font", Style.font())
	_forecast.add_theme_font_override("bold_font", Style.font_bold())
	_forecast.add_theme_font_size_override("normal_font_size", 14)
	_forecast.add_theme_font_size_override("bold_font_size", 14)
	fp.add_child(_forecast)
	var btns := VBoxContainer.new()
	foot.add_child(btns)
	var reset := Button.new()
	reset.text = "Przywróć obecne"
	reset.pressed.connect(reset_draft)
	btns.add_child(reset)
	_apply_btn = Button.new()
	var con: Dictionary = Game.db.country.constitution
	_apply_btn.text = "Wyślij projekt " + String(con.lower.to)
	_apply_btn.tooltip_text = "Zmiana podatków i wydatków to ustawa: konsultacje, %s%s i vacatio legis.\nPrzebieg i negocjacje w panelu Parlament." % [con.lower.name, (", " + String(con.upper.name)) if con.has("upper") else ""]
	_apply_btn.add_theme_font_override("font", Style.font_bold())
	_apply_btn.pressed.connect(_apply)
	btns.add_child(_apply_btn)
	Game.month_passed.connect(_on_month)
	Game.budget_changed.connect(refresh)
	reset_draft()


func _on_month() -> void:
	if _changed():
		refresh()
	else:
		reset_draft()


func _column(title: String, builder: Callable) -> Control:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(Style.label(title.to_upper(), 13, Style.TEXT_DIM, true))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 6)
	sc.add_child(inner)
	builder.call(inner)
	return v


func _build_taxes(box: VBoxContainer) -> void:
	for t in Game.db.budget.taxes:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Style.box(Style.BG_ROW, Color(0, 0, 0, 0), 6, 8))
		box.add_child(card)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 3)
		card.add_child(v)
		var h := HBoxContainer.new()
		v.add_child(h)
		var name_l := Style.label(t.name, 15, Style.TEXT, true)
		name_l.tooltip_text = t.full
		name_l.mouse_filter = Control.MOUSE_FILTER_STOP
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(name_l)
		var rev := Style.label("", 15, Style.TEXT)
		h.add_child(rev)
		_tax_rev_labels[t.id] = rev
		if not t.has("params"):
			var note := "Ustala Unia Europejska" if t.id == "eu" else "Rośnie razem z gospodarką; na razie bez decyzji gracza"
			v.add_child(Style.label(note, 12, Style.TEXT_DIM))
			continue
		for p in t.params:
			var row := HBoxContainer.new()
			v.add_child(row)
			var pl := Style.label("    " + p.name, 13, Style.TEXT_DIM)
			pl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(pl)
			var sp := SpinBox.new()
			sp.min_value = p.min
			sp.max_value = p.max
			sp.step = p.step
			sp.suffix = String(p.unit).replace("% obecnej", "%")
			sp.custom_minimum_size.x = 150
			sp.alignment = HORIZONTAL_ALIGNMENT_RIGHT
			sp.add_theme_font_size_override("font_size", 13)
			var tid: String = t.id
			var pid: String = p.id
			sp.value_changed.connect(func(val): _on_tax(tid, pid, val))
			row.add_child(sp)
			_spins["t/%s/%s" % [tid, pid]] = sp


func _build_spending(box: VBoxContainer) -> void:
	var hdr := HBoxContainer.new()
	box.add_child(hdr)
	var a := Style.label("Pozycja", 12, Style.TEXT_DIM)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(a)
	var b := Style.label("teraz", 12, Style.TEXT_DIM)
	b.custom_minimum_size.x = 80
	hdr.add_child(b)
	var c := Style.label("plan (mld %s)" % Game.sim.cur(), 12, Style.TEXT_DIM)
	c.custom_minimum_size.x = 150
	hdr.add_child(c)
	for s in Game.db.budget.spending:
		var row := HBoxContainer.new()
		box.add_child(row)
		var nm := Style.label(s.name + ("  •" if s.get("rigid", false) else ""), 14)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.mouse_filter = Control.MOUSE_FILTER_STOP
		nm.tooltip_text = _spend_tip(s)
		row.add_child(nm)
		var now := Style.label("", 13, Style.TEXT_DIM)
		now.custom_minimum_size.x = 80
		row.add_child(now)
		_spend_now_labels[s.id] = now
		var sp := SpinBox.new()
		sp.min_value = 0
		sp.max_value = 2000
		sp.step = 0.5
		sp.custom_minimum_size.x = 150
		sp.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		sp.add_theme_font_size_override("font_size", 13)
		var sid: String = s.id
		sp.value_changed.connect(func(val): _on_spend(sid, val))
		row.add_child(sp)
		_spins["s/" + sid] = sp
	var irow := HBoxContainer.new()
	box.add_child(irow)
	var il := Style.label("Obsługa długu (odsetki)", 14, Style.TEXT_DIM)
	il.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	il.tooltip_text = "Wynika z wielkości długu i jego średniego oprocentowania. Nie da się jej ustawić."
	il.mouse_filter = Control.MOUSE_FILTER_STOP
	irow.add_child(il)
	var iv := Style.label("", 13, Style.TEXT_DIM)
	irow.add_child(iv)
	_spend_now_labels["_interest"] = iv
	box.add_child(Style.label("•  wydatki sztywne: zmiana dochodzi do skutku przez około 2 lata", 12, Style.TEXT_DIM))
	_auto_cb = CheckBox.new()
	_auto_cb.text = "Indeksuj wydatki co miesiąc razem z nominalnym PKB (poza emeryturami)"
	_auto_cb.add_theme_font_size_override("font_size", 13)
	_auto_cb.toggled.connect(func(on): Game.sim.auto_index = on)
	box.add_child(_auto_cb)


func _spend_tip(s: Dictionary) -> String:
	var t := ""
	match s.kind:
		"transfer":
			t = "Przelew do ludzi: od razu podnosi dochody i konsumpcję."
		"purchase":
			t = "Zakupy państwa: płace w sektorze publicznym, zamówienia u firm."
		"subsidy":
			t = "Dotacje: zwiększają inwestycje firm."
	if s.has("productivity"):
		t += "\nDługofalowo podnosi wydajność gospodarki (efekt po latach)."
	if s.get("automatic", false):
		t += "\nRośnie sama, gdy rośnie bezrobocie."
	return t


func reset_draft() -> void:
	draft_taxes = Game.sim.tax_params.duplicate(true)
	draft_spend = {}
	for k in Game.sim.spend_target:
		draft_spend[k] = snappedf(float(Game.sim.spend_target[k]), 0.5)
	_base_spend = draft_spend.duplicate()
	_building = true
	for k in _spins:
		var parts: PackedStringArray = k.split("/")
		var sp: SpinBox = _spins[k]
		if parts[0] == "t":
			sp.value = float(draft_taxes[parts[1]][parts[2]])
		else:
			sp.value = float(draft_spend[parts[1]])
	_building = false
	if _auto_cb:
		_auto_cb.set_pressed_no_signal(Game.sim.auto_index)
	refresh()


func _on_tax(tid: String, pid: String, val: float) -> void:
	if _building:
		return
	draft_taxes[tid][pid] = val
	refresh()


func _on_spend(sid: String, val: float) -> void:
	if _building:
		return
	draft_spend[sid] = val
	refresh()


func _changed() -> bool:
	var sim = Game.sim
	for t in draft_taxes:
		for p in draft_taxes[t]:
			if absf(float(draft_taxes[t][p]) - float(sim.tax_params[t][p])) > 0.0001:
				return true
	for s in draft_spend:
		if absf(float(draft_spend[s]) - float(_base_spend[s])) > 0.01:
			return true
	return false


func refresh() -> void:
	if not is_inside_tree():
		return
	var sim = Game.sim
	var now_rev: Dictionary = sim.revenue
	var new_rev := Budget.revenues(sim, draft_taxes)
	for id in _tax_rev_labels:
		var l: Label = _tax_rev_labels[id]
		var a: float = now_rev[id]
		var b: float = new_rev[id]
		if absf(b - a) > 0.05:
			l.text = "%s  →  %s" % [Style.bln(a), Style.bln(b)]
			l.add_theme_color_override("font_color", Style.GOOD if b > a else Style.BAD)
		else:
			l.text = Style.bln(a)
			l.add_theme_color_override("font_color", Style.TEXT)
	var sp_now: Dictionary = sim.spending_breakdown()
	for id in _spend_now_labels:
		var l: Label = _spend_now_labels[id]
		if id == "_interest":
			l.text = Style.bln(sim.interest)
		else:
			l.text = Style.num(sp_now[id], 1)
	# Podsumowanie
	for c in _summary.get_children():
		c.queue_free()
	var rev_t := Budget.total(now_rev)
	var exp_t: float = sim.total_spending()
	var bal := rev_t - exp_t
	_kpi("Dochody", Style.bln(rev_t), Style.TEXT)
	_kpi("Wydatki z odsetkami", Style.bln(exp_t), Style.TEXT)
	_kpi("Saldo", Style.signed(bal, 1, " mld " + sim.cur()), Style.GOOD if bal >= 0.0 else Style.BAD)
	_kpi("Saldo / PKB", Style.signed(-sim.deficit_pct(), 2, "%"), Style.GOOD if bal >= 0.0 else (Style.BAD if sim.deficit_pct() > 3.0 else Style.WARN))
	_kpi("Dług / PKB", Style.pct(sim.debt_to_gdp()), Style.BAD if sim.debt_to_gdp() > 55.0 else Style.TEXT)
	_kpi("Dług", Style.bln(sim.e.debt, 0), Style.TEXT)
	_kpi("Obligacje 10-letnie", Style.pct(sim.e.y10, 2), Style.TEXT)
	_kpi("Rating", sim.RATINGS[sim.e.rating], Style.ACCENT)
	# Prognoza ministra
	var changed := _changed()
	_apply_btn.disabled = not changed
	var q := Politics.forecast_quality(sim, "finanse")
	var who := Politics.display_name(sim, Politics.minister(sim, "finanse")) if Politics.minister(sim, "finanse") != "" else "Urzędnicy ministerstwa"
	var qcol: Color = [Style.GOOD, Style.WARN, Style.BAD][int(q.level)]
	var src := "\n[color=%s]Dane: %s · dokładność prognoz: %s[/color]" % [_hex(qcol), who, q.label]
	var pending := 0
	for b in sim.parl.bills:
		if b.kind == "budget":
			pending += 1
	if pending > 0:
		src += "\n[color=%s]%s: %d %s budżetowe w drodze (panel Parlament).[/color]" % [_hex(Style.BLUE), String(sim.country.constitution.lower["in"]).capitalize(), pending, "projekt" if pending == 1 else "projekty"]
	if not changed:
		_forecast.text = "[b]Minister finansów:[/b] budżet wykonuje się zgodnie z planem. Zmień stawki lub kwoty, a pokażę skutki przed ich wprowadzeniem." + src
		return
	var new_rev_t := Budget.total(new_rev)
	var d_rev := new_rev_t - rev_t
	# Prognoza pochodzi od ministra: słaby myli się, nielojalny może ją podkolorować.
	var noise := sin(float(hash(str(draft_taxes))) * 0.001)
	d_rev = d_rev * (1.0 + float(q.bias) * 3.0 + float(q.error) * 3.0 * noise) + absf(new_rev_t) * float(q.bias) * 0.05
	var d_exp := 0.0
	for s in draft_spend:
		d_exp += float(draft_spend[s]) - float(_base_spend[s])
	var new_bal := bal + d_rev - d_exp
	var price := Budget.price_impact(sim.tax_params, draft_taxes)
	var gdp: float = sim.e.gdp_nom
	var txt := "[b]Prognoza ministra finansów[/b] (rocznie, przy obecnej gospodarce):  dochody [color=%s]%s[/color],  wydatki docelowe [color=%s]%s[/color],  saldo [b]%s[/b] (%s PKB)." % [
		_hex(Style.GOOD if d_rev >= 0.0 else Style.BAD), Style.signed(d_rev, 1, " mld " + sim.cur()),
		_hex(Style.BAD if d_exp > 0.0 else Style.GOOD), Style.signed(d_exp, 1, " mld " + sim.cur()),
		Style.signed(new_bal, 1, " mld " + sim.cur()), Style.signed(100.0 * new_bal / gdp, 2, "%")]
	if absf(price) > 0.01:
		txt += "\nCeny: jednorazowo [color=%s]%s pkt proc.[/color] inflacji w ciągu pół roku (VAT i akcyza)." % [_hex(Style.BAD if price > 0.0 else Style.GOOD), Style.signed(price, 2)]
	if 100.0 * -new_bal / gdp > 3.0:
		txt += "\n[color=%s]Uwaga: deficyt powyżej 3%% PKB łamie reguły UE i podniesie koszt długu.[/color]" % _hex(Style.WARN)
	if sim.pol.formed:
		var spend := {}
		for k in draft_spend:
			if absf(float(draft_spend[k]) - float(_base_spend[k])) > 0.01:
				spend[k] = draft_spend[k]
		var bill := Parliament.draft_budget(sim, draft_taxes, spend)
		if not bill.is_empty():
			var r := Parliament.tally(sim, bill)
			txt += "\n[b]%s[/b] (przewidywanie): za [color=%s]%s[/color], przeciw %s, potrzeba %s. %s" % [sim.country.constitution.lower.name,
				_hex(Style.GOOD if r.passed else Style.BAD), Politics.pct(r.yes), Politics.pct(r.no), Politics.pct(r.need),
				"Projekt ma większość." if r.passed else "[color=%s]Bez większości: trzeba negocjować głosy albo zmienić projekt.[/color]" % _hex(Style.BAD)]
			if r.rebels > 0.05:
				txt += " Buntownicy w klubie: %s." % Politics.pct(r.rebels)
	txt += "\n[color=%s]Zmiany wejdą w życie po przejściu ustawy (ok. 6 tygodni), a skutki dla gospodarki pojawią się w kolejnych miesiącach.[/color]" % _hex(Style.TEXT_DIM)
	_forecast.text = txt + src


func _kpi(title: String, value: String, col: Color) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Style.box(Style.BG_ROW, Color(1, 1, 1, 0.06), 6, 10))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	v.add_child(Style.label(title, 12, Style.TEXT_DIM))
	v.add_child(Style.label(value, 17, col, true))
	_summary.add_child(p)


func _apply() -> void:
	var spend := {}
	for k in draft_spend:
		if absf(float(draft_spend[k]) - float(_base_spend[k])) > 0.01:
			spend[k] = draft_spend[k]
	Game.apply_budget(draft_taxes.duplicate(true), spend)
	reset_draft()


static func _hex(c: Color) -> String:
	return "#" + c.to_html(false)
