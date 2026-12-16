## Panel „Parlament”: układ sił w procentach miejsc, dyscyplina i frakcje klubu gracza,
## ustawy w drodze z przewidywanym wynikiem głosowania, negocjacje, nowe projekty ustaw
## w sporach światopoglądowych i społecznych, ostatnie głosowania.
extends PanelContainer

const Style := preload("res://scripts/ui/style.gd")
const Politics := preload("res://scripts/sim/politics.gd")
const Parliament := preload("res://scripts/sim/parliament.gd")
const CabinetScreen := preload("res://scripts/ui/cabinet_screen.gd")

signal closed
signal navigate(id: String)

var _left: VBoxContainer
var _mid: VBoxContainer
var _right: VBoxContainer
var _day_labels := {}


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
	tt.add_child(Style.label("Parlament i ustawy", 22, Style.ACCENT, true))
	var con: Dictionary = Game.db.country.constitution
	tt.add_child(Style.label("Każda zmiana prawa to ustawa: konsultacje, głosowanie %s%s i vacatio legis. Do przyjęcia potrzeba %s wszystkich miejsc." % [
		con.lower["in"], (", " + String(con.upper.name)) if con.has("upper") else "", Politics.pct(float(Game.db.politics.majority_pct))], 13, Style.TEXT_DIM))
	var close := Button.new()
	close.text = "  Zamknij  "
	close.pressed.connect(func(): closed.emit())
	head.add_child(close)
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 16)
	root.add_child(cols)
	_left = _scroll_col(cols, 360, false)
	_mid = _scroll_col(cols, 0, true)
	_right = _scroll_col(cols, 430, false)
	Game.parliament_changed.connect(rebuild)
	Game.day_passed.connect(_update_days)
	rebuild()


