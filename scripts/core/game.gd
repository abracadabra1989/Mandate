## Autoload „Game”: wczytuje dane, trzyma symulację i steruje upływem czasu.
extends Node

const Sim := preload("res://scripts/sim/sim.gd")

signal day_passed
signal month_passed
signal speed_changed(speed: int, paused: bool)
signal budget_changed
signal news_added

## Ile sekund trwa jeden dzień gry przy prędkości 1..5.
const SECONDS_PER_DAY := [1.0, 0.5, 0.25, 0.1, 0.03]

var db := {}
var sim
var speed := 2
var paused := true
var _acc := 0.0


func _ready() -> void:
	db = load_db()
	new_game()


static func load_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Brak pliku: " + path)
		return {}
	return JSON.parse_string(f.get_as_text())


static func load_db() -> Dictionary:
	return {
		"map": load_json("res://data/world_map.json"),
		"poland": load_json("res://data/poland_2020.json"),
		"budget": load_json("res://data/budget_2020.json"),
		"politics": load_json("res://data/politics_2020.json"),
		"laws": load_json("res://data/laws_2020.json"),
	}


func new_game(seed_value: int = 2020) -> void:
	sim = Sim.new()
	sim.setup(db, seed_value)
	paused = true
	_acc = 0.0


func set_speed(s: int) -> void:
	speed = clampi(s, 1, 5)
	speed_changed.emit(speed, paused)


func set_paused(p: bool) -> void:
	if not p and not sim.pol.formed:
		p = true  # czas rusza dopiero po zaprzysiężeniu rządu
	paused = p
	speed_changed.emit(speed, paused)


func toggle_pause() -> void:
	set_paused(not paused)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_toggle"):
		toggle_pause()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode
		if k >= KEY_1 and k <= KEY_5:
			set_speed(k - KEY_1 + 1)
		elif k == KEY_EQUAL or k == KEY_KP_ADD:
			set_speed(speed + 1)
		elif k == KEY_MINUS or k == KEY_KP_SUBTRACT:
			set_speed(speed - 1)


func _process(delta: float) -> void:
	if paused or sim == null:
		return
	_acc += delta
	var spd: float = SECONDS_PER_DAY[speed - 1]
	var steps := 0
	while _acc >= spd and steps < 10:
		_acc -= spd
		steps += 1
		advance_day()


func advance_day() -> void:
	var n_news: int = sim.news.size()
	var ev: Array = sim.advance_day()
	day_passed.emit()
	if "month" in ev:
		month_passed.emit()
		government_changed.emit()
	if "parliament" in ev or "month" in ev:
		parliament_changed.emit()
	if "parliament" in ev:
		budget_changed.emit()
	if sim.news.size() != n_news:
		news_added.emit()


signal government_changed
signal parliament_changed


func apply_budget(taxes: Dictionary, spend: Dictionary) -> bool:
	var n_news: int = sim.news.size()
	var ok: bool = sim.apply_budget(taxes, spend)
	budget_changed.emit()
	government_changed.emit()
	parliament_changed.emit()
	if sim.news.size() != n_news:
		news_added.emit()
	return ok


## Każda akcja gracza w parlamencie (projekt, tryb pilny, negocjacje...) przez tę funkcję,
## żeby interfejs dostał sygnały. f dostaje sim.
func parliament_action(f: Callable) -> Variant:
	var n_news: int = sim.news.size()
	var r = f.call(sim)
	parliament_changed.emit()
	government_changed.emit()
	if sim.news.size() != n_news:
		news_added.emit()
	return r


func form_cabinet(picks: Dictionary, fictional: bool) -> void:
	var n_news: int = sim.news.size()
	sim.Politics.form_cabinet(sim, picks, fictional)
	sim.revenue = sim.Budget.revenues(sim)
	government_changed.emit()
	budget_changed.emit()
	if sim.news.size() != n_news:
		news_added.emit()


func appoint(ministry: String, pid: String) -> void:
	var n_news: int = sim.news.size()
	sim.Politics.appoint(sim, ministry, pid)
	government_changed.emit()
	if sim.news.size() != n_news:
		news_added.emit()
