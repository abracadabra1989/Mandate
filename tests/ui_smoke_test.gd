## Test interfejsu: uruchamia główny widok, puszcza czas, otwiera panele, zmienia budżet.
## Z ustawioną zmienną SCREENS=<katalog> zapisuje też zrzuty ekranu (wtedy uruchamiać z oknem, np. xvfb-run).
extends Node

const Main := preload("res://scripts/ui/main.gd")
const Politics := preload("res://scripts/sim/politics.gd")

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
	main.map.focus_poland()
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
