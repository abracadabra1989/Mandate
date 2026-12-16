## Rząd i koalicja: gabinet, cechy ministrów, zadowolenie koalicjantów, większość w parlamencie,
## poparcie rządu, przecieki, sabotaż i bunty nielojalnych ministrów.
## Stan w sim.pol, funkcje statyczne biorą sim.
extends RefCounted



static func setup(sim, mode := "coalition") -> void:
	var d: Dictionary = sim.db.politics
	var people := {}
	for p in d.politicians:
		people[p.id] = {"loyalty": float(p.loyalty)}
	var partners := {}
	for p in d.partners:
		partners[p.party] = {"sat": 60.0, "low_weeks": 0}
	var cab := {}
	for m in d.ministries:
		cab[m.id] = ""
	sim.pol = {
		"formed": false, "fictional": false, "mode": "", "shares": {}, "coalition": d.coalition.duplicate(),
		"player_name": party(sim, d.player_party).name,
		"left": [], "partners": partners, "cabinet": cab, "people": people, "support": base_support(sim),
		"shock": 0.0, "sabotage": {}, "fake_bias": 0.0, "fake_months": 0, "support_parts": {},
	}
	set_mode(sim, mode)


## Wariant startu: "solo" (samodzielne rządy) albo "coalition" (trzeba koalicjantów).
## Udziały w parlamencie są w procentach, bo każdy kraj ma inną liczbę miejsc.
## Partia gracza dostaje udział z wariantu, a reszta partii dzieli pozostałe miejsca
## w proporcji do swoich wyników.
static func set_mode(sim, mode: String) -> void:
	if sim.pol.formed:
		return
	var d: Dictionary = sim.db.politics
	var pp: String = d.player_party
	var mine: float = float(d.start_modes[mode].player_share)
	var others := 0.0
	for p in d.parties:
		if p.id != pp:
			others += float(p.share)
	var shares := {}
	for p in d.parties:
		shares[p.id] = mine if p.id == pp else float(p.share) * (100.0 - mine) / others
	sim.pol.mode = mode
	sim.pol.shares = shares
	sim.pol.coalition = [pp]
	for c in sim.pol.cabinet:
		var pid: String = sim.pol.cabinet[c]
		if pid != "" and politician(sim, pid).party != pp:
			sim.pol.cabinet[c] = ""


# ---------------------------------------------------------------- odczyty

static func politician(sim, pid: String) -> Dictionary:
	for p in sim.db.politics.politicians:
		if p.id == pid:
			return p
	return {}


static func base_support(sim) -> float:
	return float(party(sim, sim.db.politics.player_party).vote)


static func party(sim, party_id: String) -> Dictionary:
	for p in sim.db.politics.parties:
		if p.id == party_id:
			if p.get("player", false) and not sim.pol.is_empty():
				var q: Dictionary = p.duplicate()
				q.name = sim.pol.player_name
				q.short = sim.pol.player_name
				return q
			return p
	return {"id": "", "short": "bezpartyjny", "name": "bezpartyjny", "color": "#9aa3ad"}


static func ministry(sim, mid: String) -> Dictionary:
	for m in sim.db.politics.ministries:
		if m.id == mid:
			return m
	return {}


## Imię i nazwisko do wyświetlenia (prawdziwe albo fikcyjne, zależnie od ustawienia).
static func display_name(sim, pid: String) -> String:
	var p := politician(sim, pid)
	if p.is_empty():
		return "—"
	if not sim.pol.fictional or p.get("fictional", false):
		return p.name
	var d: Dictionary = sim.db.politics
	var h: int = abs(hash(pid))
	var first: String = String(p.name).split(" ")[0]
	var female := first.ends_with("a")
	var firsts: Array = d.fictional_first.filter(func(n): return String(n).ends_with("a") == female)
	var fn: String = firsts[h % firsts.size()]
	var ln: String = d.fictional_last[(h / 7) % d.fictional_last.size()]
	if female:
		if ln.ends_with("ski") or ln.ends_with("cki"):
			ln = ln.substr(0, ln.length() - 1) + "a"
	return "%s %s" % [fn, ln]


