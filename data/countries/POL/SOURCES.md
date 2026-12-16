# Źródła danych startowych (stan na 1 stycznia 2020)

Liczby w `poland_2020.json` i `budget_2020.json` są **przybliżeniami** danych za 2019 rok.
Przed premierą trzeba je zweryfikować z tabelami źródłowymi.

| Dane | Wartość w grze | Źródło do weryfikacji |
|---|---|---|
| PKB nominalny 2019 | 2288 mld zł, wzrost 4,5% | GUS, rachunki narodowe |
| Ludność 31.12.2019 | 38,38 mln | GUS, Ludność. Stan i struktura |
| Inflacja CPI XII 2019 | 3,4% r/r | GUS |
| Stopa referencyjna NBP | 1,50% | NBP |
| Kurs EUR/PLN, USD/PLN 31.12.2019 | 4,2585 / 3,7977 | NBP, tabela A |
| Bezrobocie rejestrowane XII 2019 | 5,2% (województwa: GUS) | GUS, Bezrobocie rejestrowane |
| Przeciętne wynagrodzenie 2019 | 4918 zł (województwa: GUS) | GUS |
| Płaca minimalna 2020 | 2600 zł | Rozporządzenie RM |
| Dług sektora finansów publicznych (def. UE) | 1045 mld zł, ok. 45,7% PKB | Eurostat, MF |
| Deficyt 2019 | ok. 0,7% PKB | Eurostat |
| PKB województw 2019 (udziały) | patrz `tools/poland_data.py` | GUS, rachunki regionalne |
| Dochody: VAT, akcyza, PIT, CIT, składki | patrz `budget_2020.json` | MF (wykonanie budżetu), ZUS, NFZ, Eurostat |
| Wydatki według funkcji | patrz `budget_2020.json` | Eurostat COFOG 2019 |
| Struktura sektorów (wartość dodana, pracujący) | patrz `tools/poland_data.py` | GUS, BAEL |
| Stawki podatków 2020 | PIT 17/32%, próg 85 528 zł; CIT 19/9%; VAT 23/8/5% | ustawy podatkowe |

Podział produkcji województw na sektory jest szacunkiem (struktura krajowa × specjalizacja regionu,
dopasowana metodą RAS do PKB regionów i struktury kraju).

Mapa: Natural Earth 10m (domena publiczna), wersja granic z punktu widzenia Polski.