func _scroll_col(parent: Control, w: int, expand: bool) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	if expand:
		sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		sc.custom_minimum_size.x = w
	parent.add_child(sc)
	var mc := MarginContainer.new()
	mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mc.add_theme_constant_override("margin_right", 14)
	sc.add_child(mc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	mc.add_child(v)
	return v


func rebuild() -> void:
	if not is_inside_tree():
		return
	for box in [_left, _mid, _right]:
		for c in box.get_children():
			c.queue_free()
	_day_labels = {}
	var sim = Game.sim
	_build_left(sim)
	_build_bills(sim)
	_build_new(sim)


func _update_days() -> void:
	var sim = Game.sim
	for b in sim.parl.bills:
		if _day_labels.has(int(b.id)):
			_day_labels[int(b.id)].text = _stage_text(b)


# ---------------------------------------------------------------- lewa kolumna: układ sił

func _build_left(sim) -> void:
	_left.add_child(Style.label(String(sim.country.constitution.lower.name).to_upper() + ": UDZIAŁ MIEJSC", 12, Style.TEXT_DIM, true))
	var hemi = CabinetScreen._Hemicycle.new()
	hemi.custom_minimum_size = Vector2(340, 170)
	hemi.setup(sim)
	_left.add_child(hemi)
	var cs := Politics.coalition_share(sim)
	var maj := Politics.majority_pct(sim)
	_left.add_child(_kv("Rząd", "%s / %s potrzebnych" % [Politics.pct(cs), Politics.pct(maj)], Style.GOOD if cs >= maj - 0.001 else Style.BAD))
	var rows: Array = []
	for p in sim.db.politics.parties:
		rows.append(p.id)
	rows.append("niez")
	rows.sort_custom(func(a, b): return Politics.share(sim, a) > Politics.share(sim, b))
	for pid in rows:
		var sh := Politics.share(sim, pid)
		if sh <= 0.0:
			continue
		var h := HBoxContainer.new()
		_left.add_child(h)
		var sw := ColorRect.new()
		sw.custom_minimum_size = Vector2(10, 10)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sw.color = _party_color(sim, pid)
		h.add_child(sw)
		var nm := Style.label(_party_short(sim, pid), 13)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nm)
		var role := "rząd" if pid in sim.pol.coalition else ("były koalicjant" if pid in sim.pol.left else "opozycja")
		if pid == "niez":
			role = "niezrzeszeni"
		h.add_child(Style.label(role, 12, Style.GOOD if pid in sim.pol.coalition else Style.TEXT_DIM))
		var v := Style.label(Politics.pct(sh), 13, Style.TEXT, true)
		v.custom_minimum_size.x = 58
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(v)
	_left.add_child(HSeparator.new())
	_left.add_child(Style.label("KLUB %s" % String(sim.pol.player_name).to_upper(), 12, Style.TEXT_DIM, true))
	var disc: float = sim.parl.discipline
	var dk := _kv("Dyscyplina klubowa", Style.num(disc, 0) + "/100", Style.GOOD if disc >= 70.0 else (Style.WARN if disc >= 50.0 else Style.BAD))
	dk.tooltip_text = "Im wyższa, tym mniej posłów głosuje wbrew linii klubu.\nRośnie, gdy rząd ma dobre sondaże, spada po buntach."
	_left.add_child(dk)
	for f in sim.db.laws.factions:
		var st: Dictionary = sim.parl.factions[f.id]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Style.box(Style.BG_ROW, Color(0, 0, 0, 0), 6, 8))
		card.tooltip_text = String(f.text) + "\n\n" + _stance_tip(sim, f.id)
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		_left.add_child(card)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(v)
		var h := HBoxContainer.new()
		v.add_child(h)
		var nm := Style.label(String(f.name), 14, Style.TEXT, true)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nm)
		h.add_child(Style.label(Politics.pct(Parliament.faction_share(sim, f.id)) + " miejsc", 12, Style.TEXT_DIM))
		var sat: float = st.sat
		var bar := _Bar.new()
		bar.parts = [[sat / 100.0, Style.scale_color(1.0 - sat / 100.0)]]
		bar.custom_minimum_size = Vector2(0, 6)
		v.add_child(bar)
		var txt := "zadowolenie %s" % Style.num(sat, 0)
		if int(st.low_weeks) > 0:
			txt += " · grozi rozłamem"
		v.add_child(Style.label(txt, 11, Style.BAD if sat < 30.0 else Style.TEXT_DIM))
	var partners: Array = sim.pol.coalition.filter(func(x): return x != sim.db.politics.player_party)
	if not partners.is_empty():
		_left.add_child(HSeparator.new())
		_left.add_child(Style.label("KOALICJANCI", 12, Style.TEXT_DIM, true))
		for pid in partners:
			var sat: float = sim.pol.partners[pid].sat
			var k := _kv(_party_short(sim, pid), "zadowolenie " + Style.num(sat, 0), Style.scale_color(1.0 - sat / 100.0))
			k.tooltip_text = _stance_tip(sim, pid)
			_left.add_child(k)


func _stance_tip(sim, pid: String) -> String:
	var lines: Array = ["Poglądy w sporach światopoglądowych:"]
	for t in sim.db.laws.topics:
		var stv: Array = t.stances.get(pid, [])
		if stv.is_empty():
			continue
		lines.append("  %s: %s%s" % [t.name, Parliament.lcfirst(String(t.options[int(stv[0])])), " (ważne)" if float(stv[1]) >= 0.7 else ""])
	return "\n".join(lines)


# ---------------------------------------------------------------- środek: ustawy w drodze

func _build_bills(sim) -> void:
	_mid.add_child(Style.label("USTAWY W DRODZE", 12, Style.TEXT_DIM, true))
	if sim.parl.bills.is_empty():
		var e := Style.label("Brak projektów " + String(sim.country.constitution.lower["in"]) + ". Złóż projekt po prawej albo zmień podatki i wydatki w panelu budżetu.", 13, Style.TEXT_DIM)
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_mid.add_child(e)
	for b in sim.parl.bills:
		_mid.add_child(_bill_card(sim, b))
	var bb := Button.new()
	bb.text = "Zmiana podatków lub wydatków: panel budżetu"
	bb.pressed.connect(func(): navigate.emit("budget"))
	_mid.add_child(bb)
	_mid.add_child(HSeparator.new())
	_mid.add_child(Style.label("OSTATNIE GŁOSOWANIA", 12, Style.TEXT_DIM, true))
	if sim.parl.done.is_empty():
		_mid.add_child(Style.label("Jeszcze nic nie głosowano.", 13, Style.TEXT_DIM))
	for i in range(mini(12, sim.parl.done.size())):
		var d: Dictionary = sim.parl.done[i]
		var h := HBoxContainer.new()
		_mid.add_child(h)
		var res: String = d.result
		var col := Style.GOOD if res == "obowiązuje" else (Style.BAD if res == "odrzucona" else Style.TEXT_DIM)
		var tag := Style.label(res, 12, col, true)
		tag.custom_minimum_size.x = 92
		h.add_child(tag)
		var nm := Style.label(_origin_word(sim, d) + ": " + String(d.title), 13)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		h.add_child(nm)
		if not d.votes.is_empty():
			var last: Dictionary = d.votes[d.votes.size() - 1]
			h.add_child(Style.label("za %s · przeciw %s" % [Politics.pct(last.yes), Politics.pct(last.no)], 12, Style.TEXT_DIM))
		h.tooltip_text = String(d.desc)
		h.mouse_filter = Control.MOUSE_FILTER_STOP