static func minister(sim, mid: String) -> String:
	return sim.pol.cabinet.get(mid, "")


static func loyalty(sim, pid: String) -> float:
	return float(sim.pol.people[pid].loyalty) if sim.pol.people.has(pid) else 50.0


## Skuteczność resortu od -1,5 (bardzo słaby lub nieobsadzony) do +1 (bardzo dobry). 0 przed zaprzysiężeniem.
static func eff(sim, mid: String) -> float:
	if sim.pol.is_empty() or not sim.pol.formed:
		return 0.0
	var pid := minister(sim, mid)
	if pid == "":
		return -0.7
	var c: float = politician(sim, pid).competence
	var e := clampf((c - 60.0) / 25.0, -1.5, 1.0)
	if int(sim.pol.sabotage.get(mid, 0)) > 0:
		e -= 0.8
	return e


## Udział partii w parlamencie w procentach.
static func share(sim, party_id: String) -> float:
	return float(sim.pol.shares.get(party_id, 0.0))


## Łączny udział koalicji rządzącej w parlamencie, w procentach.
static func coalition_share(sim) -> float:
	var s := 0.0
	for p in sim.pol.coalition:
		s += share(sim, p)
	return s


static func majority_pct(sim) -> float:
	return float(sim.db.politics.majority_pct)


## Do rządzenia i uchwalania ustaw potrzeba 51% miejsc.
static func has_majority(sim) -> bool:
	return coalition_share(sim) >= majority_pct(sim) - 0.001


## Procent z przecinkiem, np. 41,3%.
static func pct(x: float) -> String:
	return String.num(snappedf(x, 0.1), 1).replace(".", ",") + "%"


## Czy żądanie koalicjanta jest spełnione. over może podmienić stan (taxes, spend, deficit),
## żeby sprawdzić, jak będzie po przyjęciu ustawy.
static func demand_met(sim, partner_id: String, d: Dictionary, over: Dictionary = {}) -> bool:
	var taxes: Dictionary = over.get("taxes", sim.tax_params)
	var spend: Dictionary = over.get("spend", sim.spend_target)
	match String(d.type):
		"ministry":
			var pid := minister(sim, d.ministry)
			return pid != "" and politician(sim, pid).party == partner_id
		"tax_max":
			return float(taxes[d.tax][d.param]) <= float(d.value) + 0.001
		"tax_max_sum":
			var t: Dictionary = taxes[d.tax]
			var s := 0.0
			for k in t:
				s += float(t[k])
			return s <= float(d.value) + 0.01
		"spend_min":
			return float(spend[d.line]) >= float(sim.spend_start[d.line]) * float(d.ratio) - 0.01
		"deficit_max":
			return float(over.get("deficit", sim.deficit_pct())) <= float(d.value)
	return true


static func partner_target(sim, partner: Dictionary) -> float:
	var t := 55.0
	for d in partner.demands:
		var met := demand_met(sim, partner.party, d)
		if d.type == "ministry":
			t += 12.0 if met else -35.0
		else:
			t += 6.0 if met else -20.0
	# Koalicjant oczekuje stanowisk mniej więcej według liczby posłów.
	var want := expected_posts(sim, partner.party)
	var got := posts_of(sim, partner.party)
	if got >= want:
		t += 3.0 * minf(float(got - want), 2.0)
	else:
		t -= 10.0 * float(want - got)
	t += 0.4 * (float(sim.pol.support) - base_support(sim))
	# Pamięć ustaw i negocjacji (parliament.gd).
	t += float(sim.pol.partners.get(partner.party, {}).get("mood", 0.0))
	return clampf(t, 0.0, 100.0)


static func expected_posts(sim, party_id: String) -> int:
	var cs := coalition_share(sim)
	if cs <= 0.0:
		return 0
	return int(round(float(sim.db.politics.ministries.size()) * share(sim, party_id) / cs))


static func posts_of(sim, party_id: String) -> int:
	var n := 0
	for m in sim.pol.cabinet:
		var pid: String = sim.pol.cabinet[m]
		if pid != "" and politician(sim, pid).party == party_id:
			n += 1
	return n


