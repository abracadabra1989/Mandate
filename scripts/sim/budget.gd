## Podatki i wydatki państwa: liczenie wpływów z ustawień gracza i podstaw z gospodarki.
## Wszystkie kwoty w mld waluty kraju rocznie. Funkcje statyczne, stan trzyma Sim.
extends RefCounted

# Środki 20 przedziałów rozkładu normalnego (do rozkładu płac).
const Z := [-1.95996, -1.43953, -1.15035, -0.93459, -0.75542, -0.59776, -0.45376, -0.31864,
	-0.18912, -0.06271, 0.06271, 0.18912, 0.31864, 0.45376, 0.59776, 0.75542, 0.93459,
	1.15035, 1.43953, 1.95996]
const WAGE_SIGMA := 0.62
static var CHILDREN := 6.9  # mln dzieci (z danych kraju)
const CHILD_CLAIM := 0.8

# Udziały konsumpcji objętej stawkami VAT (z danych kraju; reszta zwolniona).
static var VAT_SHARES := {"standard": 0.52, "reduced": 0.28, "super": 0.12}
# Akcyza: udział we wpływach, wrażliwość popytu/przemytu, waga w koszyku cen (CPI).
const EXCISE := {
	"fuel": {"share": 0.44, "elastic": 0.25, "cpi": 0.020},
	"alcohol": {"share": 0.15, "elastic": 0.5, "cpi": 0.009},
	"tobacco": {"share": 0.28, "elastic": 0.6, "cpi": 0.015},
	"energy": {"share": 0.13, "elastic": 0.1, "cpi": 0.005},
}


## Ustawienia zależne od kraju: udziały stawek VAT, liczba dzieci.
static func configure(sim) -> void:
	for t in sim.db.budget.taxes:
		if t.id == "vat" and t.has("shares"):
			VAT_SHARES = t.shares
	CHILDREN = float(sim.db.economy.macro.get("children", 6.9))


static func param(sim, tax_id: String, p_id: String) -> float:
	return float(sim.tax_params[tax_id][p_id])


## Średnia efektywna stawka PIT dla rozkładu płac (bez ulgi na dzieci).
static func pit_effective(params: Dictionary, avg_wage: float) -> float:
	var mean := avg_wage * 12.0
	var mu := log(mean) - WAGE_SIGMA * WAGE_SIGMA / 2.0
	var r1: float = float(params.rate1) / 100.0
	var r2: float = float(params.rate2) / 100.0
	var thr: float = float(params.threshold)
	var free: float = float(params.free)
	var tax := 0.0
	var inc_sum := 0.0
	for z in Z:
		var gross := exp(mu + WAGE_SIGMA * float(z))
		var inc := gross * (1.0 - 0.1371) - 3000.0  # po składkach pracownika i kosztach
		inc = maxf(inc, 0.0)
		var t := r1 * minf(inc, thr) + r2 * maxf(inc - thr, 0.0) - r1 * minf(free, thr)
		tax += maxf(t, 0.0)
		inc_sum += gross
	return tax / inc_sum


static func vat_effective(params: Dictionary) -> float:
	var e := 0.0
	for k in VAT_SHARES:
		e += float(VAT_SHARES[k]) * float(params.get(k, 0.0)) / 100.0
	return e


static func cit_effective(params: Dictionary) -> float:
	return 0.8 * float(params.rate) / 100.0 + 0.2 * float(params.small) / 100.0


static func social_rate(params: Dictionary) -> float:
	# Suma wszystkich składek kraju (np. emerytalna, rentowa, chorobowa albo od bezrobocia, pielęgnacyjna).
	var r := 0.0
	for k in params:
		r += float(params[k])
	return r / 100.0


## Podstawy opodatkowania z bieżącego stanu gospodarki (mld zł rocznie, ceny bieżące).
static func bases(sim) -> Dictionary:
	var e: Dictionary = sim.e
	var gdp_nom: float = e.gdp_real * e.price
	return {
		"wages": sim.wage_bill(),
		"pensions": float(sim.spend_actual.pensions),
		"consumption": e.C * e.price,
		"investment": e.I * e.price,
		"profits": 0.115 * gdp_nom * (1.0 + 3.0 * e.gap),
		"bank_assets": 0.5 * gdp_nom,
		"gdp_nom": gdp_nom,
		"avg_wage": e.avg_wage,
	}