func _origin_word(sim, b: Dictionary) -> String:
	return "rząd" if b.origin == "gov" else _party_short(sim, b.origin)


func _stage_text(b: Dictionary) -> String:
	var st: String = Parliament.stage_name(Game.sim, String(b.stage))
	var d: int = b.days
	if b.stage == "vacatio":
		return "%s: wchodzi w życie za %d %s" % [st, d, "dzień" if d == 1 else "dni"]
	if b.stage in ["lower", "override", "upper"]:
		return "%s za %d %s" % [st, d, "dzień" if d == 1 else "dni"]
	return "%s: jeszcze %d %s" % [st, d, "dzień" if d == 1 else "dni"]


func _bill_card(sim, b: Dictionary) -> Control:
	var card := PanelContainer.new()
	var gov: bool = b.origin == "gov"
	card.add_theme_stylebox_override("panel", Style.box(Style.BG_ROW, (Style.ACCENT if gov else Style.BLUE).darkened(0.5), 8, 12))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	card.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var tag := PanelContainer.new()
	tag.add_theme_stylebox_override("panel", Style.box(Color(1, 1, 1, 0.06), Color(0, 0, 0, 0), 10, 6))
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tag.add_child(Style.label("projekt rządu" if gov else "projekt: " + _party_short(sim, b.origin), 11, Style.ACCENT if gov else Style.BLUE, true))
	h.add_child(tag)
	var title := Style.label(String(b.title), 15, Style.TEXT, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_child(title)
	var dl := Style.label(_stage_text(b), 12, Style.WARN if b.stage in ["lower", "override"] else Style.TEXT_DIM, true)
	h.add_child(dl)
	_day_labels[int(b.id)] = dl
	var desc := Style.label(String(b.desc), 12, Style.TEXT_DIM)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(desc)
	if b.stage == "vacatio":
		v.add_child(Style.label("Ustawa przyjęta. Czeka na wejście w życie.", 13, Style.GOOD))
		return card
	var r := Parliament.tally(sim, b)
	var bar := _Bar.new()
	bar.parts = [[r.yes / 100.0, Style.GOOD], [r.abst / 100.0, Style.TEXT_DIM.darkened(0.3)], [r.no / 100.0, Style.BAD]]
	bar.marker = r.need / 100.0
	bar.custom_minimum_size = Vector2(0, 12)
	v.add_child(bar)
	var verdict := "przejdzie" if r.passed else "przepadnie"
	if absf(r.yes - r.need) < 2.0:
		verdict = "na styk, " + verdict
	var res := Style.label("Przewidywany wynik: za %s, przeciw %s, wstrzyma się %s. Ustawa %s." % [
		Politics.pct(r.yes), Politics.pct(r.no), Politics.pct(r.abst), verdict], 13,
		(Style.GOOD if r.passed else Style.BAD) if (gov or b.stance == "for") else (Style.BAD if r.passed else Style.GOOD), true)
	res.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(res)
	if r.rebels > 0.05:
		v.add_child(Style.label("Buntownicy w twoim klubie: %s miejsc" % Politics.pct(r.rebels), 12, Style.WARN))
	# Jak głosują kluby
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 4)
	v.add_child(flow)
	var keys: Array = r.rows.keys()
	keys.sort_custom(func(a, c): return float(r.rows[a].share) > float(r.rows[c].share))
	for k in keys:
		var row: Dictionary = r.rows[k]
		if row.share < 0.15:
			continue
		var nm: String = _party_short(sim, k) if not k.begins_with("f_") else Parliament.faction_def(sim, k).name
		var col: Color = Style.GOOD if row.yes >= maxf(row.no, row.abst) else (Style.BAD if row.no >= row.abst else Style.TEXT_DIM)
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", Style.box(Color(col, 0.10), col.darkened(0.4), 10, 6))
		chip.add_child(Style.label("%s: za %s z %s" % [nm, Style.num(row.yes, 1), Style.num(row.share, 1)], 11, col))
		chip.tooltip_text = "%s: za %s, przeciw %s, wstrzyma się %s (z %s miejsc)" % [nm, Politics.pct(row.yes), Politics.pct(row.no), Politics.pct(row.abst), Politics.pct(row.share)]
		if k.begins_with("f_") and row.get("rebels", 0.0) > 0.05:
			chip.tooltip_text += "\nBuntownicy: " + Politics.pct(row.rebels)
		chip.mouse_filter = Control.MOUSE_FILTER_STOP
		flow.add_child(chip)
	# Działania
	var acts := HFlowContainer.new()
	acts.add_theme_constant_override("h_separation", 6)
	acts.add_theme_constant_override("v_separation", 4)
	v.add_child(acts)
	if not gov:
		var ob := OptionButton.new()
		ob.add_theme_font_size_override("font_size", 12)
		var st := ["against", "for", "free"]
		for s in ["Rząd przeciw", "Rząd popiera", "Głosowanie wolne"]:
			ob.add_item(s)
		ob.selected = st.find(String(b.stance))
		ob.tooltip_text = "Linia rządu w głosowaniu. Przy głosowaniu wolnym posłowie głosują według sumienia, a frakcje nie mają żalu."
		ob.item_selected.connect(func(i): Game.parliament_action(func(s): Parliament.set_stance(s, b, st[i])))
		acts.add_child(ob)
	if b.stance != "free":
		var cb := CheckBox.new()
		cb.text = "Dyscyplina klubowa"
		cb.button_pressed = b.whip
		cb.add_theme_font_size_override("font_size", 12)
		cb.tooltip_text = "Z dyscypliną mniej posłów się buntuje, ale buntownicy tracą zaufanie do kierownictwa, a frakcje mają żal.\nBez dyscypliny posłowie głosują według sumienia."
		cb.toggled.connect(func(on): Game.parliament_action(func(s): Parliament.set_whip(s, b, on)))
		acts.add_child(cb)
	if gov and b.stage == "consult":
		var sk := Button.new()
		sk.text = "Pomiń konsultacje"
		sk.add_theme_font_size_override("font_size", 12)
		sk.tooltip_text = "Szybciej " + String(sim.country.constitution.lower.to) + ", ale opozycja krytykuje pośpiech (mniejsze poparcie, opozycja bardziej przeciw)."
		sk.pressed.connect(func(): Game.parliament_action(func(s): Parliament.skip_consult(s, b)))
		acts.add_child(sk)
	if gov and not b.urgent and b.stage in ["consult", "lower"]:
		var ur := Button.new()
		ur.text = "Tryb pilny"
		ur.add_theme_font_size_override("font_size", 12)
		ur.tooltip_text = "%s głosuje po %d dniach. Kosztuje trochę poparcia i głosów opozycji." % [sim.country.constitution.lower.name, int(sim.db.laws.stages.lower_urgent)]
		ur.pressed.connect(func(): Game.parliament_action(func(s): Parliament.set_urgent(s, b)))
		acts.add_child(ur)
	var mb := MenuButton.new()
	mb.text = "Negocjuj głosy ▾"
	mb.flat = false
	mb.add_theme_font_size_override("font_size", 12)
	mb.tooltip_text = "Pakiet dla wyborców klubu w zamian za poparcie. Pieniądze wchodzą do budżetu razem z ustawą."
	var pm := mb.get_popup()
	pm.add_theme_font_override("font", Style.font())
	var ids: Array = []
	for p in sim.db.politics.parties:
		if p.id == sim.db.politics.player_party or Politics.share(sim, p.id) < 0.5 or Parliament.deal_line(sim, p.id) == "":
			continue
		var line := Parliament.deal_line(sim, p.id)
		var done: bool = p.id in b.deals
		pm.add_item("%s: %s, %s mld %s rocznie%s" % [p.short, sim.db.laws.deal_text.get(line, line),
			Style.num(Parliament.deal_cost(sim, p.id), 1), sim.cur(), "  ✓" if done else ""])
		pm.set_item_disabled(pm.item_count - 1, done)
		ids.append(p.id)
	pm.id_pressed.connect(func(i): Game.parliament_action(func(s): Parliament.negotiate(s, b, ids[i])))
	acts.add_child(mb)
	if not b.deals.is_empty():
		var names: Array = []
		for pid in b.deals:
			names.append(_party_short(sim, pid))
		acts.add_child(Style.label("Umowy: " + ", ".join(names), 12, Style.ACCENT))
	if gov:
		var wd := Button.new()
		wd.text = "Wycofaj"
		wd.add_theme_font_size_override("font_size", 12)
		wd.pressed.connect(func(): Game.parliament_action(func(s): Parliament.withdraw(s, b)))
		acts.add_child(wd)
	return card


