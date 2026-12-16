## Symulacja kraju gracza (dane z data/countries/<kraj>/): gospodarka (popyt, sektory w regionach,
## praca, płace, ceny), bank centralny (albo EBC w strefie euro), kurs, obligacje i budżet. Czas płynie dniami; gospodarka liczy się
## co tydzień (w poniedziałki), a bank centralny, kurs, budżet i statystyki co miesiąc.
## Kwoty w mld waluty kraju rocznie (ceny stałe 2019 dla wielkości realnych), ludzie w tysiącach.
extends RefCounted

const Budget := preload("res://scripts/sim/budget.gd")
const Cal := preload("res://scripts/sim/calendar.gd")
const Politics := preload("res://scripts/sim/politics.gd")
const Parliament := preload("res://scripts/sim/parliament.gd")

const WEEK := 7.0 / 365.0
const ECB_RATE := 0.0
const RATINGS := ["BBB-", "BBB", "BBB+", "A-", "A", "A+", "AA-", "AA", "AA+", "AAA"]

# Parametry kraju (z economy.json, pole macro.trend; domyślnie wartości dla Polski).
var PROD_TREND := 2.5         # % rocznie, wzrost wydajności pracy
var U_NAT := 5.5              # % bezrobocia, przy którym płace nie przyspieszają
var EXPORT_GAIN := 5.0        # % rocznie, zyskiwanie udziałów w rynkach (doganianie bogatszych)
var LF_TREND := -0.25         # % rocznie, zmiana liczby osób aktywnych (demografia)
var euro := false             # strefa euro: stopy ustala EBC, kursu nie ma
var country := {}

var db: Dictionary
var rng := RandomNumberGenerator.new()
var date := {"y": 2020, "m": 1, "d": 1}
var days := 0
var sectors: Array = []
var sector_ids: Array = []
var provinces: Array = []
var prov_index := {}
var pol := {}            # rząd, koalicja, poparcie (politics.gd)
var parl := {}           # ustawy, głosowania, frakcje, obowiązujące prawo (parliament.gd)
var law_fx := {}         # skutki gospodarcze obowiązujących ustaw światopoglądowych
var e := {}              # bieżący stan makro
var e0 := {}             # stan startowy
var tax_params := {}
var tax_start := {}
var tax_calib := {}
var revenue := {}        # roczne wpływy (ostatnie przeliczenie)
var spend_target := {}
var spend_actual := {}
var spend_start := {}
var auto_index := true   # co miesiąc podnosić wydatki razem z nominalnym PKB
var interest := 0.0
var year_sum := {"rev": 0.0, "exp": 0.0, "months": 0}
var last_year := {}
var history: Array = []  # miesięczne migawki
var news: Array = []
var price_shocks: Array = []
var _hist_gdp: Array = []
var _hist_price: Array = []
var _hist_comp: Array = []
var _hist_eur: Array = []


