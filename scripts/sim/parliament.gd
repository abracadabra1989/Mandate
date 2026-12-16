## Parlament i ustawy: projekty rządu i opozycji, ścieżka ustawy (konsultacje, Sejm, Senat,
## vacatio legis), głosowania klubów z dyscypliną i buntownikami, frakcje partii gracza,
## reakcje koalicjantów i opozycji, negocjowanie głosów, prawo obowiązujące w sporach światopoglądowych.
## Do przyjęcia ustawy potrzeba 51% wszystkich miejsc (głosy „za”). Stan w sim.parl.
extends RefCounted

const Politics := preload("res://scripts/sim/politics.gd")
const Budget := preload("res://scripts/sim/budget.gd")

## Nazwy etapów z izbami kraju (np. Sejm i Senat, Bundestag i Bundesrat).
static func stage_name(sim, stage: String) -> String:
	var c: Dictionary = sim.db.country.constitution
	match stage:
		"consult":
			return "Konsultacje"
		"lower":
			return "Głosowanie: " + String(c.lower.name)
		"upper":
			return String(c.upper.name) if c.has("upper") else ""
		"override":
			return "%s po wecie: %s" % [c.lower.name, c.upper.name] if c.has("upper") else ""
		"vacatio":
			return "Vacatio legis"
	return stage


static func lower_name(sim) -> String:
	return String(sim.db.country.constitution.lower.name)


static func has_upper(sim) -> bool:
	return sim.db.country.constitution.has("upper")
const SOCIAL_LINES := ["pensions", "family", "social", "health", "education"]


static func setup(sim) -> void:
	var d: Dictionary = sim.db.laws
	var laws := {}
	for t in d.topics:
		laws[t.id] = int(t.current)
	var factions := {}
	for f in d.factions:
		factions[f.id] = {"sat": 60.0, "mood": 0.0, "low_weeks": 0, "w": float(f.share)}
	sim.parl = {
		"laws": laws, "bills": [], "done": [], "factions": factions,
		"discipline": 80.0, "next_id": 1, "cooldown": {},
	}
	for p in sim.pol.partners:
		sim.pol.partners[p]["mood"] = 0.0
	sim.law_fx = law_effects(sim)


# ---------------------------------------------------------------- odczyty

static func topic(sim, tid: String) -> Dictionary:
	for t in sim.db.laws.topics:
		if t.id == tid:
			return t
	return {}


static func faction_def(sim, fid: String) -> Dictionary:
	for f in sim.db.laws.factions:
		if f.id == fid:
			return f
	return {}


## Udział frakcji partii gracza w całym parlamencie, w procentach.
static func faction_share(sim, fid: String) -> float:
	var tot := 0.0
	for k in sim.parl.factions:
		tot += float(sim.parl.factions[k].w)
	var pp: String = sim.db.politics.player_party
	return Politics.share(sim, pp) * float(sim.parl.factions[fid].w) / maxf(tot, 0.001)


static func party_econ(sim, pid: String) -> float:
	if pid.begins_with("f_"):
		return float(faction_def(sim, pid).econ)
	return float(Politics.party(sim, pid).get("econ", 0))


static func pending_on_topic(sim, tid: String) -> Dictionary:
	for b in sim.parl.bills:
		if b.kind == "social" and b.topic == tid:
			return b
	return {}


static func find(sim, bill_id: int) -> Dictionary:
	for b in sim.parl.bills:
		if int(b.id) == bill_id:
			return b
	return {}


## Koszt pakietu dla wyborców partii (mld zł rocznie): mniej więcej 0,6 mld za każdy procent miejsc.
static func deal_cost(sim, pid: String) -> float:
	return snappedf(maxf(0.5, 0.6 * Politics.share(sim, pid)), 0.1)


static func deal_line(sim, pid: String) -> String:
	return String(sim.db.laws.deal_lines.get(pid, ""))


