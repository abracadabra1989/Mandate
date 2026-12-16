## Test symulacji bez okna: godot --headless --script res://tests/sim_test.gd
extends SceneTree

const GameScript := preload("res://scripts/core/game.gd")
const Sim := preload("res://scripts/sim/sim.gd")
const Budget := preload("res://scripts/sim/budget.gd")
const Politics := preload("res://scripts/sim/politics.gd")
const Parliament := preload("res://scripts/sim/parliament.gd")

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
	check(sq.apply_budget(sq.tax_params.duplicate(true), sq_spend), "rząd składa projekt cięcia zdrowia")
	for i in range(150):
		sq.advance_day()
	check(not ("lew" in sq.pol.coalition), "Lewica wychodzi z koalicji")
	check(not Politics.has_majority(sq), "rząd traci większość")
	check(absf(float(sq.spend_target.health) - 100.0) > 1.0, "cięcie zdrowia nie przeszło (Lewica głosowała przeciw)")
	check(sq.apply_budget(sq.tax_params.duplicate(true), {"defence": 50.0}), "rząd mniejszościowy może złożyć projekt")
	for i in range(70):
		sq.advance_day()
	check(float(sq.spend_target.defence) < 49.9 or float(sq.spend_target.defence) > 50.1, "Sejm odrzuca budżet rządu bez większości")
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
	_parliament_tests(db)
	_germany_tests()
	if fails == 0:
		print("WSZYSTKIE TESTY OK")
	else:
		print("TESTY NIEUDANE: %d" % fails)
	quit(1 if fails > 0 else 0)


func _gov(db: Dictionary, mode: String, partners: Array, seed_value: int = 5):
	var s = Sim.new()
	s.setup(db, seed_value)
	Politics.set_mode(s, mode)
	for p in partners:
		Politics.toggle_partner(s, p, true)
	Politics.form_cabinet(s, Politics.auto_picks(s))
	return s


func _days(s, n: int) -> void:
	for i in range(n):
		s.advance_day()