func setup(p_db: Dictionary, seed_value: int = 2020) -> void:
	db = p_db
	rng.seed = seed_value
	country = db.country
	money = String(country.currency.symbol)
	euro = bool(country.currency.get("euro", false))
	var pl: Dictionary = db.economy
	var m: Dictionary = pl.macro
	var tr: Dictionary = m.get("trend", {})
	PROD_TREND = float(tr.get("productivity", 2.5))
	U_NAT = float(tr.get("u_nat", 5.5))
	EXPORT_GAIN = float(tr.get("export_gain", 5.0))
	LF_TREND = float(tr.get("labour_force", -0.25))
	Budget.configure(self)
	sectors = pl.sectors
	sector_ids = []
	for s in sectors:
		sector_ids.append(s.id)
	var gdp: float = m.gdp
	var d: Dictionary = m.demand
	e = {
		"gdp_real": gdp, "pot": gdp / 1.005, "gap": 0.005, "demand": gdp,
		"C": gdp * d.C / 100.0, "I": gdp * d.I / 100.0, "G": gdp * d.G / 100.0,
		"X": gdp * d.X / 100.0, "M": gdp * d.M / 100.0,
		"price": 1.0, "infl": float(m.cpi), "infl_yoy": float(m.cpi), "infl_e": 2.8,
		"infl_parts": {}, "rate": float(m.policy_rate), "rate_bias": 0.0,
		"eur": float(m.fx_eur), "usd": float(m.fx_usd), "eurusd": 0.0,
		"y10": float(m.bond_10y), "debt": float(m.debt), "debt_cost": float(m.debt_avg_cost),
		"avg_wage": float(m.avg_wage), "wage_growth": float(m.get("wage_growth", 6.5)), "min_wage": float(m.min_wage),
		"foreign_idx": 1.0, "foreign_price": 1.0, "foreign_growth": float(m.foreign_growth),
		"prod": 1.0, "hc": 0.0, "infra": 0.0, "g_pot": 3.0,
		"unemp": float(m.unemployment), "rating": RATINGS.find(m.rating), "growth": float(m.gdp_growth),
		"contrib": {"C": 0.0, "I": 0.0, "G": 0.0, "NX": 0.0},
	}
	e.eurusd = float(m.fx_usd) / float(m.fx_eur)
	# Prowincje
	provinces = []
	prov_index = {}
	for p in pl.provinces:
		var pr := {
			"id": p.id, "name": p.name, "pop": float(p.population), "lf": float(p.labour_force),
			"wage_rel": float(p.avg_wage) / float(m.avg_wage), "assets": p.assets,
			"y0": {}, "y": {}, "jobs0": {}, "jobs": {}, "unemp": float(p.unemployment),
			"unemp0": float(p.unemployment), "gdp_real": 0.0,
		}
		for sid in sector_ids:
			pr.y0[sid] = float(p.sectors[sid].gva)
			pr.y[sid] = float(p.sectors[sid].gva)
			pr.jobs0[sid] = float(p.sectors[sid].jobs)
			pr.jobs[sid] = float(p.sectors[sid].jobs)
		pr.gdp_real = _sum(pr.y)
		prov_index[p.id] = provinces.size()
		provinces.append(pr)
	e.unemp = national_unemployment()
	Politics.setup(self)
	Parliament.setup(self)
	# Budżet
	for t in db.budget.taxes:
		if t.has("params"):
			var ps := {}
			for prm in t.params:
				ps[prm.id] = float(prm.value)
			tax_params[t.id] = ps
			tax_start[t.id] = ps.duplicate()
	for s in db.budget.spending:
		spend_target[s.id] = float(s.amount)
		spend_actual[s.id] = float(s.amount)
		spend_start[s.id] = float(s.amount)
	e.gdp_nom = gdp
	e0 = e.duplicate(true)
	e0["Yd"] = _disposable_real()
	e0["purch"] = _purchases_net()
	e0["G_sector"] = _gov_by_sector()
	# Kalibracja podatków: przy stawkach z 2019 wpływy mają się zgadzać z danymi.
	var b := Budget.bases(self)
	for t in db.budget.taxes:
		if t.has("params"):
			var raw := Budget.raw_revenue(t.id, tax_params[t.id], b, tax_start)
			tax_calib[t.id] = float(t.revenue) / raw if raw > 0.0 else 1.0
	revenue = Budget.revenues(self)
	e0["Yd"] = _disposable_real()
	e0["cit_eff"] = Budget.cit_effective(tax_params.cit)
	interest = e.debt * e.debt_cost / 100.0
	_calibrate_prices()
	# Realna stopa na starcie liczona po kalibracji oczekiwań (inaczej start = nagły szok stóp).
	e0["rr"] = e.rate - e.infl_e
	# Historia wsteczna (żeby wskaźniki r/r działały od pierwszego dnia).
	for i in range(12, 0, -1):
		_hist_gdp.append(e.gdp_real / pow(1.0 + float(m.gdp_growth) / 100.0, i / 12.0))
		_hist_price.append(e.price / pow(1.0 + float(m.cpi) / 100.0, i / 12.0))
		_hist_comp.append({"C": e.C, "I": e.I, "G": e.G, "X": e.X, "M": e.M, "Y": _hist_gdp[-1]})
		_hist_eur.append(e.eur)
	_snapshot()
	add_news(String(country.get("start_news", "Rząd rozpoczyna pracę.")), "info")