## Skutki gospodarcze obowiązującego prawa (sumy z opcji tematów).
static func law_effects(sim) -> Dictionary:
	var fx := {"cons_pct": 0.0, "invest_pct": 0.0, "energy_infl": 0.0, "revenue": 0.0, "spend_admin": 0.0}
	for t in sim.db.laws.topics:
		var o: Dictionary = t.get("effects", {}).get(str(sim.parl.laws[t.id]), {})
		for k in o:
			fx[k] = float(fx.get(k, 0.0)) + float(o[k])
	return fx


# ---------------------------------------------------------------- tworzenie projektów

static func _new_bill(sim, kind: String, origin: String) -> Dictionary:
	var b := {
		"id": 0, "kind": kind, "origin": origin, "title": "", "desc": "",
		"taxes": {}, "spend": {}, "topic": "", "option": -1, "from": -1,
		"stage": "consult" if origin == "gov" else "lower", "days": 0,
		"urgent": false, "skipped": false, "whip": true, "stance": "for" if origin == "gov" else "against",
		"deals": [], "votes": [], "submitted": sim.Cal.format(sim.date), "result": "",
	}
	var st: Dictionary = sim.db.laws.stages
	b.days = int(st.consult) if b.stage == "consult" else int(st.lower)
	return b


## Rządowy projekt zmian w podatkach i wydatkach. new_taxes to pełny zestaw stawek,
## new_spend tylko zmienione pozycje. Zapisujemy różnice, więc kilka ustaw może iść naraz.
static func submit_budget(sim, new_taxes: Dictionary, new_spend: Dictionary) -> Dictionary:
	var b := draft_budget(sim, new_taxes, new_spend)
	if b.is_empty():
		return {}
	_register(sim, b)
	sim.add_news("Rząd przyjął projekt ustawy „%s” i kieruje go do konsultacji." % b.title, "politics")
	return b


static func _register(sim, b: Dictionary) -> void:
	b.id = int(sim.parl.next_id)
	sim.parl.next_id = int(sim.parl.next_id) + 1
	sim.parl.bills.append(b)


## Projekt bez składania (do prognozy w panelu budżetu).
static func draft_budget(sim, new_taxes: Dictionary, new_spend: Dictionary) -> Dictionary:
	var diff := {}
	var parts: Array = []
	for t in new_taxes:
		for p in new_taxes[t]:
			if absf(float(new_taxes[t][p]) - float(sim.tax_params[t][p])) > 0.0001:
				if not diff.has(t):
					diff[t] = {}
				diff[t][p] = float(new_taxes[t][p])
				if not (String(_tax_name(sim, t)) in parts):
					parts.append(_tax_name(sim, t))
	var spend := {}
	for k in new_spend:
		if absf(float(new_spend[k]) - float(sim.spend_target[k])) > 0.01:
			spend[k] = float(new_spend[k])
	if diff.is_empty() and spend.is_empty():
		return {}
	var b := _new_bill(sim, "budget", "gov")
	if not spend.is_empty():
		parts.append("wydatki")
	b.taxes = diff
	b.spend = spend
	b.title = "Nowelizacja budżetu: " + ", ".join(parts)
	b.desc = budget_desc(sim, b)
	return b


static func _tax_name(sim, tid: String) -> String:
	for t in sim.db.budget.taxes:
		if t.id == tid:
			return t.name
	return tid


static func _spend_name(sim, sid: String) -> String:
	for s in sim.db.budget.spending:
		if s.id == sid:
			return s.name
	return sid


static func _param_def(sim, tid: String, pid: String) -> Dictionary:
	for t in sim.db.budget.taxes:
		if t.id == tid:
			for p in t.params:
				if p.id == pid:
					return p
	return {}


static func budget_desc(sim, b: Dictionary) -> String:
	var lines: Array = []
	for t in b.taxes:
		for p in b.taxes[t]:
			var pd := _param_def(sim, t, p)
			var unit: String = String(pd.get("unit", "")).replace("% obecnej", "%")
			lines.append("%s, %s: %s → %s %s" % [_tax_name(sim, t), String(pd.get("name", p)).to_lower(),
				_fmt(float(sim.tax_params[t][p])), _fmt(float(b.taxes[t][p])), unit])
	for s in b.spend:
		lines.append("%s: %s → %s mld %s" % [_spend_name(sim, s), _fmt(float(sim.spend_target[s])), _fmt(float(b.spend[s])), sim.cur()])
	return "\n".join(lines)


