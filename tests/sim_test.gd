## Test symulacji bez okna: godot --headless --script res://tests/sim_test.gd
extends SceneTree

const GameScript := preload("res://scripts/core/game.gd")
const Sim := preload("res://scripts/sim/sim.gd")
const Budget := preload("res://scripts/sim/budget.gd")
const Politics := preload("res://scripts/sim/politics.gd")

var fails := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		print("  BŁĄD ", msg)
		fails += 1


func _init() -> void:
	var db := GameScript.load_db()
	check(db.map.provinces.size() > 200, "mapa ma prowincje świata (%d)" % db.map.provinces.size())
	var pl := 0
	for p in db.map.provinces:
		if p.country == "POL":
			pl += 1
	check(pl == 16, "Polska ma 16 województw na mapie")
	var sim = Sim.new()
	sim.setup(db, 1)
	print("Start: dochody %.1f, wydatki %.1f, deficyt %.2f%% PKB, dług %.1f%% PKB, bezrobocie %.2f%%" % [
		Budget.total(sim.revenue), sim.total_spending(), sim.deficit_pct(), sim.debt_to_gdp(), sim.e.unemp])
	check(absf(Budget.total(sim.revenue) - 940.9) < 1.0, "wpływy startowe zgodne z danymi 2019")
	check(absf(sim.deficit_pct() - 0.7) < 0.3, "deficyt startowy ok. 0,7% PKB")
	check(absf(sim.debt_to_gdp() - 45.7) < 1.0, "dług startowy ok. 45,7% PKB")
	check(absf(sim.e.unemp - 5.2) < 0.2, "bezrobocie startowe ok. 5,2%")
	check(absf(sim.e.infl - 3.4) < 0.05, "inflacja startowa 3,4%")
	# 4 lata bez decyzji gracza
	for i in range(365 * 4 + 1):
		sim.advance_day()
		if sim.date.d == 1 and sim.date.m == 1:
			print("%d: PKB %.0f mld zł, wzrost %.1f%%, inflacja %.1f%%, bezrobocie %.1f%%, stopa %.2f%%, EUR %.2f, 10L %.2f%%, deficyt %.1f%%, dług %.1f%%" % [
				sim.date.y, sim.e.gdp_nom, sim.e.growth, sim.e.infl_yoy, sim.e.unemp, sim.e.rate, sim.e.eur,
				sim.e.y10, sim.deficit_pct(), sim.debt_to_gdp()])
	check(sim.date.y == 2024, "minęły 4 lata (%s)" % str(sim.date))
	check(sim.e.growth > 1.0 and sim.e.growth < 6.0, "wzrost PKB w rozsądnym zakresie")
	check(sim.e.infl_yoy > 0.5 and sim.e.infl_yoy < 7.0, "inflacja w rozsądnym zakresie")
	check(sim.e.unemp > 1.5 and sim.e.unemp < 10.0, "bezrobocie w rozsądnym zakresie")
	check(sim.debt_to_gdp() > 30.0 and sim.debt_to_gdp() < 60.0, "dług w rozsądnym zakresie")
	# Decyzja: VAT 25% podnosi wpływy i ceny
	var sim2 = Sim.new()
	sim2.setup(db, 1)
	var taxes: Dictionary = sim2.tax_params.duplicate(true)
	taxes.vat.standard = 25.0
	var r0 := Budget.total(sim2.revenue)
	sim2.apply_budget(taxes, {})
	check(Budget.total(sim2.revenue) > r0 + 5.0, "VAT 25%% daje więcej wpływów (+%.1f mld)" % (Budget.total(sim2.revenue) - r0))
	check(sim2.price_shocks.size() == 1, "podwyżka VAT podnosi ceny")
	# Decyzja: duże cięcie PIT -> wyższa konsumpcja i deficyt
	var sim3 = Sim.new()
	sim3.setup(db, 1)
	var t3: Dictionary = sim3.tax_params.duplicate(true)
	t3.pit.rate1 = 10.0
	sim3.apply_budget(t3, {})
	for i in range(365):
		sim3.advance_day()
	var sim4 = Sim.new()
	sim4.setup(db, 1)
	for i in range(365):
		sim4.advance_day()
	check(sim3.e.C > sim4.e.C, "niższy PIT zwiększa konsumpcję")
	check(sim3.debt_to_gdp() > sim4.debt_to_gdp(), "niższy PIT zwiększa dług")
	# Samodzielne rządy: 55% miejsc, większość bez koalicjantów, wszystkie resorty dla partii gracza
	var so = Sim.new()
	so.setup(db, 3)
	Politics.set_mode(so, "solo")
	check(absf(Politics.coalition_share(so) - 55.0) < 0.01, "samodzielne rządy: 55% miejsc")
	check(Politics.has_majority(so), "samodzielne rządy mają większość")
	var ps: Dictionary = Politics.auto_picks(so)
	var all_own := true
	for m in ps:
		all_own = all_own and ps[m] != "" and Politics.politician(so, ps[m]).party == "gracz"
	check(all_own, "przy samodzielnych rządach wszystkie resorty dla partii gracza")
	var tot := 0.0
	for k in so.pol.shares:
		tot += float(so.pol.shares[k])
	check(absf(tot - 100.0) < 0.01, "udziały w parlamencie sumują się do 100%")
	Politics.set_mode(so, "coalition")
	check(not Politics.has_majority(so), "po zmianie na koalicję sama partia nie ma większości")
	# Rząd: partia gracza (41,3%) + PiS, automatyczny skład, rok gry, koalicja trwa
	var sp = Sim.new()
	sp.setup(db, 3)
	check(not sp.pol.formed, "przed zaprzysiężeniem rząd nie istnieje")
	check(absf(Politics.coalition_share(sp) - 41.3) < 0.01, "partia gracza ma 41,3% miejsc")
	check(not Politics.has_majority(sp), "sama partia gracza nie ma większości")
	Politics.toggle_partner(sp, "pis", true)
	check(Politics.has_majority(sp), "z PiS jest większość")
	var picks: Dictionary = Politics.auto_picks(sp)
	check(picks.obrona != "" and Politics.politician(sp, picks.obrona).party == "pis", "automatyczny skład daje PiS obronę")
	Politics.form_cabinet(sp, picks)
	for i in range(365):
		sp.advance_day()
	print("Rok rządu: poparcie %.1f%%, PiS %.0f, koalicja %.1f%% miejsc" % [sp.pol.support, sp.pol.partners.pis.sat, Politics.coalition_share(sp)])
	check(sp.pol.support > 25.0 and sp.pol.support < 55.0, "poparcie w rozsądnym zakresie")
	check("pis" in sp.pol.coalition, "koalicja przetrwała rok bez konfliktów")
	# Koalicja z Lewicą i PSL: bez ministerstwa edukacji dla Lewicy i z cięciem zdrowia Lewica odchodzi
	var sq = Sim.new()
	sq.setup(db, 3)
	Politics.toggle_partner(sq, "lew", true)
	Politics.toggle_partner(sq, "psl", true)
	check(Politics.has_majority(sq), "gracz + Lewica + PSL mają ponad 51% miejsc")
	var pq: Dictionary = Politics.auto_picks(sq)
	pq.edukacja = "g_edu1"
	for m in pq:
		if m != "edukacja" and Politics.politician(sq, pq[m]).party == "lew":
			pq[m] = "g_" + "x"
	for m in pq:
		if pq[m] == "g_x":
			pq[m] = ""
	Politics.form_cabinet(sq, pq)
	var sq_spend := {"health": 100.0}
	check(sq.apply_budget(sq.tax_params.duplicate(true), sq_spend), "Sejm przyjmuje budżet, póki jest większość")
	for i in range(150):
		sq.advance_day()
	check(not ("lew" in sq.pol.coalition), "Lewica wychodzi z koalicji")
	check(not Politics.has_majority(sq), "rząd traci większość")
	check(not sq.apply_budget(sq.tax_params.duplicate(true), {"defence": 50.0}), "Sejm odrzuca budżet bez większości")
	# Kompetentny minister finansów zbiera więcej podatków niż słaby
	var sa = Sim.new()
	sa.setup(db, 3)
	var pa: Dictionary = Politics.auto_picks(sa)
	pa.finanse = "g_fin1"
	Politics.form_cabinet(sa, pa)
	var sb = Sim.new()
	sb.setup(db, 3)
	var pb: Dictionary = Politics.auto_picks(sb)
	pb.finanse = "g_fin2"
	Politics.form_cabinet(sb, pb)
	check(Budget.total(Budget.revenues(sa)) > Budget.total(Budget.revenues(sb)), "kompetentny minister finansów zbiera więcej")
	if fails == 0:
		print("WSZYSTKIE TESTY OK")
	else:
		print("TESTY NIEUDANE: %d" % fails)
	quit(1 if fails > 0 else 0)