func _calibrate_prices() -> void:
	_update_inflation_parts()
	var p: Dictionary = e.infl_parts
	# Oczekiwania dobieramy tak, żeby inflacja startowa = dane z grudnia 2019.
	e.infl_e = float(db.economy.macro.cpi) - (p.demand + p.wages + p.imports)
	_update_inflation_parts()
	e.infl = _infl_from_parts()
	# Rada Polityki Pieniężnej była w 2019 łagodna: dobieramy jej nastawienie tak,
	# żeby jej reguła dawała 1,50% na starcie.
	e.rate_bias = e.rate - _taylor()
	e0.infl_e = e.infl_e
	e0.rate_bias = e.rate_bias


# ---------------------------------------------------------------- czas

## Przesuwa grę o jeden dzień. Zwraca listę zdarzeń: "week", "month", "year", "parliament".
func advance_day() -> Array:
	var ev: Array = []
	days += 1
	if Parliament.step_day(self):
		ev.append("parliament")
	date.d += 1
	if date.d > Cal.days_in_month(date.y, date.m):
		date.d = 1
		date.m += 1
		if date.m > 12:
			date.m = 1
			date.y += 1
	if Cal.weekday(date.y, date.m, date.d) == 0:
		step_week()
		ev.append("week")
	if date.d == 1:
		step_month()
		ev.append("month")
		if date.m == 1:
			step_year()
			ev.append("year")
	return ev


# ---------------------------------------------------------------- tydzień

func step_week() -> void:
	var dt := WEEK
	revenue = Budget.revenues(self)
	# Konsumpcja idzie za dochodem do dyspozycji i stopami.
	var yd := _disposable_real()
	var rr: float = e.rate - e.infl_e
	var c_target: float = e0.C * pow(maxf(yd / e0.Yd, 0.1), 1.0) * (1.0 - 0.012 * (rr - e0.rr)) \
		* (1.0 + float(law_fx.get("cons_pct", 0.0)) / 100.0)
	e.C += (c_target - e.C) * minf(1.0, dt * 4.0)
	# Inwestycje: rosną z potencjałem, lubią dobrą koniunkturę i niskie stopy, nie lubią wysokiego CIT.
	var cit_eff := Budget.cit_effective(tax_params.cit)
	var subsidy: float = spend_actual.business / e.price
	var i_target: float = e0.I * (e.pot / e0.pot) * (1.0 + 1.5 * (e.gap - e0.gap)) \
		* (1.0 - 0.03 * (rr - e0.rr)) * (1.0 - 2.0 * (cit_eff - e0.cit_eff)) \
		+ 0.6 * (subsidy - spend_start.business)
	i_target *= 1.0 + 0.02 * Politics.eff(self, "rozwoj") + float(law_fx.get("invest_pct", 0.0)) / 100.0
	e.I += (i_target - e.I) * minf(1.0, dt * 2.0)
	# Zakupy państwa (realnie, bez importu).
	e.G = e0.G * _purchases_net() / e.price / e0.purch
	# Eksport: popyt za granicą i konkurencyjność (kurs realny).
	e.foreign_idx *= 1.0 + (e.foreign_growth + EXPORT_GAIN + 0.3 * Politics.eff(self, "msz")) / 100.0 * dt
	e.foreign_price *= 1.0 + 1.3 / 100.0 * dt
	var comp := competitiveness()
	var x_target: float = e0.X * e.foreign_idx * pow(comp, 0.8)
	e.X += (x_target - e.X) * minf(1.0, dt * 4.0)
	var dd: float = e.C + e.I + e.G
	var dd0: float = e0.C + e0.I + e0.G
	var m_target: float = e0.M * (0.5 * e.X / e0.X + 0.5 * dd / dd0) * pow(comp, -0.2)
	e.M += (m_target - e.M) * minf(1.0, dt * 4.0)
	# Potencjał: wydajność, demografia, kapitał ludzki i infrastruktura, inwestycje.
	_update_long_term(dt)
	var g_pot: float = PROD_TREND + LF_TREND + 0.55 + e.hc + e.infra + 10.0 * (e.I / e.gdp_real - e0.I / e0.gdp_real)
	e.g_pot = g_pot
	e.pot *= 1.0 + g_pot / 100.0 * dt
	e.prod *= 1.0 + (g_pot - LF_TREND) / 100.0 * dt
	# PKB = popyt, ale powyżej potencjału gospodarka się „dławi” (nadwyżka idzie w import).
	var demand: float = e.C + e.I + e.G + e.X - e.M
	e.demand = demand
	var cap: float = e.pot * 1.04
	var y := demand
	if demand > cap:
		y = cap + 0.3 * (demand - cap)
		e.M += demand - y
	e.gdp_real = y
	e.gap = y / e.pot - 1.0
	e.gdp_nom = y * e.price
	_update_sectors(dt)
	e.unemp = national_unemployment()
	e.price *= 1.0 + e.infl / 100.0 * dt
	Politics.step_week(self)
	Parliament.step_week(self)