## Zaproszenie partii do koalicji (albo wycofanie zaproszenia) przed zaprzysiężeniem.
static func toggle_partner(sim, party_id: String, on: bool) -> void:
	if party_id == sim.db.politics.player_party:
		return
	if on and not (party_id in sim.pol.coalition):
		sim.pol.coalition.append(party_id)
	elif not on:
		sim.pol.coalition.erase(party_id)
		for m in sim.pol.cabinet:
			var pid: String = sim.pol.cabinet[m]
			if pid != "" and politician(sim, pid).party == party_id:
				sim.pol.cabinet[m] = ""


static func candidates(sim, mid: String) -> Array:
	var out: Array = []
	for p in sim.db.politics.politicians:
		if not (mid in p.posts):
			continue
		var pp: String = p.party
		if pp != "" and not (pp in sim.pol.coalition):
			continue
		out.append(p)
	return out


## Automatyczny skład: resorty z żądań koalicjantów dla nich, potem stanowiska według mandatów,
## reszta dla najlepszych ludzi partii gracza albo fachowców.
static func auto_picks(sim) -> Dictionary:
	var picks := {}
	var used := {}
	for m in sim.db.politics.ministries:
		picks[m.id] = ""
	var best := func(mid: String, party_id: String) -> String:
		var b := ""
		var bc := -1.0
		for p in candidates(sim, mid):
			if used.has(p.id):
				continue
			if party_id != "*" and p.party != party_id:
				continue
			if float(p.competence) > bc:
				bc = float(p.competence)
				b = p.id
		return b
	for pr in sim.db.politics.partners:
		if not (pr.party in sim.pol.coalition):
			continue
		for d in pr.demands:
			if d.type == "ministry" and picks[d.ministry] == "":
				var c: String = best.call(d.ministry, pr.party)
				if c != "":
					picks[d.ministry] = c
					used[c] = true
	var saved: Dictionary = sim.pol.cabinet
	sim.pol.cabinet = picks
	for pr in sim.db.politics.partners:
		if not (pr.party in sim.pol.coalition):
			continue
		while posts_of(sim, pr.party) < expected_posts(sim, pr.party):
			var placed := false
			for m in picks:
				if picks[m] != "":
					continue
				var c: String = best.call(m, pr.party)
				if c != "":
					picks[m] = c
					used[c] = true
					placed = true
					break
			if not placed:
				break
	sim.pol.cabinet = saved
	for m in picks:
		if picks[m] == "":
			var c: String = best.call(m, sim.db.politics.player_party)
			if c == "":
				c = best.call(m, "*")
			picks[m] = c
			used[c] = true
	return picks


static func partner_def(sim, party_id: String) -> Dictionary:
	for p in sim.db.politics.partners:
		if p.party == party_id:
			return p
	return {}


## Ostrzeżenie o danych od ministra: dokładność prognoz i ewentualne zafałszowanie.
static func forecast_quality(sim, mid: String) -> Dictionary:
	var pid := minister(sim, mid)
	if pid == "" or not sim.pol.formed:
		return {"error": 0.08, "bias": 0.0, "label": "brak ministra: prognozy urzędników", "level": 2}
	var c: float = politician(sim, pid).competence
	var err := (100.0 - c) / 100.0 * 0.12
	var bias: float = sim.pol.fake_bias if mid == "finanse" else 0.0
	var level := 0 if err < 0.035 else (1 if err < 0.05 else 2)
	var label: String = ["wysoka", "średnia", "niska"][level]
	if loyalty(sim, pid) < 45.0:
		label += ", minister mało lojalny: dane mogą być podkolorowane"
		level = 2
	return {"error": err, "bias": bias, "label": label, "level": level}


# ---------------------------------------------------------------- decyzje

