# Mandate

Strategia ekonomiczno-polityczna w czasie rzeczywistym. Gracz wygrywa wybory i 1 stycznia 2020 roku
przejmuje rząd w prawdziwym kraju. Grywalne są Polska i Niemcy (kraj wybiera się na ekranie startowym).
Sercem gry jest gospodarka.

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
- **Rząd**: gra zaczyna się od tworzenia gabinetu. Fikcyjna partia gracza (nazwę ustawia gracz) wygrała wybory 2019.
  Na starcie gracz wybiera wariant: samodzielne rządy (55% miejsc) albo rząd koalicyjny (41,3% miejsc).
  Udziały w parlamencie są w procentach, żeby model działał dla każdego kraju; do rządzenia i uchwalania
  ustaw potrzeba 51% miejsc. Prawdziwe partie dzielą resztę miejsc według swoich wyników. W wariancie
  koalicyjnym trzeba zaprosić koalicjantów: każdy ma żądania (resort, podatki, wydatki, deficyt) i oczekuje
  stanowisk według swojego udziału w miejscach. Do 10 resortów jest 80 kandydatów: fikcyjni politycy partii gracza, prawdziwi politycy
  koalicjantów (opcja fikcyjnych nazwisk) i fachowcy, z cechami: kompetencja, lojalność, popularność, poglądy.
  Kompetencja ministra wpływa na gospodarkę (podatki, inwestycje, energia, eksport, edukacja), a słaby lub
  nielojalny minister daje niepewne prognozy. Nielojalny może wywołać przeciek, sabotaż albo bunt z odejściem
  posłów. Poparcie rządu zależy od gospodarki, ministrów,
  koalicji i decyzji budżetowych.
- **Parlament i ustawy**: każda zmiana podatków i wydatków oraz każda zmiana prawa to ustawa, która idzie
  ścieżką: konsultacje (14 dni, można pominąć), głosowanie w Sejmie, Senat (gdy odrzuci, Sejm głosuje ponownie)
  i 14 dni vacatio legis. Tryb pilny skraca ścieżkę. Do przyjęcia potrzeba 51% wszystkich miejsc.
  Gracz widzi przewidywany wynik głosowania klub po klubie. Klub gracza ma trzy frakcje (liberałowie,
  konserwatyści, skrzydło socjalne) i dyscyplinę: posłowie, którym ustawa się nie podoba, mogą głosować
  wbrew linii, a frakcja z długo niskim zadowoleniem robi rozłam. Gracz może znieść dyscyplinę (głosowanie
  wolne) albo negocjować głosy innych klubów pakietem pieniędzy dla ich wyborców. Koalicjanci głosują według
  zadowolenia i swojej umowy koalicyjnej i pamiętają ustawy wbrew sobie. Opozycja składa własne projekty.
- **Spory światopoglądowe i społeczne** nazwane wprost: prawo do aborcji, związki osób tej samej płci,
  edukacja seksualna, religia w szkołach, eutanazja, prawo do broni, marihuana, handel w niedziele,
  polityka klimatyczna. Każdy ma stan prawny z 2020 roku, opinię publiczną, stanowiska partii i frakcji;
  część ma skutki gospodarcze (akcyza z marihuany, konsumpcja przy handlu w niedziele, inwestycje i ceny
  energii przy polityce klimatycznej). Zmiana wbrew opinii obniża poparcie i może wywołać protesty.
- **Panele**: Parlament, Gospodarka (źródła wzrostu i inflacji, sektory, wykresy), Budżet i finanse, panel województwa.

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

- `data/` – dane: `world_map.json` (mapa), `countries.json` (lista grywalnych krajów), `law_topics.json` (wspólne tematy ustaw: opcje, skutki, frakcje)
- `data/countries/<ISO3>/` – profil kraju: `country.json` (ustrój: izby, etapy ustawy, próg, kadencja, data wyborów; waluta albo euro; urząd statystyczny, limit długu), `economy.json` (makro, regiony, sektory), `budget.json` (podatki, wydatki), `politics.json` (partie, warianty startu, koalicja, resorty, kandydaci), `laws.json` (stan prawa, sondaże, stanowiska partii), `SOURCES.md`
- Nowy kraj = nowy katalog z tymi plikami + wpis w `countries.json` (+ regiony w `tools/build_map.py`, jeśli ma być podzielony na prowincje). Kraj ze strefy euro (`currency.euro`) nie ma własnych stóp ani kursu – stopy ustala EBC.
- `tools/` – skrypty Pythona budujące dane (`build_map.py`, `poland_data.py`, `germany_data.py`)
- `scripts/core/game.gd` – autoload `Game`: dane, czas, sygnały
- `scripts/sim/` – symulacja (`sim.gd` gospodarka i finanse, `budget.gd` podatki, `politics.gd` rząd i koalicja, `calendar.gd`)
- `scripts/ui/` – interfejs (mapa, napisy na mapie, panele, wykresy, styl)
- `tests/` – testy uruchamiane też na GitHubie (zakładka Actions)

Czcionka Inter (SIL Open Font License, `assets/fonts/OFL.txt`).