func _parliament_tests(db: Dictionary) -> void:
	print("Parlament i ustawy")
	# Podatek przez Sejm: nie działa od razu, wchodzi po konsultacjach, Sejmie, Senacie i vacatio legis.
	var a = _gov(db, "solo", [])
	var t: Dictionary = a.tax_params.duplicate(true)
	t.vat.standard = 24.0
	check(a.apply_budget(t, {}), "projekt podwyżki VAT złożony")
	check(float(a.tax_params.vat.standard) == 23.0, "VAT nie zmienia się w dniu złożenia projektu")
	var b: Dictionary = a.parl.bills[0]
	var pr := Parliament.tally(a, b)
	print("  przewidywanie VAT 24%%: za %.1f, przeciw %.1f, buntownicy %.1f" % [pr.yes, pr.no, pr.rebels])
	check(pr.passed, "samodzielna większość przewiduje przyjęcie")
	_days(a, 30)
	check(float(a.tax_params.vat.standard) == 23.0 and a.parl.bills.size() == 1, "po 30 dniach ustawa wciąż w drodze")
	_days(a, 40)
	check(float(a.tax_params.vat.standard) == 24.0, "po Sejmie, Senacie i vacatio legis VAT wynosi 24%")
	check(a.parl.done.any(func(x): return x.kind == "budget" and x.result == "obowiązuje"), "ustawa w archiwum jako obowiązująca")
	# Tryb pilny skraca ścieżkę.
	var u = _gov(db, "solo", [])
	var tu: Dictionary = u.tax_params.duplicate(true)
	tu.cit.rate = 18.0
	u.apply_budget(tu, {})
	Parliament.skip_consult(u, u.parl.bills[0])
	Parliament.set_urgent(u, u.parl.bills[0])
	_days(u, 25)
	check(float(u.tax_params.cit.rate) == 18.0, "tryb pilny bez konsultacji: ustawa obowiązuje po 25 dniach")
	# Dyscyplina: przy zakazie aborcji liberałowie się buntują, bez dyscypliny jeszcze bardziej.
	var w = _gov(db, "solo", [])
	var bb := Parliament.submit_social(w, "aborcja", 0)
	var r_whip := Parliament.tally(w, bb)
	Parliament.set_whip(w, bb, false)
	var r_free := Parliament.tally(w, bb)
	print("  zakaz aborcji (samodzielnie): za %.1f, buntownicy %.1f z dyscypliną, %.1f bez" % [r_whip.yes, r_whip.rebels, r_free.rebels])
	check(r_whip.rebels > 0.5, "przy zakazie aborcji są buntownicy w klubie")
	check(r_free.rebels > r_whip.rebels, "bez dyscypliny buntowników jest więcej")
	# Koalicja z Lewicą i PSL: broń dla każdego przepada, związki partnerskie przechodzą z głosami KO i Lewicy,
	# zaostrzenie aborcji przechodzi głosami PiS, a Lewica głosuje przeciw i traci zadowolenie.
	var c = _gov(db, "coalition", ["lew", "psl"])
	var gun := Parliament.submit_social(c, "bron", 2)
	var rg := Parliament.tally(c, gun)
	print("  broń dla każdego (koalicja z Lewicą i PSL): za %.1f, przeciw %.1f" % [rg.yes, rg.no])
	check(not rg.passed, "broń dla każdego nie ma większości")
	var ban := Parliament.submit_social(c, "aborcja", 1)
	var rb := Parliament.tally(c, ban)
	print("  zaostrzenie aborcji: za %.1f, przeciw %.1f, Lewica za %.1f przeciw %.1f" % [rb.yes, rb.no, rb.rows.lew.yes, rb.rows.lew.no])
	check(rb.passed and rb.rows.lew.no > rb.rows.lew.yes, "zaostrzenie aborcji przechodzi głosami PiS, Lewica przeciw")
	var cu := Parliament.submit_social(c, "zwiazki", 2)
	var rc := Parliament.tally(c, cu)
	print("  związki partnerskie: za %.1f, przeciw %.1f" % [rc.yes, rc.no])
	check(rc.passed, "związki partnerskie mają większość")
	var sup0: float = c.pol.support
	_days(c, 70)
	check(int(c.parl.laws.bron) == 0, "prawo do broni bez zmian po odrzuceniu")
	check(int(c.parl.laws.aborcja) == 1, "zaostrzone prawo aborcyjne obowiązuje")
	check(c.news.any(func(x): return String(x.text).begins_with("Strajk kobiet")), "zaostrzenie aborcji wywołuje protesty")
	check(int(c.parl.laws.zwiazki) == 2, "związki partnerskie obowiązują")
	print("  poparcie przed %.1f, po %.1f, PSL zadowolenie %.0f" % [sup0, c.pol.support, c.pol.partners.psl.sat])
	# Negocjacje: pakiet dla PSL podnosi poparcie ustawy i kosztuje budżet po jej wejściu w życie.
	var n = _gov(db, "coalition", ["pis"])
	var tn: Dictionary = n.tax_params.duplicate(true)
	tn.pit.rate1 = 15.0
	n.apply_budget(tn, {})
	var nb: Dictionary = n.parl.bills[0]
	var before := Parliament.tally(n, nb)
	Parliament.negotiate(n, nb, "psl")
	var after := Parliament.tally(n, nb)
	check(after.yes > before.yes, "pakiet dla PSL zwiększa liczbę głosów za (%.1f → %.1f)" % [before.yes, after.yes])
	var agri0: float = n.spend_target.agriculture
	_days(n, 70)
	check(float(n.spend_target.agriculture) > agri0 + 1.0, "po wejściu ustawy rolnictwo dostaje obiecane pieniądze")
	# Marihuana: legalny rynek daje wpływy z akcyzy.
	var m = _gov(db, "solo", [])
	var rev0 := Budget.total(m.revenue)
	Parliament.submit_social(m, "marihuana", 1)
	_days(m, 70)
	var mb := Parliament.submit_social(m, "marihuana", 2)
	var mr := Parliament.tally(m, mb)
	print("  legalna marihuana: za %.1f" % mr.yes)
	Parliament.set_whip(m, mb, true)
	m.parl.laws.marihuana = 2
	m.law_fx = Parliament.law_effects(m)
	check(Budget.total(Budget.revenues(m)) > rev0 + 1.5, "legalna marihuana daje wpływy do budżetu")
	# Opozycja składa własne projekty.
	var o = _gov(db, "solo", [], 11)
	var seen := 0
	for i in range(730):
		var k: int = o.parl.bills.size() + o.parl.done.size()
		o.advance_day()
		if o.parl.bills.size() + o.parl.done.size() > k:
			seen += 1
	var opp := 0
	for d in o.parl.done:
		if d.origin != "gov":
			opp += 1
	for d in o.parl.done:
		print("    %s %s (%s)" % [d.origin, d.title, d.result])
	print("  opozycja w 2 lata: %d projektów, dyscyplina %.0f, frakcje %s" % [opp, o.parl.discipline, str(o.parl.factions)])
	check(opp >= 1, "opozycja składa projekty ustaw")
	check(int(o.parl.laws.aborcja) == 2, "przy samodzielnej większości opozycja nie zmienia prawa aborcyjnego")