static func lcfirst(x: String) -> String:
	return x.substr(0, 1).to_lower() + x.substr(1)


static func _fmt(v: float) -> String:
	if absf(v - round(v)) < 0.001:
		return str(int(round(v)))
	return String.num(v, 2).replace(".", ",")


## Projekt ustawy światopoglądowej lub społecznej: zmiana prawa w temacie na wybraną opcję.
static func submit_social(sim, tid: String, option: int, origin: String = "gov") -> Dictionary:
	var t := topic(sim, tid)
	if t.is_empty() or option == int(sim.parl.laws[tid]) or not pending_on_topic(sim, tid).is_empty():
		return {}
	var b := _new_bill(sim, "social", origin)
	b.topic = tid
	b.option = option
	b.from = int(sim.parl.laws[tid])
	b.title = "%s: %s" % [t.name, lcfirst(String(t.options[option]))]
	b.desc = "Obecnie: %s.\nPo zmianie: %s." % [t.options[b.from], t.options[option]]
	_register(sim, b)
	if origin == "gov":
		sim.add_news("Rząd przyjął projekt ustawy: %s." % b.title, "politics")
	else:
		sim.add_news(("%s składa " + String(sim.db.country.constitution.lower["in"]) + " projekt ustawy: %s. Rząd jest przeciw, chyba że zmienisz stanowisko.") % [Politics.party(sim, origin).short, b.title], "politics")
	return b


# ---------------------------------------------------------------- decyzje gracza w trakcie

static func skip_consult(sim, b: Dictionary) -> void:
	if b.stage != "consult":
		return
	b.skipped = true
	b.stage = "lower"
	b.days = int(sim.db.laws.stages.lower_urgent if b.urgent else sim.db.laws.stages.lower)
	sim.pol.shock -= 0.3
	sim.add_news("Rząd pomija konsultacje projektu „%s”. Opozycja i organizacje społeczne krytykują pośpiech." % b.title, "politics")


static func set_urgent(sim, b: Dictionary) -> void:
	if b.urgent or not (b.stage in ["consult", "lower"]) or b.origin != "gov":
		return
	b.urgent = true
	if b.stage == "lower":
		b.days = mini(int(b.days), int(sim.db.laws.stages.lower_urgent))
	sim.pol.shock -= 0.3
	sim.add_news("Projekt „%s” w trybie pilnym. Opozycja: „ustawa pisana na kolanie”." % b.title, "politics")


static func set_whip(_sim, b: Dictionary, on: bool) -> void:
	b.whip = on


## Stanowisko rządu wobec projektu opozycji: "for", "against" albo "free" (głosowanie bez dyscypliny).
static func set_stance(_sim, b: Dictionary, stance: String) -> void:
	if b.origin != "gov":
		b.stance = stance


## Pakiet dla wyborców partii w zamian za poparcie (pieniądze wejdą z ustawą).
static func negotiate(sim, b: Dictionary, pid: String) -> bool:
	if pid in b.deals or deal_line(sim, pid) == "" or b.stage == "vacatio":
		return false
	b.deals.append(pid)
	if sim.pol.partners.has(pid) and pid in sim.pol.coalition:
		sim.pol.partners[pid].mood = float(sim.pol.partners[pid].mood) + 4.0
	sim.add_news(("Rząd dogaduje się z klubem %s: %s (%s mld " + sim.cur() + " rocznie) w zamian za głosy.") % [
		Politics.party(sim, pid).short, sim.db.laws.deal_text.get(deal_line(sim, pid), "pieniądze"), _fmt(deal_cost(sim, pid))], "politics")
	return true