# ---------------------------------------------------------------- prawa kolumna: nowe projekty

func _build_new(sim) -> void:
	_right.add_child(Style.label("SPORY ŚWIATOPOGLĄDOWE I SPOŁECZNE", 12, Style.TEXT_DIM, true))
	var note := Style.label("Mało kosztują budżet, ale mocno dzielą wyborców i partie. Pasek pokazuje, ilu %s popiera każdą opcję. Kliknij opcję, żeby złożyć projekt." % sim.country.people, 12, Style.TEXT_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_right.add_child(note)
	var palette := [Color(0.47, 0.36, 0.7), Color(0.35, 0.55, 0.8), Color(0.4, 0.72, 0.62), Color(0.88, 0.7, 0.35)]
	for t in sim.db.laws.topics:
		var cur: int = sim.parl.laws[t.id]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Style.box(Style.BG_ROW, Color(0, 0, 0, 0), 6, 10))
		_right.add_child(card)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		card.add_child(v)
		var h := HBoxContainer.new()
		v.add_child(h)
		var nm := Style.label(String(t.name), 15, Style.TEXT, true)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.tooltip_text = String(t.note) + "\nWaga dla wyborców: " + _salience_word(float(t.salience))
		nm.mouse_filter = Control.MOUSE_FILTER_STOP
		h.add_child(nm)
		var pend := Parliament.pending_on_topic(sim, t.id)
		if not pend.is_empty():
			h.add_child(Style.label("projekt " + String(sim.country.constitution.lower["in"]), 11, Style.WARN, true))
		var law := Style.label("Prawo: " + String(t.options[cur]), 12, Style.ACCENT)
		law.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(law)
		var bar := _Bar.new()
		var parts: Array = []
		for i in range(t.opinion.size()):
			parts.append([float(t.opinion[i]) / 100.0, palette[i] if i != cur else palette[i].lightened(0.25)])
		bar.parts = parts
		bar.custom_minimum_size = Vector2(0, 8)
		bar.tooltip_text = _opinion_tip(t)
		bar.mouse_filter = Control.MOUSE_FILTER_STOP
		v.add_child(bar)
		var opts := VBoxContainer.new()
		opts.add_theme_constant_override("separation", 2)
		v.add_child(opts)
		for i in range(t.options.size()):
			var ob := Button.new()
			ob.text = "%s  ·  %d%%" % [t.options[i], int(t.opinion[i])]
			ob.alignment = HORIZONTAL_ALIGNMENT_LEFT
			ob.add_theme_font_size_override("font_size", 12)
			ob.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			ob.clip_text = true
			ob.disabled = i == cur or not pend.is_empty()
			ob.tooltip_text = _option_tip(sim, t, i)
			var sw := ColorRect.new()
			sw.color = palette[i]
			sw.custom_minimum_size = Vector2(4, 0)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			row.add_child(sw)
			ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(ob)
			opts.add_child(row)
			var tid: String = t.id
			var opt := i
			ob.pressed.connect(func(): Game.parliament_action(func(s): Parliament.submit_social(s, tid, opt)))