## Zaprzysiężenie rządu z wybranym składem (słownik resort -> id polityka).
static func form_cabinet(sim, picks: Dictionary, fictional: bool = false) -> void:
	sim.pol.fictional = fictional
	for m in picks:
		sim.pol.cabinet[m] = picks[m]
	sim.pol.formed = true
	for p in sim.db.politics.partners:
		sim.pol.partners[p.party].sat = partner_target(sim, p)
	var fin := display_name(sim, minister(sim, "finanse"))
	var names: Array = []
	for pid in sim.pol.coalition:
		names.append(party(sim, pid).short)
	sim.add_news("Rząd zaprzysiężony. Koalicja: %s, razem %s miejsc w parlamencie. Ministrem finansów został(a) %s." % [", ".join(names), pct(coalition_share(sim)), fin], "politics")


## Zmiana ministra. Zwraca opis skutków (do wiadomości).
static func appoint(sim, mid: String, pid: String) -> void:
	var old := minister(sim, mid)
	if old == pid:
		return
	# Jedna osoba = jeden resort.
	for m in sim.pol.cabinet:
		if sim.pol.cabinet[m] == pid and pid != "":
			sim.pol.cabinet[m] = ""
	sim.pol.cabinet[mid] = pid
	var mname: String = ministry(sim, mid).name
	if old != "":
		var op := politician(sim, old)
		var op_party: String = op.party
		if sim.pol.partners.has(op_party) and op_party in sim.pol.coalition:
			sim.pol.partners[op_party].sat = maxf(0.0, sim.pol.partners[op_party].sat - 20.0)
			sim.add_news("%s pamięta odwołanie swojego ministra (%s). Spada zadowolenie koalicjanta." % [party(sim, op_party).short, display_name(sim, old)], "politics")
		elif op_party == sim.db.politics.player_party and loyalty(sim, old) < 40.0:
			_rebellion(sim, old, "po odwołaniu")
		sim.pol.shock -= 0.3
	if pid != "":
		sim.add_news("Nowy minister (%s): %s." % [mname, display_name(sim, pid)], "politics")
	else:
		sim.add_news("Resort %s bez ministra. Obowiązki pełni wiceminister." % mname, "politics")


## Wpływ decyzji budżetowej na poparcie: zmiana dochodów ludzi w % (podatki i świadczenia).
static func budget_shock(sim, d_household: float, disposable_nominal: float) -> void:
	if not sim.pol.formed or disposable_nominal <= 0.0:
		return
	sim.pol.shock += 2.5 * 100.0 * d_household / disposable_nominal


# ---------------------------------------------------------------- czas

static func step_week(sim) -> void:
	if not sim.pol.formed:
		return
	var e: Dictionary = sim.e
	var e0: Dictionary = sim.e0
	var real_wage: float = e.wage_growth - e.infl_yoy
	var econ: float = -0.9 * (e.unemp - e0.unemp) - 0.7 * maxf(0.0, e.infl_yoy - 3.5) \
		+ 0.4 * (e.growth - 3.0) + 0.5 * (real_wage - 3.0)
	var pop_sum := 0.0
	var vac := 0
	for m in sim.pol.cabinet:
		var pid: String = sim.pol.cabinet[m]
		if pid == "":
			vac += 1
		else:
			pop_sum += float(politician(sim, pid).popularity) - 35.0
	var ministers := 0.15 * pop_sum / 9.0 - 0.5 * vac
	var coal: float = -2.0 * sim.pol.left.size() - (1.5 if not has_majority(sim) else 0.0)
	var health := 0.6 * eff(sim, "zdrowie")
	var farm := 0.3 * eff(sim, "rolnictwo")
	var target: float = base_support(sim) + farm + econ + ministers + coal + health + float(sim.pol.shock)
	sim.pol.support += (target - sim.pol.support) * 0.08
	sim.pol.support = clampf(sim.pol.support, 5.0, 75.0)
	sim.pol.shock *= 0.96
	sim.pol.support_parts = {"gospodarka": econ, "ministrowie": ministers + health, "koalicja": coal, "decyzje": sim.pol.shock}
	# Koalicjanci
	for p in sim.db.politics.partners:
		var id: String = p.party
		if not (id in sim.pol.coalition):
			continue
		var st: Dictionary = sim.pol.partners[id]
		st.sat += (partner_target(sim, p) - st.sat) * 0.15
		if st.sat < 20.0:
			st.low_weeks += 1
			if st.low_weeks == 2:
				sim.add_news("%s grozi wyjściem z koalicji, jeśli rząd nie spełni jej żądań." % party(sim, id).name, "alarm")
		else:
			st.low_weeks = 0
		if st.low_weeks >= 6:
			_partner_leaves(sim, id)