func _update_long_term(dt: float) -> void:
	# Edukacja i nauka działają po latach: wolno narastający „kapitał ludzki”.
	var hc_target := 0.0
	var inf_target := 0.0
	for s in db.budget.spending:
		if s.has("productivity"):
			var rel: float = spend_actual[s.id] / e.price / spend_start[s.id] - 1.0
			if s.id == "infrastructure":
				inf_target += rel * float(s.productivity)
			else:
				hc_target += rel * float(s.productivity)
	hc_target *= 1.0 + 0.3 * Politics.eff(self, "edukacja")
	e.hc += (clampf(hc_target, -1.5, 1.5) - e.hc) * dt / 6.0
	e.infra += (clampf(inf_target, -1.0, 1.0) - e.infra) * dt / 3.0


func _update_sectors(dt: float) -> void:
	var idx := {
		"C": e.C / e0.C, "I": e.I / e0.I, "X": e.X / e0.X,
		"E": e.gdp_real / e0.gdp_real,
	}
	var g_sec := _gov_by_sector()
	var raw_total := 0.0
	var sidx := {}
	for s in sectors:
		var v := 0.0
		for k in s.demand:
			var w: float = s.demand[k]
			if k == "G":
				var g0: float = e0.G_sector.get(s.id, 0.0)
				v += w * (g_sec.get(s.id, 0.0) / e.price / g0 if g0 > 0.0 else e.G / e0.G)
			else:
				v += w * float(idx[k])
		sidx[s.id] = v
	for pr in provinces:
		for sid in sector_ids:
			raw_total += pr.y0[sid] * sidx[sid]
	var scale: float = e.gdp_real / raw_total
	for pr in provinces:
		var tot := 0.0
		var lf_new: float = pr.lf * (1.0 + LF_TREND / 100.0 * dt)
		pr.lf = lf_new
		var jobs_sum := 0.0
		for sid in sector_ids:
			var yv: float = pr.y0[sid] * sidx[sid] * scale
			pr.y[sid] = yv
			tot += yv
			var target: float = pr.jobs0[sid] * (yv / pr.y0[sid]) / e.prod
			pr.jobs[sid] += (target - pr.jobs[sid]) * minf(1.0, dt * 3.0)
			jobs_sum += pr.jobs[sid]
		if jobs_sum > pr.lf * 0.985:
			var k: float = pr.lf * 0.985 / jobs_sum
			for sid in sector_ids:
				pr.jobs[sid] *= k
			jobs_sum *= k
		pr.gdp_real = tot
		pr.unemp = 100.0 * (1.0 - jobs_sum / pr.lf)


# ---------------------------------------------------------------- miesiąc