func _germany_tests() -> void:
	print("Niemcy (strefa euro)")
	var db := GameScript.load_db("DEU")
	var g = Sim.new()
	g.setup(db, 7)
	print("Start: dochody %.1f, wydatki %.1f, saldo %.2f%% PKB, dług %.1f%% PKB, bezrobocie %.2f%%, 10L %.2f%%" % [
		Budget.total(g.revenue), g.total_spending(), -g.deficit_pct(), g.debt_to_gdp(), g.e.unemp, g.e.y10])
	check(g.euro, "Niemcy są w strefie euro")
	check(g.province("de_by").size() > 0 and g.provinces.size() == 16, "16 krajów związkowych")
	check(absf(Budget.total(g.revenue) - 1612.0) < 2.0, "wpływy startowe zgodne z danymi 2019")
	check(g.deficit_pct() < -1.0 and g.deficit_pct() > -2.0, "nadwyżka ok. 1,5% PKB")
	check(absf(g.debt_to_gdp() - 59.6) < 1.0, "dług ok. 59,6% PKB")
	check(absf(g.e.unemp - 4.9) < 0.3, "bezrobocie ok. 4,9%")
	check(g.cur() == "€", "waluta: euro")
	for i in range(365 * 4 + 1):
		g.advance_day()
		if g.date.d == 1 and g.date.m == 1:
			print("%d: PKB %.0f mld €, wzrost %.1f%%, inflacja %.1f%%, bezrobocie %.1f%%, stopa %.2f%%, EUR/USD %.3f, 10L %.2f%%, saldo %.1f%%, dług %.1f%%" % [
				g.date.y, g.e.gdp_nom, g.e.growth, g.e.infl_yoy, g.e.unemp, g.e.rate, 1.0 / g.e.eurusd,
				g.e.y10, -g.deficit_pct(), g.debt_to_gdp()])
	check(g.e.rate == 0.0, "stopy ustala EBC: bez zmian mimo sytuacji w Niemczech")
	check(g.e.eur == 1.0, "brak własnego kursu")
	check(g.e.growth > -1.0 and g.e.growth < 4.0, "wzrost PKB w rozsądnym zakresie")
	check(g.e.infl_yoy > 0.0 and g.e.infl_yoy < 4.5, "inflacja w rozsądnym zakresie")
	check(g.e.unemp > 2.0 and g.e.unemp < 9.0, "bezrobocie w rozsądnym zakresie")
	# Koalicja z CDU/CSU, ustawa przez Bundestag i Bundesrat.
	var k = Sim.new()
	k.setup(db, 7)
	Politics.toggle_partner(k, "union", true)
	check(Politics.has_majority(k), "partia gracza z CDU/CSU ma większość")
	var picks: Dictionary = Politics.auto_picks(k)
	check(Politics.politician(k, picks.msw).party == "union", "CDU/CSU dostaje MSW (żądanie koalicyjne)")
	Politics.form_cabinet(k, picks)
	var mb := Parliament.submit_social(k, "marihuana", 2)
	var r := Parliament.tally(k, mb)
	print("  legalna marihuana w Bundestagu: za %.1f, przeciw %.1f, CDU/CSU za %.1f z %.1f" % [r.yes, r.no, r.rows.union.yes, r.rows.union.share])
	check(r.rows.union.no > r.rows.union.yes, "CDU/CSU głosuje przeciw legalizacji marihuany")
	var t: Dictionary = k.tax_params.duplicate(true)
	t.vat.standard = 16.0
	k.apply_budget(t, {})
	for i in range(100):
		k.advance_day()
	check(k.news.any(func(x): return String(x.text).begins_with("Bundestag")), "głosowania odbywają się w Bundestagu")
	check(k.news.any(func(x): return String(x.text).begins_with("Bundesrat")), "Bundesrat głosuje po Bundestagu")
	check(float(k.tax_params.vat.standard) == 16.0, "obniżka VAT do 16% weszła w życie")