static func step_month(sim) -> void:
	if not sim.pol.formed:
		return
	for m in sim.pol.sabotage.keys():
		sim.pol.sabotage[m] = int(sim.pol.sabotage[m]) - 1
		if sim.pol.sabotage[m] <= 0:
			sim.pol.sabotage.erase(m)
	if sim.pol.fake_months > 0:
		sim.pol.fake_months -= 1
		if sim.pol.fake_months == 0:
			sim.pol.fake_bias = 0.0
	var sup: float = sim.pol.support
	for m in sim.pol.cabinet.keys():
		var pid: String = sim.pol.cabinet[m]
		if pid == "":
			continue
		var st: Dictionary = sim.pol.people[pid]
		st.loyalty = clampf(st.loyalty + (0.2 if sup > 45.0 else (-0.5 if sup < 35.0 else 0.0)), 0.0, 100.0)
		var loy: float = st.loyalty
		if loy >= 45.0:
			continue
		if sim.rng.randf() > (45.0 - loy) / 150.0:
			continue
		var name := display_name(sim, pid)
		var r: float = sim.rng.randf()
		if loy < 30.0 and r < 0.2:
			_rebellion(sim, pid, "")
		elif r < 0.5:
			sim.pol.shock -= 1.0
			sim.add_news("Przeciek z resortu (%s): media opisują wewnętrzne spory w rządzie. Spada poparcie." % ministry(sim, m).name, "alarm")
		elif m == "finanse" and r < 0.75:
			sim.pol.fake_bias = 0.04
			sim.pol.fake_months = 4
			sim.add_news("Analitycy kwestionują prognozy Ministerstwa Finansów: dane mogą być zbyt optymistyczne.", "alarm")
		else:
			sim.pol.sabotage[m] = 3
			sim.add_news("%s opóźnia decyzje w resorcie (%s). Resort działa gorzej przez kilka miesięcy." % [name, ministry(sim, m).name], "alarm")


static func _rebellion(sim, pid: String, when: String) -> void:
	var p := politician(sim, pid)
	var name := display_name(sim, pid)
	for m in sim.pol.cabinet:
		if sim.pol.cabinet[m] == pid:
			sim.pol.cabinet[m] = ""
	var pp: String = p.party
	if pp == sim.db.politics.player_party:
		var n: float = snappedf(sim.rng.randf_range(0.7, 1.8), 0.1)
		sim.pol.shares[pp] = share(sim, pp) - n
		sim.pol.shares["niez"] = share(sim, "niez") + n
		sim.add_news("Bunt %s: %s odchodzi i zabiera posłów (%s miejsc). Rząd ma teraz %s miejsc w parlamencie." % [when, name, pct(n), pct(coalition_share(sim))], "alarm")
	elif sim.pol.partners.has(pp):
		sim.pol.partners[pp].sat = maxf(0.0, sim.pol.partners[pp].sat - 15.0)
		sim.add_news("%s odchodzi z rządu w proteście. %s jest niezadowolona." % [name, party(sim, pp).short], "alarm")
	else:
		sim.add_news("%s podaje się do dymisji." % name, "alarm")
	sim.pol.people[pid].loyalty = 10.0
	sim.pol.shock -= 1.5


static func _partner_leaves(sim, party_id: String) -> void:
	sim.pol.coalition.erase(party_id)
	sim.pol.left.append(party_id)
	for m in sim.pol.cabinet:
		var pid: String = sim.pol.cabinet[m]
		if pid != "" and politician(sim, pid).party == party_id:
			sim.pol.cabinet[m] = ""
	sim.pol.shock -= 3.0
	var maj := ("Rząd traci większość " + String(sim.db.country.constitution.lower["in"]) + ".") if not has_majority(sim) else "Rząd zachowuje większość."
	sim.add_news("%s wychodzi z koalicji, a jej ministrowie odchodzą. %s" % [party(sim, party_id).name, maj], "alarm")