func step_month() -> void:
	_hist_gdp.append(e.gdp_real)
	_hist_price.append(e.price)
	_hist_comp.append({"C": e.C, "I": e.I, "G": e.G, "X": e.X, "M": e.M, "Y": e.gdp_real})
	_hist_eur.append(e.eur)
	for arr in [_hist_gdp, _hist_price, _hist_comp, _hist_eur]:
		while arr.size() > 13:
			arr.pop_front()
	e.growth = 100.0 * (e.gdp_real / _hist_gdp[0] - 1.0)
	e.infl_yoy = 100.0 * (e.price / _hist_price[0] - 1.0)
	var c0: Dictionary = _hist_comp[0]
	var y0: float = c0.Y
	e.contrib = {
		"C": 100.0 * (e.C - c0.C) / y0, "I": 100.0 * (e.I - c0.I) / y0, "G": 100.0 * (e.G - c0.G) / y0,
		"NX": 100.0 * ((e.X - e.M) - (c0.X - c0.M)) / y0,
	}
	# Szoki cenowe z podatków (VAT, akcyza) rozkładają się na kilka miesięcy.
	var keep: Array = []
	for sh in price_shocks:
		e.price *= 1.0 + float(sh.per_month) / 100.0
		sh.left -= 1
		if sh.left > 0:
			keep.append(sh)
	price_shocks = keep
	# Płace
	e.wage_growth = e.infl_e + PROD_TREND + 0.9 * (U_NAT - e.unemp)
	e.avg_wage *= 1.0 + e.wage_growth / 1200.0
	# Inflacja i oczekiwania
	e.infl_e += 0.08 * (e.infl_yoy - e.infl_e) + 0.03 * (target_inflation() - e.infl_e)
	_update_inflation_parts()
	e.infl = _infl_from_parts()
	_monetary_policy()
	_exchange_rate()
	_bonds()
	_spending_month()
	# Budżet: miesięczne saldo zmienia dług.
	var rev_y := Budget.total(revenue)
	var exp_y := total_spending()
	year_sum.rev += rev_y / 12.0
	year_sum.exp += exp_y / 12.0
	year_sum.months += 1
	e.debt += (exp_y - rev_y) / 12.0
	Politics.step_month(self)
	Parliament.step_month(self)
	_snapshot()
	_monthly_news()


func step_year() -> void:
	var y: int = date.y - 1
	last_year = {"year": y, "rev": year_sum.rev, "exp": year_sum.exp,
		"deficit_pct": 100.0 * (year_sum.exp - year_sum.rev) / e.gdp_nom}
	add_news("Rok %d zamknięty: dochody %s, wydatki %s, %s %s (%s%% PKB)." % [
		y, fmt_bln(year_sum.rev), fmt_bln(year_sum.exp),
		"deficyt" if year_sum.exp > year_sum.rev else "nadwyżka", fmt_bln(absf(year_sum.exp - year_sum.rev)),
		_n(absf(last_year.deficit_pct))], "budget")
	year_sum = {"rev": 0.0, "exp": 0.0, "months": 0}
	_rating_review()


func _spending_month() -> void:
	# Waloryzacja emerytur raz w roku (w Polsce w marcu): inflacja + 20% realnego wzrostu płac.
	if date.m == int(country.get("pension_indexation_month", 3)):
		var w: float = 1.0 + (e.infl_yoy + 0.2 * maxf(e.wage_growth - e.infl_yoy, 0.0)) / 100.0
		spend_target.pensions *= w
		spend_actual.pensions *= w
		add_news("Waloryzacja emerytur i rent: +%s%%." % _n((w - 1.0) * 100.0, 2), "budget")
	# Automatyczna indeksacja: ministerstwo podnosi wydatki razem z nominalnym PKB
	# (wzrost potencjalny + oczekiwana inflacja), chyba że gracz to wyłączy.
	if auto_index:
		var g: float = (e.g_pot + e.infl_e) / 1200.0
		for s in db.budget.spending:
			if s.id != "pensions":
				spend_target[s.id] *= 1.0 + g
				spend_actual[s.id] *= 1.0 + g
	for s in db.budget.spending:
		var speed := 1.0 / 24.0 if s.get("rigid", false) else 1.0 / 3.0
		spend_actual[s.id] += (spend_target[s.id] - spend_actual[s.id]) * speed
	interest = e.debt * e.debt_cost / 100.0


func total_spending() -> float:
	return Budget.total(spending_breakdown()) + interest