func _salience_word(s: float) -> String:
	return "bardzo duża" if s >= 0.8 else ("duża" if s >= 0.5 else ("średnia" if s >= 0.3 else "mała"))


func _opinion_tip(t: Dictionary) -> String:
	var lines: Array = ["Opinia publiczna (sondaże 2019–2020, przybliżenie):"]
	for i in range(t.options.size()):
		lines.append("  %d%%  %s" % [int(t.opinion[i]), t.options[i]])
	return "\n".join(lines)


func _option_tip(sim, t: Dictionary, i: int) -> String:
	var cur: int = sim.parl.laws[t.id]
	if i == cur:
		return "Obecne prawo."
	var b := {"kind": "social", "topic": t.id, "option": i, "from": cur, "origin": "gov", "stance": "for",
		"whip": true, "urgent": false, "skipped": false, "deals": [], "taxes": {}, "spend": {}}
	var r := Parliament.tally(sim, b)
	var lines: Array = ["Projekt rządu: %s" % t.options[i],
		"Przewidywany wynik: za %s, przeciw %s (potrzeba %s) – %s" % [Politics.pct(r.yes), Politics.pct(r.no), Politics.pct(r.need), "przejdzie" if r.passed else "przepadnie"]]
	if r.rebels > 0.05:
		lines.append("Buntownicy w klubie: %s miejsc" % Politics.pct(r.rebels))
	var fx: Dictionary = t.get("effects", {}).get(str(i), {})
	if not fx.is_empty():
		lines.append("Skutki gospodarcze: " + _fx_text(fx))
	lines.append("")
	lines.append("Kto za tą opcją (preferuje ją):")
	var fans: Array = []
	for pid in t.stances:
		if int(t.stances[pid][0]) == i:
			fans.append(_party_short(sim, pid) if not pid.begins_with("f_") else Parliament.faction_def(sim, pid).name)
	lines.append("  " + (", ".join(fans) if not fans.is_empty() else "nikt " + String(sim.country.constitution.lower["in"])))
	return "\n".join(lines)