static func withdraw(sim, b: Dictionary) -> void:
	if b.origin != "gov":
		return
	sim.parl.bills.erase(b)
	b.result = "wycofana"
	_archive(sim, b)
	sim.pol.shock -= 0.2
	sim.add_news("Rząd wycofuje projekt „%s”." % b.title, "politics")


# ---------------------------------------------------------------- głosowanie

## Wskaźniki projektu budżetowego: zmiana podatków i wydatków socjalnych w %, zmiana deficytu w % PKB.
static func budget_metrics(sim, b: Dictionary) -> Dictionary:
	var taxes := merged_taxes(sim, b)
	var cur := Budget.total(sim.revenue)
	var nw := Budget.total(Budget.revenues(sim, taxes))
	var d_spend := 0.0
	var soc0 := 0.0
	var soc1 := 0.0
	for k in sim.spend_target:
		var a: float = sim.spend_target[k]
		var v: float = float(b.spend.get(k, a))
		d_spend += v - a
		if k in SOCIAL_LINES:
			soc0 += a
			soc1 += v
	for pid in b.deals:
		d_spend += deal_cost(sim, pid)
	return {
		"d_tax_pct": 100.0 * (nw - cur) / maxf(cur, 1.0),
		"d_social_pct": 100.0 * (soc1 - soc0) / maxf(soc0, 1.0),
		"d_def_gdp": 100.0 * (d_spend - (nw - cur)) / float(sim.e.gdp_nom),
		"taxes": taxes, "d_rev": nw - cur, "d_spend": d_spend,
	}


static func merged_taxes(sim, b: Dictionary) -> Dictionary:
	var t: Dictionary = sim.tax_params.duplicate(true)
	for k in b.taxes:
		for p in b.taxes[k]:
			t[k][p] = float(b.taxes[k][p])
	return t


## Jak bardzo klub (albo frakcja) chce tej ustawy sam z siebie, bez dyscypliny i układu sił (-1..+1 i więcej).
static func preference(sim, b: Dictionary, pid: String, m: Dictionary) -> float:
	if b.kind == "social":
		var t := topic(sim, b.topic)
		var stv: Array = t.stances.get(pid, [b.from, 0.0])
		var p: int = int(stv[0])
		var w: float = float(stv[1])
		var delta := float(absi(int(b.option) - p) - absi(int(b.from) - p))
		return -0.8 * w * delta
	var e := party_econ(sim, pid) / 100.0
	var tax_k := 0.12 if e > 0.0 else 0.05
	var s: float = -e * float(m.d_tax_pct) * tax_k - e * float(m.d_social_pct) * 0.04
	s -= maxf(0.0, float(m.d_def_gdp)) * (0.15 + maxf(0.0, e) * 0.3)
	# Koalicjanci pilnują swoich żądań z umowy koalicyjnej.
	var pd := Politics.partner_def(sim, pid)
	if not pd.is_empty():
		var over := {"taxes": m.taxes, "spend": _spend_after(sim, b), "deficit": sim.deficit_pct() + float(m.d_def_gdp)}
		for d in pd.demands:
			if d.type == "ministry":
				continue
			var before := Politics.demand_met(sim, pid, d)
			var after := Politics.demand_met(sim, pid, d, over)
			if before and not after:
				s -= 0.9
			elif after and not before:
				s += 0.4
			elif not after:
				s -= 0.2
	return s


static func _spend_after(sim, b: Dictionary) -> Dictionary:
	var sp: Dictionary = sim.spend_target.duplicate()
	for k in b.spend:
		sp[k] = float(b.spend[k])
	for pid in b.deals:
		var line := deal_line(sim, pid)
		sp[line] = float(sp[line]) + deal_cost(sim, pid)
	return sp


static func _split(s: float) -> Array:
	var f := clampf(0.5 + s, 0.0, 1.0)
	var a := 1.0 - f
	var ab := minf(f, a) * 0.4
	if f >= a:
		a -= ab
	else:
		f -= ab
	return [f, a, ab]