func spending_breakdown() -> Dictionary:
	var out := {}
	for s in db.budget.spending:
		var v: float = spend_actual[s.id]
		if s.get("automatic", false):
			v += 7.0 * (e.unemp - e0.unemp) * e.price
		out[s.id] = maxf(v, 0.0)
	return out


# ---------------------------------------------------------------- ceny, stopy, kurs, dług

func _update_inflation_parts() -> void:
	var fx_change: float = 100.0 * (e.eur / _hist_eur[0] - 1.0) if _hist_eur.size() > 0 else 0.0
	var tax := 0.0
	for sh in price_shocks:
		tax += float(sh.per_month) * 12.0
	e.infl_parts = {
		"expect": e.infl_e,
		"demand": 0.35 * e.gap * 100.0,
		"wages": 0.25 * (e.wage_growth - PROD_TREND - e.infl_e),
		"imports": 0.2 * fx_change,
		"taxes": tax,
		"energy": -0.2 * Politics.eff(self, "klimat"),
	}


func _infl_from_parts() -> float:
	var p: Dictionary = e.infl_parts
	return p.expect + p.demand + p.wages + p.imports + p.get("energy", 0.0)


func target_inflation() -> float:
	return float(country.currency.get("target", 2.5))


func _taylor() -> float:
	return 1.0 + e.infl_e + 0.8 * (e.infl_yoy - target_inflation()) + 0.3 * e.gap * 100.0 + e.rate_bias


func _monetary_policy() -> void:
	# W strefie euro stopy ustala EBC dla całej strefy: nie reaguje na jeden kraj.
	if euro:
		return
	var target := maxf(0.1, _taylor())
	var diff: float = target - e.rate
	if absf(diff) >= 0.375:
		var step := 0.5 if absf(diff) >= 1.0 else 0.25
		var old: float = e.rate
		e.rate = maxf(0.1, e.rate + signf(diff) * step)
		add_news((String(country.currency.council) + " %s stopy procentowe o %d pb, do %s%%.") % [
			"podniosła" if e.rate > old else "obniżyła", int(round(absf(e.rate - old) * 100.0)), _n(e.rate, 2)], "nbp")


func competitiveness() -> float:
	# >1 = złoty realnie tańszy niż na starcie (eksport łatwiejszy).
	return (e.eur / e0.eur) * (e.foreign_price / e.price)


func _exchange_rate() -> void:
	if euro:
		# Kraj płaci w euro: kurs do euro stały, wahania tylko euro do dolara.
		e.eurusd += (float(e0.eurusd) - e.eurusd) * 0.1 + rng.randfn(0.0, 0.01) * e.eurusd
		e.usd = e.eur * e.eurusd
		return
	var risk := _risk_premium()
	var fair: float = e0.eur * (e.price / e.foreign_price) \
		* exp(-0.025 * ((e.rate - ECB_RATE) - (e0.rate - ECB_RATE))) * exp(0.04 * risk)
	e.eur += (fair - e.eur) * 0.15 + rng.randfn(0.0, 0.006) * e.eur
	e.usd = e.eur * e.eurusd


## Premia za ryzyko: rośnie, gdy dług i deficyt przekraczają poziom startowy (rynki znają kraj)
## i reguły UE, oraz gdy rating spada poniżej startowego.
func _risk_premium() -> float:
	var debt_pct := debt_to_gdp()
	var def_pct := deficit_pct()
	var d0: float = 100.0 * e0.debt / e0.gdp_nom
	var r := maxf(0.0, debt_pct - maxf(50.0, d0 + 5.0)) * 0.05 + maxf(0.0, def_pct - 3.0) * 0.2
	r += float(e0.rating - e.rating) * 0.3
	return r


func _bonds() -> void:
	var target: float = e.rate + float(db.economy.macro.get("term_premium", 0.65)) + _risk_premium()
	e.y10 += (target - e.y10) * 0.3
	e.debt_cost += (e.y10 - e.debt_cost) / 60.0


