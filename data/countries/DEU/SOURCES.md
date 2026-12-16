# Źródła danych startowych Niemiec (stan na 1 stycznia 2020)

Liczby w `economy.json`, `budget.json`, `politics.json` i `laws.json` są **przybliżeniami**
danych za 2019 rok. Przed premierą trzeba je zweryfikować z tabelami źródłowymi.

| Dane | Wartość w grze | Źródło do weryfikacji |
|---|---|---|
| PKB nominalny 2019 | 3449 mld €, wzrost 0,6% | Destatis, VGR |
| Ludność | 83,17 mln | Destatis |
| Inflacja HICP XII 2019 | 1,5% r/r | Destatis, Eurostat |
| Stopa EBC (operacje refinansujące) | 0,00% | EBC |
| EUR/USD 31.12.2019 | 1,1234 | EBC, kurs referencyjny |
| Rentowność Bundów 10L | −0,19% | Bundesbank |
| Bezrobocie (BA) XII 2019 | 4,9% (kraje związkowe: BA) | Bundesagentur für Arbeit |
| Przeciętne wynagrodzenie brutto | 3994 € (pełny etat) | Destatis |
| Płaca minimalna 2020 | 9,35 €/godz. | Mindestlohnkommission |
| Dług sektora instytucji rządowych | 2057 mld €, ok. 59,6% PKB | Eurostat, Bundesbank |
| Nadwyżka 2019 | ok. 1,5% PKB | Destatis |
| PKB krajów związkowych (udziały) | patrz `tools/germany_data.py` | Arbeitskreis VGR der Länder |
| Dochody i wydatki | patrz `budget.json` | BMF, Destatis (Finanzen und Steuern), Eurostat COFOG |
| Stawki 2020 | PIT 14–42% (45% od 270 501 €), kwota wolna 9408 €; KSt 15% + Soli + Gewerbesteuer; VAT 19/7% | ustawy podatkowe |
| Wynik wyborów 2017 | CDU/CSU 246, SPD 153, AfD 94, FDP 80, Linke 69, Zieloni 67 (z 709) | Bundeswahlleiter |

Stawka PIT w grze to model dwustopniowy: „stawka w strefie progresji” to przybliżona średnia
w liniowo-progresywnej strefie 14–42%.