## Wpływy z jednego podatku przy danych ustawieniach (bez kalibracji, potem mnożone przez calib).
static func raw_revenue(tax_id: String, params: Dictionary, b: Dictionary, start: Dictionary) -> float:
	match tax_id:
		"pit":
			var eff := pit_effective(params, b.avg_wage)
			var eff0 := pit_effective(start.pit, b.avg_wage)
			var dodge := 1.0 - 0.8 * maxf(eff - eff0, 0.0)
			var child := CHILDREN * CHILD_CLAIM * float(params.get("child", 0.0)) / 1000.0  # mld
			return eff * (b.wages + b.pensions) * dodge - child
		"cit":
			var eff := cit_effective(params)
			var eff0 := cit_effective(start.cit)
			return eff * b.profits * maxf(0.2, 1.0 - 1.5 * maxf(eff - eff0, 0.0))
		"vat":
			var eff := vat_effective(params)
			var gap := 0.10 + 0.6 * maxf(float(params.standard) - float(start.vat.standard), 0.0) / 100.0
			return eff * (b.consumption + 0.3 * b.investment) * (1.0 - gap)
		"excise":
			var r := 0.0
			for k in EXCISE:
				var idx: float = float(params[k]) / 100.0
				r += float(EXCISE[k].share) * idx * maxf(0.2, 1.0 - float(EXCISE[k].elastic) * (idx - 1.0))
			return r * b.consumption
		"social":
			var rate := social_rate(params)
			var rate0 := social_rate(start.social)
			return rate * b.wages * (1.0 - 0.6 * maxf(rate - rate0, 0.0))
		"health":
			var rate: float = float(params.rate) / 100.0
			var rate0: float = float(start.health.rate) / 100.0
			return rate * (b.wages + b.pensions) * (1.0 - 0.6 * maxf(rate - rate0, 0.0))
		"bank":
			return float(params.rate) / 100.0 * b.bank_assets
	return 0.0


## Roczne wpływy ze wszystkich pozycji (słownik id -> mld zł). params opcjonalnie podmienia ustawienia.
static func revenues(sim, params_override: Dictionary = {}) -> Dictionary:
	var b := bases(sim)
	var out := {}
	for t in sim.db.budget.taxes:
		var id: String = t.id
		if t.get("fixed", false):
			if t.get("nominal_fixed", false):
				out[id] = float(t.revenue)
			else:
				out[id] = float(t.revenue) * b.gdp_nom / float(sim.e0.gdp_nom)
			continue
		var params: Dictionary = params_override.get(id, sim.tax_params[id])
		var comp := 1.0 + 0.015 * float(sim.Politics.eff(sim, "finanse")) if id in ["pit", "cit", "vat", "excise"] else 1.0
		out[id] = maxf(0.0, raw_revenue(id, params, b, sim.tax_start) * float(sim.tax_calib[id]) * comp)
	# Dochody z ustaw (np. akcyza na legalną marihuanę) rosną razem z gospodarką.
	out["other"] = float(out.get("other", 0.0)) + float(sim.law_fx.get("revenue", 0.0)) * b.gdp_nom / float(sim.e0.gdp_nom)
	return out


## O ile procent zmieni się poziom cen, jeśli zmienimy VAT/akcyzę z old na new (jednorazowo).
static func price_impact(old_params: Dictionary, new_params: Dictionary) -> float:
	var d := 0.0
	var v_old := vat_effective(old_params.vat)
	var v_new := vat_effective(new_params.vat)
	d += 0.85 * (v_new - v_old) / (1.0 + v_old)
	for k in EXCISE:
		d += float(EXCISE[k].cpi) * (float(new_params.excise[k]) - float(old_params.excise[k])) / 100.0
	return d * 100.0


static func total(d: Dictionary) -> float:
	var s := 0.0
	for k in d:
		s += float(d[k])
	return s
