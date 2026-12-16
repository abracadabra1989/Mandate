## Test interfejsu: uruchamia główny widok, puszcza czas, otwiera panele, zmienia budżet.
## Z ustawioną zmienną SCREENS=<katalog> zapisuje też zrzuty ekranu (wtedy uruchamiać z oknem, np. xvfb-run).
extends Node

const Main := preload("res://scripts/ui/main.gd")
const Politics := preload("res://scripts/sim/politics.gd")
const Parliament := preload("res://scripts/sim/parliament.gd")
const BudgetPanel := preload("res://scripts/ui/budget_panel.gd")

var main
var shots := ""


func _ready() -> void:
	shots = OS.get_environment("SCREENS")
	main = Main.new()
	add_child(main)
	await _frames(5)
	await _shot("00-rzad-pusty")
	var f = main._formation
	f._set_mode("solo")
	f.picks = Politics.auto_picks(Game.sim)
	f._rebuild()
	await _frames(3)
	await _shot("00b-rzad-samodzielny")
	f._set_mode("coalition")
	Politics.toggle_partner(Game.sim, "lew", true)
	Politics.toggle_partner(Game.sim, "psl", true)
	f.picks = Politics.auto_picks(Game.sim)
	f._rebuild()
	await _frames(3)
	await _shot("01-rzad-tworzenie")
	f._on_swear()
	await _frames(3)
	if not Game.sim.pol.formed:
		push_error("Rząd nie został zaprzysiężony")
	await _shot("02-mapa-polityczna")
	# Rok gry
	for i in range(366):
		Game.advance_day()
	await _frames(3)
	main.map.select("sla")
	await _frames(3)
	await _shot("03-slask")
	main._set_mode(3)
	main.map.select("pom")
	await _frames(3)
	await _shot("04-specjalizacja")
	main._set_mode(2)
	main.map.select("")
	await _frames(3)
	await _shot("05-bezrobocie")
	main._set_mode(0)
	main.map.zoom_at(Vector2(800, 450), 0.12)
	await _frames(3)
	await _shot("06-swiat")
	main.map.focus_home()
	main.open_panel("budget")
	await _frames(3)
	var bp = main._modal_panel
	bp._spins["t/vat/standard"].value = 25
	bp._spins["s/defence"].value = 60
	await _frames(3)
	await _shot("07-budzet")
	bp._apply()
	await _frames(2)
	main.close_panel()
	# Parlament: projekt budżetu w drodze, nowe projekty światopoglądowe, negocjacje.
	main.open_panel("parliament")
	await _frames(3)
	Game.parliament_action(func(s): Parliament.submit_social(s, "zwiazki", 2))
	Game.parliament_action(func(s): Parliament.submit_social(s, "aborcja", 0))
	await _frames(3)
	await _shot("10-parlament")
	var bud: Dictionary = Game.sim.parl.bills.filter(func(x): return x.kind == "budget")[0]
	Game.parliament_action(func(s): Parliament.negotiate(s, bud, "pis"))
	Game.parliament_action(func(s): Parliament.skip_consult(s, bud))
	for i in range(20):
		Game.advance_day()
	await _frames(3)
	await _shot("11-parlament-glosowania")
	main._modal_panel.navigate.emit("budget")
	await _frames(3)
	if not (main._modal_panel is BudgetPanel):
		push_error("Przejście z parlamentu do budżetu nie działa")
	main.close_panel()
	for i in range(200):
		Game.advance_day()
	main.open_panel("economy")
	await _frames(4)
	await _shot("08-gospodarka")
	main.close_panel()
	main.open_panel("cabinet")
	await _frames(4)
	await _shot("09-rzad")
	main._modal_panel._pick("finanse", "g_fin2")
	await _frames(3)
	main.close_panel()
	# Niemcy: wybór kraju na ekranie tworzenia rządu, mapa, budżet w euro, Bundestag.
	main.switch_country("DEU")
	await _frames(4)
	for c in get_children():
		if c.get_script() == Main and not c.is_queued_for_deletion():
			main = c
	if Game.country_id != "DEU" or main._formation == null:
		push_error("Zmiana kraju nie działa")
	var fd = main._formation
	fd._set_mode("coalition")
	Politics.toggle_partner(Game.sim, "union", true)
	fd.picks = Politics.auto_picks(Game.sim)
	fd._rebuild()
	await _frames(3)
	await _shot("20-de-rzad")
	fd._on_swear()
	await _frames(3)
	for i in range(40):
		Game.advance_day()
	main.map.select("de_by")
	await _frames(3)
	await _shot("21-de-mapa")
	main.map.select("")
	main._set_mode(1)
	await _frames(3)
	await _shot("22-de-pkb")
	main._set_mode(0)
	main.open_panel("budget")
	await _frames(3)
	main._modal_panel._spins["t/vat/standard"].value = 16
	await _frames(3)
	await _shot("23-de-budzet")
	main._modal_panel._apply()
	main.close_panel()
	main.open_panel("parliament")
	Game.parliament_action(func(s): Parliament.submit_social(s, "marihuana", 2))
	await _frames(3)
	await _shot("24-de-bundestag")
	main.close_panel()
	main.open_panel("economy")
	await _frames(3)
	await _shot("25-de-gospodarka")
	main.close_panel()
	print("UI SMOKE TEST OK")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame


func _shot(name: String) -> void:
	if shots == "":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(shots)
	img.save_png(shots.path_join(name + ".png"))
	print("zrzut: ", name)