## Raz w roku agencja ocenia kraj względem jego stanu wyjściowego (dług, deficyt).
func _rating_review() -> void:
	var d := debt_to_gdp()
	var df := deficit_pct()
	var d0: float = 100.0 * e0.debt / e0.gdp_nom
	var score: int = e0.rating
	if d > d0 + 8.0 or df > 4.0:
		score -= 1
	if d > d0 + 15.0 or df > 6.0:
		score -= 1
	if d > d0 + 25.0:
		score -= 1
	if d < d0 - 8.0 and df < 1.5:
		score += 1
	score = clampi(score, 0, RATINGS.size() - 1)
	if score != e.rating:
		var up: bool = score > e.rating
		e.rating += 1 if up else -1
		add_news(("Agencja ratingowa %s ocenę " + String(country.name_gen) + " do %s.") % ["podniosła" if up else "obniżyła", RATINGS[e.rating]], "alarm" if not up else "info")


# ---------------------------------------------------------------- decyzje gracza

## Gracz zmienia podatki i wydatki. Po zaprzysiężeniu rządu to projekt ustawy, który musi przejść
## przez konsultacje, Sejm (51% miejsc), Senat i vacatio legis (parliament.gd). Przed zaprzysiężeniem
## (i w testach) zmiany wchodzą od razu. Zwraca false, gdy nic się nie zmieniło.
func apply_budget(new_taxes: Dictionary, new_spend: Dictionary) -> bool:
	if pol.formed:
		return not Parliament.submit_budget(self, new_taxes, new_spend).is_empty()
	enact_budget(new_taxes, new_spend)
	return true


## Wprowadza nowe stawki i kwoty od razu. Zmiany VAT/akcyzy podnoszą ceny przez 6 miesięcy.
func enact_budget(new_taxes: Dictionary, new_spend: Dictionary, title: String = "") -> void:
	var impact := Budget.price_impact(tax_params, new_taxes)
	if absf(impact) > 0.001:
		price_shocks.append({"per_month": impact / 6.0, "left": 6})
	var before := Budget.total(revenue)
	var hh_before := _household_flows(revenue, spend_target)
	tax_params = new_taxes.duplicate(true)
	for k in new_spend:
		spend_target[k] = float(new_spend[k])
	revenue = Budget.revenues(self)
	var dr := Budget.total(revenue) - before
	Politics.budget_shock(self, _household_flows(revenue, spend_target) - hh_before, _disposable_real() * e.price)
	add_news("Wchodzi w życie %s. Wpływy roczne %s %s, wydatki docelowe %s." % [
		"ustawa „%s”" % title if title != "" else "zmiana budżetu",
		"rosną o" if dr >= 0.0 else "spadają o", fmt_bln(absf(dr)), fmt_bln(Budget.total(spend_target))], "budget")


## Ile ludzie dostają od państwa minus ile płacą (świadczenia minus podatki od nich), mld zł rocznie.
func _household_flows(rev: Dictionary, spend: Dictionary) -> float:
	var transfers: float = float(spend.pensions) + float(spend.family) + float(spend.social)
	var taxes: float = float(rev.pit) + 0.45 * float(rev.social) + float(rev.health) + float(rev.vat) + float(rev.excise)
	return transfers - taxes


# ---------------------------------------------------------------- odczyty

func wage_bill() -> float:
	var jobs := 0.0
	for pr in provinces:
		for sid in sector_ids:
			jobs += float(pr.jobs[sid]) * float(pr.wage_rel)
	return jobs * 1000.0 * float(e.avg_wage) * 12.0 / 1e9


func national_unemployment() -> float:
	var lf := 0.0
	var jobs := 0.0
	for pr in provinces:
		lf += pr.lf
		jobs += _sum(pr.jobs)
	return 100.0 * (1.0 - jobs / lf)


func debt_to_gdp() -> float:
	return 100.0 * e.debt / e.gdp_nom


func deficit_pct() -> float:
	return 100.0 * (total_spending() - Budget.total(revenue)) / e.gdp_nom


func province(id: String) -> Dictionary:
	return provinces[prov_index[id]] if prov_index.has(id) else {}