## Przewidywany (noise = false) albo prawdziwy wynik głosowania. Wynik w procentach wszystkich miejsc.
static func tally(sim, b: Dictionary, noise: bool = false) -> Dictionary:
	var m := budget_metrics(sim, b) if b.kind == "budget" else {}
	var g := 1.0 if b.stance == "for" else (-1.0 if b.stance == "against" else 0.0)
	var pp: String = sim.db.politics.player_party
	var rows := {}
	var tot := [0.0, 0.0, 0.0]
	var rebels := 0.0
	# Frakcje partii gracza
	for fid in sim.parl.factions:
		var fs := faction_share(sim, fid)
		var pref := preference(sim, b, fid, m)
		if noise:
			pref += sim.rng.randfn(0.0, 0.05)
		var v: Array
		var reb := 0.0
		if g == 0.0:
			v = _split(pref + 0.1)
		else:
			var c := maxf(0.0, -g * pref - 0.15)
			var disc: float = float(sim.parl.discipline) / 100.0 if b.whip else 0.4
			var sat: float = sim.parl.factions[fid].sat
			reb = clampf(c * (1.0 - disc) * 1.5 + maxf(0.0, 35.0 - sat) / 150.0, 0.0, 0.9)
			var follow := 1.0 - reb
			v = [follow, reb * 0.6, reb * 0.4] if g > 0.0 else [reb * 0.6, follow, reb * 0.4]
		rows[fid] = {"share": fs, "yes": v[0] * fs, "no": v[1] * fs, "abst": v[2] * fs, "rebels": reb * fs, "pref": pref}
		rebels += reb * fs
	# Pozostałe kluby
	var others: Array = []
	for p in sim.db.politics.parties:
		if p.id != pp:
			others.append(p.id)
	others.append("niez")
	for pid in others:
		var sh := Politics.share(sim, pid)
		if sh <= 0.0:
			continue
		var pref := preference(sim, b, pid, m) if pid != "niez" else 0.0
		var s := pref
		if pid in sim.pol.coalition:
			var sat: float = sim.pol.partners[pid].sat if sim.pol.partners.has(pid) else 60.0
			if b.kind == "social":
				# W sporach światopoglądowych koalicjant broni swojej tożsamości mocniej niż linii rządu.
				s = pref * 1.3 + g * (0.1 + sat / 100.0 * 0.5)
			else:
				s += g * (0.2 + sat / 100.0 * 0.7)
		elif pid == b.origin:
			s += 2.0
		else:
			s -= g * (0.45 if b.kind == "budget" else 0.3)
			if b.urgent:
				s -= 0.15 * g
			if b.skipped:
				s -= 0.1 * g
		if pid in b.deals:
			s += 0.7
		if noise:
			s += sim.rng.randfn(0.0, 0.08)
		var v := _split(s)
		rows[pid] = {"share": sh, "yes": v[0] * sh, "no": v[1] * sh, "abst": v[2] * sh, "s": s, "pref": pref}
	for k in rows:
		tot[0] += rows[k].yes
		tot[1] += rows[k].no
		tot[2] += rows[k].abst
	var need := Politics.majority_pct(sim)
	return {"yes": tot[0], "no": tot[1], "abst": tot[2], "rows": rows, "rebels": rebels,
		"passed": tot[0] >= need - 0.001, "need": need}


# ---------------------------------------------------------------- czas

## Wywoływane codziennie. Zwraca true, gdy któraś ustawa zmieniła etap (do odświeżenia interfejsu).
static func step_day(sim) -> bool:
	if not sim.pol.formed:
		return false
	var changed := false
	for b in sim.parl.bills.duplicate():
		b.days = int(b.days) - 1
		if b.days <= 0:
			_advance(sim, b)
			changed = true
	return changed


