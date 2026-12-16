"""Buduje data/countries/DEU/economy.json: stan Niemiec na 1 stycznia 2020.

Liczby to przybliżenia danych Destatis, Bundesbanku, Bundesagentur für Arbeit i Eurostatu
za 2019 rok (do weryfikacji, patrz data/countries/DEU/SOURCES.md). Kwoty w mld euro.
Podział produkcji krajów związkowych na sektory: ta sama metoda co dla Polski (RAS).

Użycie: python germany_data.py ../data/countries/DEU/economy.json
"""
import sys

from poland_data import build

# id, nazwa, udział w wartości dodanej (%), udział w pracujących (%), struktura popytu
SECTORS = [
    ('rol', 'Rolnictwo', 0.9, 1.3, {'C': 0.55, 'I': 0.0, 'G': 0.05, 'X': 0.40}),
    ('gor', 'Górnictwo', 0.2, 0.2, {'C': 0.05, 'I': 0.15, 'G': 0.0, 'X': 0.30, 'E': 0.50}),
    ('ene', 'Energetyka', 2.5, 0.9, {'C': 0.45, 'I': 0.0, 'G': 0.05, 'X': 0.02, 'E': 0.48}),
    ('cie', 'Przemysł ciężki', 8.0, 6.0, {'C': 0.05, 'I': 0.40, 'G': 0.05, 'X': 0.50}),
    ('lek', 'Przemysł lekki', 7.5, 7.0, {'C': 0.50, 'I': 0.05, 'G': 0.0, 'X': 0.45}),
    ('mot', 'Motoryzacja', 5.0, 2.1, {'C': 0.15, 'I': 0.15, 'G': 0.0, 'X': 0.70}),
    ('zbr', 'Zbrojeniówka', 0.3, 0.2, {'C': 0.0, 'I': 0.0, 'G': 0.70, 'X': 0.30}),
    ('bud', 'Budownictwo', 5.6, 5.8, {'C': 0.15, 'I': 0.70, 'G': 0.15, 'X': 0.0}),
    ('han', 'Handel', 15.4, 16.2, {'C': 0.75, 'I': 0.10, 'G': 0.0, 'X': 0.15}),
    ('tra', 'Transport i logistyka', 5.0, 5.0, {'C': 0.35, 'I': 0.05, 'G': 0.05, 'X': 0.55}),
    ('fin', 'Finanse', 3.8, 2.6, {'C': 0.55, 'I': 0.35, 'G': 0.0, 'X': 0.10}),
    ('usl', 'IT i usługi', 25.0, 19.5, {'C': 0.50, 'I': 0.15, 'G': 0.05, 'X': 0.30}),
    ('tur', 'Turystyka', 1.6, 4.0, {'C': 0.75, 'I': 0.0, 'G': 0.0, 'X': 0.25}),
    ('pub', 'Usługi publiczne', 19.0, 29.2, {'C': 0.08, 'I': 0.0, 'G': 0.92, 'X': 0.0}),
]

