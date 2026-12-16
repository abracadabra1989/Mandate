# Mandate

Strategia ekonomiczno-polityczna w czasie rzeczywistym. Gracz wygrywa wybory i 1 stycznia 2020 roku
przejmuje rząd w prawdziwym kraju. Na start grywalna jest Polska. Sercem gry jest gospodarka.

Silnik: **Godot 4.4** (renderer GL Compatibility), czysty GDScript, interfejs budowany w kodzie.

## Co już działa

- **Mapa świata** (Natural Earth, granice z punktu widzenia Polski), Polska podzielona na 16 województw.
  Przesuwanie (przeciąganie, WASD/strzałki), przybliżanie kółkiem, wybór regionu kliknięciem.
- **Tryby mapy**: polityczna, PKB na osobę, bezrobocie, specjalizacja (ikony: kopalnie, fabryki, pola, porty…).
- **Czas** płynie dzień po dniu, z pauzą (spacja) i 5 prędkościami (klawisze 1–5).
  Gospodarka liczy się co tydzień, bank centralny, kurs, budżet i statystyki co miesiąc.
- **Gospodarka Polski** od stanu z końca 2019 roku: 14 sektorów w każdym województwie, popyt
  (konsumpcja, inwestycje, zakupy państwa, eksport, import), potencjał, zatrudnienie i bezrobocie
  w regionach, płace, inflacja z rozbiciem na składniki, RPP ustalająca stopy, kurs EUR/PLN,
  rentowność obligacji, dług i rating.
- **Budżet**: gracz ustawia każdy podatek (PIT: stawki, próg, kwota wolna, ulga na dziecko; CIT; VAT;
  akcyza; składki ZUS i zdrowotna; podatek bankowy) i każdą z 15 pozycji wydatków. Minister finansów
  pokazuje prognozę skutków przed wprowadzeniem zmian.
- **Panele**: Gospodarka (źródła wzrostu i inflacji, sektory, wykresy), Budżet i finanse, panel województwa.

## Uruchomienie

Otwórz folder w Godot 4.4+ i uruchom (F5). Główna scena: `scenes/main.tscn`.

## Testy

```
godot --headless --import
godot --headless --script res://tests/sim_test.gd      # symulacja: 4 lata gry, kalibracja, decyzje
godot --headless res://tests/ui_smoke_test.tscn          # interfejs
```

Zrzuty ekranu: `SCREENS=/tmp/zrzuty xvfb-run -a godot --rendering-driver opengl3 --resolution 1600x900 res://tests/ui_smoke_test.tscn`

## Układ

- `data/` – dane: `world_map.json` (mapa), `poland_2020.json` (makro, województwa, sektory), `budget_2020.json` (podatki, wydatki), `SOURCES.md`
- `tools/` – skrypty Pythona budujące dane (`build_map.py`, `poland_data.py`)
- `scripts/core/game.gd` – autoload `Game`: dane, czas, sygnały
- `scripts/sim/` – symulacja (`sim.gd` gospodarka i finanse, `budget.gd` podatki, `calendar.gd`)
- `scripts/ui/` – interfejs (mapa, napisy na mapie, panele, wykresy, styl)
- `tests/` – testy uruchamiane też na GitHubie (zakładka Actions)

Czcionka Inter (SIL Open Font License, `assets/fonts/OFL.txt`).