static func _advance(sim, b: Dictionary) -> void:
	var st: Dictionary = sim.db.laws.stages
	match String(b.stage):
		"consult":
			b.stage = "lower"
			b.days = int(st.lower_urgent if b.urgent else st.lower)
			sim.add_news("Koniec konsultacji projektu „%s”. Projekt trafia %s." % [b.title, sim.db.country.constitution.lower.to], "politics")
		"lower", "override":
			var r := _vote(sim, b, "lower")
			if r.passed:
				b.stage = "upper" if b.stage == "lower" and has_upper(sim) else "vacatio"
				b.days = int(st.upper_urgent if b.urgent else st.upper) if b.stage == "upper" else int(st.vacatio)
			else:
				_fail(sim, b, r)
		"upper":
			var r := _vote(sim, b, "upper")
			if r.passed:
				b.stage = "vacatio"
				b.days = int(st.vacatio)
			else:
				b.stage = "override"
				b.days = int(st.override)
				var c: Dictionary = sim.db.country.constitution
				sim.add_news("%s odrzucił ustawę „%s”. Wraca %s, który może odrzucić weto." % [c.upper.name, b.title, c.lower.to], "politics")
		"vacatio":
			sim.parl.bills.erase(b)
			_enact(sim, b)


static func _vote(sim, b: Dictionary, chamber: String) -> Dictionary:
	var r := tally(sim, b, true)
	b.votes.append({"chamber": chamber, "date": sim.Cal.format(sim.date), "yes": r.yes, "no": r.no,
		"abst": r.abst, "rebels": r.rebels, "passed": r.passed})
	var res := "przyjął" if r.passed else "odrzucił"
	var c: Dictionary = sim.db.country.constitution
	var who: String = c.lower.name if chamber == "lower" else c.upper.name
	sim.add_news("%s %s ustawę „%s”: za %s, przeciw %s, wstrzymało się %s." % [who, res, b.title,
		Politics.pct(r.yes), Politics.pct(r.no), Politics.pct(r.abst)], "politics" if r.passed == (b.origin == "gov") else "alarm")
	if chamber != "lower":
		return r
	# Reakcje: bunt we własnym klubie, koalicjant przeciw rządowi.
	var g := 1.0 if b.stance == "for" else (-1.0 if b.stance == "against" else 0.0)
	if g != 0.0 and b.whip and r.rebels > 0.3:
		sim.parl.discipline = maxf(20.0, float(sim.parl.discipline) - r.rebels * 1.5)
		var names: Array = []
		for fid in sim.parl.factions:
			var row: Dictionary = r.rows[fid]
			if row.rebels > 0.2:
				names.append(faction_def(sim, fid).name)
				sim.parl.factions[fid].mood = float(sim.parl.factions[fid].mood) - minf(12.0, row.rebels * 4.0)
		sim.add_news("Bunt w klubie %s: %s miejsc głosowało wbrew dyscyplinie (%s)." % [
			sim.pol.player_name, Politics.pct(r.rebels), ", ".join(names)], "alarm")
	for pid in sim.pol.coalition:
		if not r.rows.has(pid) or pid == sim.db.politics.player_party:
			continue
		var row: Dictionary = r.rows[pid]
		var against_line: float = row.no if g > 0.0 else (row.yes if g < 0.0 else 0.0)
		if against_line > row.share * 0.5:
			sim.add_news("Koalicjant %s zagłosował wbrew rządowi." % Politics.party(sim, pid).short, "alarm")
	return r


static func _fail(sim, b: Dictionary, r: Dictionary) -> void:
	sim.parl.bills.erase(b)
	b.result = "odrzucona"
	_archive(sim, b)
	if b.kind == "social":
		# Ten sam temat wraca najwcześniej za rok.
		sim.parl.cooldown[b.topic] = sim.days + 365
	if b.origin == "gov":
		sim.pol.shock -= 1.2
		var miss: float = r.need - r.yes
		sim.add_news("Porażka rządu: do większości zabrakło %s miejsc. Media piszą o słabości premiera." % Politics.pct(miss), "alarm")


static func _archive(sim, b: Dictionary) -> void:
	sim.parl.done.push_front(b)
	while sim.parl.done.size() > 30:
		sim.parl.done.pop_back()