func province_gdp_pc(pr: Dictionary) -> float:
	return pr.gdp_real * e.price / pr.pop  # tys. na osobę (mld / mln osób)


func sector_totals() -> Dictionary:
	var out := {}
	for sid in sector_ids:
		out[sid] = {"y": 0.0, "y0": 0.0, "jobs": 0.0}
	for pr in provinces:
		for sid in sector_ids:
			out[sid].y += pr.y[sid]
			out[sid].y0 += pr.y0[sid]
			out[sid].jobs += pr.jobs[sid]
	return out


func top_sectors(pr: Dictionary, n: int = 3) -> Array:
	# Specjalizacja: udział sektora w regionie względem średniej krajowej.
	var tot := sector_totals()
	var nat := 0.0
	for sid in sector_ids:
		nat += tot[sid].y
	var scores: Array = []
	for sid in sector_ids:
		if sid == "pub":
			continue
		var share: float = pr.y[sid] / pr.gdp_real
		var nshare: float = tot[sid].y / nat
		scores.append([share / nshare, sid])
	scores.sort_custom(func(a, b): return a[0] > b[0])
	var out: Array = []
	for i in range(mini(n, scores.size())):
		out.append(scores[i][1])
	return out


func sector_name(sid: String) -> String:
	for s in sectors:
		if s.id == sid:
			return s.name
	return sid


func _disposable_real() -> float:
	var wb := wage_bill()
	var sp := spending_breakdown() if not spend_actual.is_empty() else {}
	var transfers: float = sp.get("pensions", 0.0) + sp.get("family", 0.0) + sp.get("social", 0.0)
	var taxes := 0.0
	if not revenue.is_empty():
		taxes = float(revenue.pit) + 0.45 * float(revenue.social) + float(revenue.health)
	return (wb * 1.3 + transfers - taxes) / e.price


func _purchases_net() -> float:
	var t := 0.0
	for s in db.budget.spending:
		if s.kind == "purchase":
			t += spend_actual[s.id] * (1.0 - float(s.get("import", 0.0)))
	return t


func _gov_by_sector() -> Dictionary:
	var out := {}
	for s in db.budget.spending:
		if s.kind != "purchase":
			continue
		for sid in s.sectors:
			out[sid] = out.get(sid, 0.0) + spend_actual[s.id] * float(s.sectors[sid])
	return out


func _snapshot() -> void:
	history.append({
		"label": "%02d.%d" % [date.m, date.y], "y": date.y, "m": date.m,
		"gdp": e.gdp_nom, "growth": e.growth, "infl": e.infl_yoy, "unemp": e.unemp,
		"rate": e.rate, "eur": e.eur, "y10": e.y10, "debt_pct": debt_to_gdp(),
		"deficit_pct": deficit_pct(), "revenue": Budget.total(revenue), "spending": total_spending(),
	})


func _monthly_news() -> void:
	var prev: Dictionary = date.duplicate()
	prev.m -= 1
	if prev.m < 1:
		prev.m = 12
		prev.y -= 1
	var so: String = country.get("stats_office", "Urząd statystyczny")
	add_news((so + ": inflacja w %s %d wyniosła %s%% r/r, bezrobocie %s%%.") % [
		Cal.MONTHS_LOC[prev.m - 1], prev.y, _n(e.infl_yoy), _n(e.unemp)], "gus")
	if date.m in [3, 6, 9, 12]:
		add_news((so + ": PKB rośnie w tempie %s%% rok do roku.") % _n(e.growth), "gus")


func add_news(text: String, kind: String = "info") -> void:
	news.append({"date": Cal.format(date), "text": text, "kind": kind})
	while news.size() > 200:
		news.pop_front()


static func _n(v: float, dec: int = 1) -> String:
	return (("%." + str(dec) + "f") % v).replace(".", ",")


static var money := "zł"


## Symbol waluty kraju (zł, €).
func cur() -> String:
	return money


static func fmt_bln(v: float) -> String:
	return ("%.1f mld " % v).replace(".", ",") + money


static func _sum(d: Dictionary) -> float:
	var s := 0.0
	for k in d:
		s += float(d[k])
	return s