# Kraje związkowe: ludność 2019 (tys.), udział w PKB (%), bezrobocie XII 2019 (%, BA),
# przeciętne wynagrodzenie brutto (euro miesięcznie), specjalizacja, atuty na mapie.
PROVINCES = {
    'de_bw': ('Badenia-Wirtembergia', 11100, 15.1, 3.2, 4150, {'mot': 2.0, 'cie': 1.4, 'usl': 1.0, 'zbr': 1.2}, ['motoryzacja (Daimler, Porsche, Bosch)', 'maszyny', 'IT']),
    'de_by': ('Bawaria', 13125, 18.2, 2.8, 4100, {'mot': 1.7, 'zbr': 1.8, 'usl': 1.1, 'tur': 1.3, 'rol': 1.3}, ['motoryzacja (BMW, Audi)', 'lotnictwo i zbrojeniówka', 'turystyka (Alpy)']),
    'de_be': ('Berlin', 3669, 4.6, 7.7, 4100, {'usl': 1.4, 'pub': 1.2, 'tur': 1.6, 'cie': 0.3, 'mot': 0.2, 'rol': 0.05, 'gor': 0.05}, ['administracja federalna', 'start-upy i IT', 'turystyka']),
    'de_bb': ('Brandenburgia', 2522, 2.1, 5.6, 3200, {'ene': 2.5, 'gor': 3.0, 'rol': 2.0, 'tra': 1.3, 'usl': 0.6}, ['węgiel brunatny (Łużyce)', 'energetyka', 'logistyka']),
    'de_hb': ('Brema', 681, 1.0, 9.5, 3900, {'tra': 2.0, 'mot': 1.5, 'zbr': 2.0, 'rol': 0.1}, ['porty', 'motoryzacja (Mercedes)', 'lotnictwo i kosmos']),
    'de_hh': ('Hamburg', 1847, 3.5, 6.1, 4500, {'tra': 2.0, 'fin': 1.8, 'usl': 1.3, 'rol': 0.1, 'cie': 0.8, 'gor': 0.1}, ['port Hamburg', 'handel zagraniczny', 'media']),
    'de_he': ('Hesja', 6288, 8.5, 4.3, 4300, {'fin': 2.8, 'usl': 1.2, 'tra': 1.4, 'cie': 1.1}, ['finanse (Frankfurt)', 'lotnisko i logistyka', 'chemia i farmacja']),
    'de_mv': ('Meklemburgia-Pomorze Przednie', 1608, 1.3, 7.0, 3050, {'rol': 3.0, 'tur': 2.5, 'ene': 1.3, 'usl': 0.5}, ['turystyka (Bałtyk)', 'rolnictwo', 'wiatraki']),
    'de_ni': ('Dolna Saksonia', 7994, 8.8, 4.8, 3800, {'mot': 2.0, 'rol': 2.0, 'ene': 1.3}, ['motoryzacja (Volkswagen)', 'rolnictwo', 'energia wiatrowa']),
    'de_nw': ('Nadrenia Północna-Westfalia', 17947, 20.9, 6.2, 4000, {'cie': 1.4, 'ene': 1.4, 'gor': 2.0, 'fin': 1.1, 'han': 1.05}, ['chemia (Bayer)', 'stal (Zagłębie Ruhry)', 'węgiel brunatny']),
    'de_rp': ('Nadrenia-Palatynat', 4094, 4.2, 4.3, 3750, {'cie': 2.2, 'rol': 1.3, 'tur': 1.1}, ['chemia (BASF)', 'wino', 'turystyka']),
    'de_sl': ('Saara', 987, 1.1, 6.2, 3700, {'mot': 2.0, 'cie': 1.8, 'gor': 1.5}, ['stal', 'motoryzacja', 'dawne kopalnie']),
    'de_sn': ('Saksonia', 4072, 3.7, 5.5, 3200, {'mot': 1.5, 'cie': 1.2, 'gor': 1.5, 'usl': 0.9}, ['motoryzacja (VW, BMW, Porsche)', 'mikroelektronika', 'węgiel brunatny']),
    'de_st': ('Saksonia-Anhalt', 2195, 1.9, 7.0, 3150, {'cie': 1.6, 'rol': 2.0, 'ene': 1.4, 'gor': 1.5}, ['chemia (Leuna)', 'rolnictwo', 'energetyka']),
    'de_sh': ('Szlezwik-Holsztyn', 2904, 2.8, 5.2, 3600, {'tra': 1.4, 'rol': 1.8, 'tur': 1.8, 'ene': 1.6}, ['energia wiatrowa', 'turystyka', 'porty']),
    'de_th': ('Turyngia', 2133, 1.9, 5.2, 3100, {'mot': 1.3, 'cie': 1.3, 'lek': 1.3, 'rol': 1.3}, ['optyka (Jena)', 'przemysł', 'motoryzacja']),
}

MACRO = {
    'gdp': 3449.0, 'gdp_growth': 0.6, 'population': 83.167,
    'cpi': 1.5,                 # inflacja HICP r/r, grudzień 2019
    'cpi_target': 2.0,          # cel EBC: blisko 2%
    'policy_rate': 0.0,         # stopa podstawowa EBC (operacje refinansujące)
    'fx_eur': 1.0, 'fx_usd': 0.8902,   # euro za 1 EUR i za 1 USD (EUR/USD 1,1234)
    'term_premium': -0.2,       # Bundy są poniżej stopy EBC (bezpieczna przystań)
    'bond_10y': -0.19,
    'debt': 2057.0,             # dług sektora instytucji rządowych (def. UE), mld euro
    'debt_avg_cost': 1.3,
    'unemployment': 4.9,        # stopa bezrobocia rejestrowanego (BA), XII 2019
    'avg_wage': 3994.0,         # przeciętne wynagrodzenie brutto (pełny etat), euro
    'min_wage': 1584.0,         # płaca minimalna 9,35 euro/godz. w 2020, w przeliczeniu na miesiąc
    'labour_force_ratio': 0.553,
    'demand': {'C': 52.0, 'I': 18.0, 'G': 22.5, 'X': 47.0, 'M': 39.5},
    'rating': 'AAA',
    'foreign_growth': 1.2,
    'oil_usd': 66.0, 'gas_eur_mwh': 12.0,
    'wage_growth': 3.0,         # wzrost płac nominalnych 2019, %
    'children': 13.7,           # mln dzieci (do ulgi na dziecko)
    # Trendy długookresowe: dojrzała gospodarka, wolniejsza wydajność, imigracja podtrzymuje siłę roboczą.
    'trend': {'productivity': 0.7, 'u_nat': 5.8, 'export_gain': 1.5, 'labour_force': 0.2},
}


def main():
    build(sys.argv[1], SECTORS, PROVINCES, MACRO,
          'Przybliżony stan Niemiec na 1 stycznia 2020 (dane za 2019). Mld euro rocznie, tys. osób, mln mieszkańców.')


if __name__ == '__main__':
    main()