func _fx_text(fx: Dictionary) -> String:
	var out: Array = []
	if fx.has("cons_pct"):
		out.append("konsumpcja %s%%" % Style.signed(float(fx.cons_pct), 1))
	if fx.has("invest_pct"):
		out.append("inwestycje %s%%" % Style.signed(float(fx.invest_pct), 1))
	if fx.has("energy_infl"):
		out.append("inflacja przez 2 lata %s pkt rocznie" % Style.signed(float(fx.energy_infl), 2))
	if fx.has("revenue"):
		out.append("dochody budżetu %s mld %s" % [Style.signed(float(fx.revenue), 1), Game.sim.cur()])
	if fx.has("spend_admin"):
		out.append("wydatki %s mld %s" % [Style.signed(float(fx.spend_admin), 1), Game.sim.cur()])
	return ", ".join(out)


# ---------------------------------------------------------------- pomocnicze

func _party_short(sim, pid: String) -> String:
	if pid == "niez":
		return "Niezrzeszeni"
	return String(Politics.party(sim, pid).short)


func _party_color(sim, pid: String) -> Color:
	if pid == "niez":
		return Color(0.6, 0.6, 0.6)
	return Color(String(Politics.party(sim, pid).color))


func _kv(k: String, v: String, col: Color = Style.TEXT) -> Control:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_STOP
	var a := Style.label(k, 13, Style.TEXT_DIM)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(a)
	h.add_child(Style.label(v, 14, col, true))
	return h


## Pasek złożony z części [udział 0..1, kolor], opcjonalnie z kreską progu (marker 0..1).
class _Bar extends Control:
	var parts: Array = []
	var marker := -1.0

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.06))
		var x := 0.0
		for p in parts:
			var w: float = size.x * clampf(float(p[0]), 0.0, 1.0)
			draw_rect(Rect2(Vector2(x, 0), Vector2(w, size.y)), p[1])
			x += w
		if marker >= 0.0:
			var mx := size.x * marker
			draw_line(Vector2(mx, -3), Vector2(mx, size.y + 3), Color.WHITE, 2.0)