## Ustawa wchodzi w życie.
static func _enact(sim, b: Dictionary) -> void:
	b.result = "obowiązuje"
	_archive(sim, b)
	if b.kind == "budget":
		var spend: Dictionary = b.spend.duplicate()
		for pid in b.deals:
			var line := deal_line(sim, pid)
			spend[line] = float(spend.get(line, sim.spend_target[line])) + deal_cost(sim, pid)
		sim.enact_budget(merged_taxes(sim, b), spend, b.title)
	else:
		_enact_social(sim, b)
		for pid in b.deals:
			var line := deal_line(sim, pid)
			sim.spend_target[line] = float(sim.spend_target[line]) + deal_cost(sim, pid)
	if b.origin != "gov" and b.stance == "against":
		sim.pol.shock -= 1.5
		sim.add_news("Opozycja przegłosowała rząd: ustawa „%s” wchodzi w życie wbrew stanowisku rządu." % b.title, "alarm")


static func _enact_social(sim, b: Dictionary) -> void:
	var t := topic(sim, b.topic)
	var old_fx := law_effects(sim)
	var cur := int(b.from)
	var nw := int(b.option)
	sim.parl.laws[b.topic] = nw
	var fx := law_effects(sim)
	sim.law_fx = fx
	# Jednorazowe skutki: koszty i oszczędności budżetu, ceny energii rozłożone na 2 lata.
	var d_admin: float = float(fx.spend_admin) - float(old_fx.spend_admin)
	if absf(d_admin) > 0.001:
		sim.spend_target.admin = float(sim.spend_target.admin) + d_admin
	var d_en: float = float(fx.energy_infl) - float(old_fx.energy_infl)
	if absf(d_en) > 0.001:
		sim.price_shocks.append({"per_month": d_en * 2.0 / 24.0, "left": 24})
	sim.revenue = Budget.revenues(sim)
	# Opinia publiczna: ilu ludzi jest bliżej nowego prawa niż starego.
	var op: Array = t.opinion
	var d_pub := _public(op, nw) - _public(op, cur)
	var sal: float = t.salience
	sim.pol.shock += 0.045 * sal * d_pub
	sim.add_news("Wchodzi w życie ustawa: %s. %s" % [String(t.options[nw]), _opinion_word(d_pub)], "politics")
	var opp := 0.0
	for i in range(op.size()):
		if (nw > cur and i <= cur) or (nw < cur and i >= cur):
			opp += float(op[i])
	var key := "up" if nw > cur else "down"
	if opp * sal >= 15.0 and t.has("protest") and t.protest.has(key):
		sim.pol.shock -= 0.5 + 0.02 * opp * sal
		sim.add_news(String(t.protest[key]), "alarm")
	# Frakcje i koalicjanci pamiętają, czy ustawa była po ich myśli.
	for fid in sim.parl.factions:
		var f: Dictionary = sim.parl.factions[fid]
		f.mood = float(f.mood) - _away(t, fid, cur, nw) * 10.0
	for pid in sim.pol.coalition:
		if sim.pol.partners.has(pid):
			var p: Dictionary = sim.pol.partners[pid]
			p.mood = float(p.mood) - _away(t, pid, cur, nw) * 12.0


static func _away(t: Dictionary, pid: String, cur: int, nw: int) -> float:
	var stv: Array = t.stances.get(pid, [cur, 0.0])
	return float(stv[1]) * float(absi(nw - int(stv[0])) - absi(cur - int(stv[0])))


static func _public(op: Array, x: int) -> float:
	var s := 0.0
	for i in range(op.size()):
		s -= float(op[i]) * absi(x - i)
	return s


static func _opinion_word(d: float) -> String:
	if d > 20.0:
		return "Większość Polaków przyjmuje zmianę dobrze."
	if d > 0.0:
		return "Społeczeństwo jest podzielone, ale zmiana ma lekką przewagę zwolenników."
	if d > -20.0:
		return "Społeczeństwo jest podzielone, przeciwników jest nieco więcej."
	return "Większość Polaków jest przeciw tej zmianie."


## Co tydzień: dyscyplina w klubie, nastroje frakcji, ewentualny rozłam.
static func step_week(sim) -> void:
	if not sim.pol.formed:
		return
	var sup_gap: float = float(sim.pol.support) - Politics.base_support(sim)
	var target := clampf(75.0 + sup_gap * 0.8, 30.0, 95.0)
	sim.parl.discipline += (target - float(sim.parl.discipline)) * 0.04
	for fid in sim.parl.factions:
		var f: Dictionary = sim.parl.factions[fid]
		f.mood = float(f.mood) * 0.985
		var t := clampf(60.0 + float(f.mood) + sup_gap * 0.5, 0.0, 100.0)
		f.sat = float(f.sat) + (t - float(f.sat)) * 0.15
		if f.sat < 25.0:
			f.low_weeks = int(f.low_weeks) + 1
			if f.low_weeks == 3:
				sim.add_news("Frakcja „%s” w partii %s grozi rozłamem." % [faction_def(sim, fid).name, sim.pol.player_name], "alarm")
		else:
			f.low_weeks = 0
		if int(f.low_weeks) >= 8:
			_split_faction(sim, fid)
	for pid in sim.pol.partners:
		var p: Dictionary = sim.pol.partners[pid]
		p.mood = float(p.get("mood", 0.0)) * 0.985


static func _split_faction(sim, fid: String) -> void:
	var f: Dictionary = sim.parl.factions[fid]
	var pp: String = sim.db.politics.player_party
	var leave := snappedf(faction_share(sim, fid) * 0.4, 0.1)
	var before := Politics.share(sim, pp)
	sim.pol.shares[pp] = before - leave
	sim.pol.shares["niez"] = Politics.share(sim, "niez") + leave
	# Waga frakcji maleje o odchodzących posłów (wagi to części klubu).
	var tot := 0.0
	for k in sim.parl.factions:
		tot += float(sim.parl.factions[k].w)
	f.w = maxf(0.02, float(f.w) - leave / before * tot)
	f.low_weeks = 0
	f.mood = 10.0
	f.sat = 45.0
	sim.pol.shock -= 2.0
	sim.add_news("Rozłam: część frakcji „%s” (%s miejsc) odchodzi z klubu %s. Rząd ma teraz %s miejsc." % [
		faction_def(sim, fid).name, Politics.pct(leave), sim.pol.player_name, Politics.pct(Politics.coalition_share(sim))], "alarm")


## Co miesiąc: opozycja może złożyć własny projekt w sporze światopoglądowym.
static func step_month(sim) -> void:
	if not sim.pol.formed or sim.rng.randf() > 0.22:
		return
	var cands: Array = []
	var tot := 0.0
	for p in sim.db.politics.parties:
		if p.id in sim.pol.coalition or Politics.share(sim, p.id) < 2.0:
			continue
		cands.append(p.id)
		tot += Politics.share(sim, p.id)
	if cands.is_empty():
		return
	var r: float = sim.rng.randf() * tot
	var pid: String = cands[0]
	for c in cands:
		r -= Politics.share(sim, c)
		if r <= 0.0:
			pid = c
			break
	# Temat losowany według tego, jak bardzo partii na nim zależy.
	var opts: Array = []
	var wsum := 0.0
	for t in sim.db.laws.topics:
		var stv: Array = t.stances.get(pid, [0, 0.0])
		var cur: int = sim.parl.laws[t.id]
		if int(stv[0]) == cur or float(stv[1]) < 0.4 or not pending_on_topic(sim, t.id).is_empty():
			continue
		if int(sim.parl.cooldown.get(t.id, 0)) > sim.days:
			continue
		opts.append([t.id, float(stv[1])])
		wsum += float(stv[1])
	if opts.is_empty():
		return
	var x: float = sim.rng.randf() * wsum
	var best: String = opts[0][0]
	for o in opts:
		x -= float(o[1])
		if x <= 0.0:
			best = o[0]
			break
	var cur: int = sim.parl.laws[best]
	var pref: int = int(topic(sim, best).stances[pid][0])
	submit_social(sim, best, cur + (1 if pref > cur else -1), pid)
