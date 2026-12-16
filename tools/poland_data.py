"""Buduje data/countries/POL/economy.json: stan Polski na 1 stycznia 2020.

Liczby krajowe i wojewódzkie są przybliżeniami danych GUS, NBP, MF i Eurostatu
za 2019 rok (stan na koniec 2019 lub cały rok 2019). Do dokładnej weryfikacji
z tabelami źródłowymi (patrz data/SOURCES.md).

Podział produkcji województw na sektory jest szacunkiem: krajowa struktura
wartości dodanej razy mnożniki specjalizacji regionu, dopasowana metodą RAS tak,
żeby sumy województw zgadzały się z PKB regionów, a sumy sektorów ze strukturą kraju.

Użycie: python poland_data.py ../data/countries/POL/economy.json
Funkcja build() służy też innym krajom (np. germany_data.py).
"""
import json
import sys

GDP_2019 = 2288.0          # mld zł, PKB nominalny 2019
POP = 38.383               # mln, 31.12.2019

# Sektory: udział w wartości dodanej kraju (%), udział w pracujących (%),
# struktura popytu (konsumpcja C, inwestycje I, państwo G, eksport X), udział importu w popycie.
SECTORS = [
    # id, nazwa, gva%, emp%, {C,I,G,X}
    ('rol', 'Rolnictwo', 2.6, 9.0, {'C': 0.55, 'I': 0.0, 'G': 0.05, 'X': 0.40}),
    ('gor', 'Górnictwo', 1.6, 1.1, {'C': 0.05, 'I': 0.15, 'G': 0.0, 'X': 0.30, 'E': 0.50}),
    ('ene', 'Energetyka', 3.2, 1.2, {'C': 0.45, 'I': 0.0, 'G': 0.05, 'X': 0.02, 'E': 0.48}),
    ('cie', 'Przemysł ciężki', 7.0, 5.5, {'C': 0.05, 'I': 0.40, 'G': 0.05, 'X': 0.50}),
    ('lek', 'Przemysł lekki', 8.6, 9.0, {'C': 0.50, 'I': 0.05, 'G': 0.0, 'X': 0.45}),
    ('mot', 'Motoryzacja', 3.0, 2.3, {'C': 0.15, 'I': 0.15, 'G': 0.0, 'X': 0.70}),
    ('zbr', 'Zbrojeniówka', 0.4, 0.3, {'C': 0.0, 'I': 0.0, 'G': 0.85, 'X': 0.15}),
    ('bud', 'Budownictwo', 7.5, 7.6, {'C': 0.15, 'I': 0.70, 'G': 0.15, 'X': 0.0}),
    ('han', 'Handel', 17.4, 15.3, {'C': 0.75, 'I': 0.10, 'G': 0.0, 'X': 0.15}),
    ('tra', 'Transport i logistyka', 6.6, 6.4, {'C': 0.35, 'I': 0.05, 'G': 0.05, 'X': 0.55}),
    ('fin', 'Finanse', 4.3, 2.0, {'C': 0.55, 'I': 0.35, 'G': 0.0, 'X': 0.10}),
    ('usl', 'IT i usługi', 18.4, 13.5, {'C': 0.50, 'I': 0.15, 'G': 0.05, 'X': 0.30}),
    ('tur', 'Turystyka', 2.4, 3.3, {'C': 0.75, 'I': 0.0, 'G': 0.0, 'X': 0.25}),
    ('pub', 'Usługi publiczne', 17.0, 23.5, {'C': 0.08, 'I': 0.0, 'G': 0.92, 'X': 0.0}),
]

# Województwa: ludność 31.12.2019 (tys.), udział w PKB 2019 (%), stopa bezrobocia
# rejestrowanego XII 2019 (%), przeciętne wynagrodzenie brutto 2019 (zł),
# mnożniki specjalizacji (1 = jak średnia krajowa), atuty widoczne na mapie.
PROVINCES = {
    'dol': ('dolnośląskie', 2900, 8.5, 4.6, 5060, {'gor': 3.0, 'mot': 1.6, 'cie': 1.3, 'usl': 1.1, 'tur': 1.2, 'rol': 0.7}, ['miedź (KGHM)', 'motoryzacja', 'usługi dla biznesu']),
    'kuj': ('kujawsko-pomorskie', 2073, 4.3, 7.4, 4400, {'cie': 1.4, 'lek': 1.3, 'rol': 1.5, 'usl': 0.7}, ['chemia', 'przetwórstwo żywności', 'rolnictwo']),
    'lbl': ('lubelskie', 2108, 3.8, 7.4, 4560, {'rol': 2.3, 'gor': 1.4, 'zbr': 1.0, 'usl': 0.7, 'pub': 1.15}, ['rolnictwo', 'węgiel (Bogdanka)', 'lotnictwo (Świdnik)']),
    'lbu': ('lubuskie', 1011, 2.2, 4.9, 4430, {'lek': 1.8, 'mot': 1.2, 'rol': 1.0, 'tra': 1.2}, ['przemysł drzewny', 'motoryzacja', 'logistyka']),
    'ldz': ('łódzkie', 2455, 6.0, 5.1, 4590, {'ene': 2.6, 'gor': 1.4, 'lek': 1.4, 'tra': 1.3, 'rol': 1.2}, ['energetyka (Bełchatów)', 'przemysł lekki', 'logistyka']),
    'mal': ('małopolskie', 3410, 8.3, 4.0, 4890, {'usl': 1.3, 'tur': 1.9, 'cie': 1.1, 'rol': 0.6}, ['IT i usługi', 'turystyka', 'hutnictwo']),
    'maz': ('mazowieckie', 5423, 22.5, 4.3, 6130, {'fin': 2.1, 'usl': 1.45, 'han': 1.15, 'pub': 0.85, 'rol': 0.8, 'gor': 0.1, 'cie': 0.7, 'lek': 0.7, 'mot': 0.4}, ['finanse', 'IT i usługi', 'handel', 'rafineria (Płock)']),
    'opo': ('opolskie', 983, 2.0, 5.8, 4480, {'cie': 1.6, 'ene': 1.5, 'rol': 1.4, 'usl': 0.6}, ['chemia i cement', 'energetyka', 'rolnictwo']),
    'pkr': ('podkarpackie', 2127, 3.9, 7.8, 4290, {'zbr': 4.0, 'cie': 1.4, 'lek': 1.1, 'usl': 0.7, 'rol': 1.0}, ['lotnictwo (Dolina Lotnicza)', 'zbrojeniówka', 'przemysł']),
    'pdl': ('podlaskie', 1179, 2.1, 6.6, 4320, {'rol': 2.4, 'lek': 1.3, 'usl': 0.6, 'tur': 1.2}, ['mleczarstwo', 'rolnictwo', 'meble']),
    'pom': ('pomorskie', 2346, 5.9, 4.4, 5100, {'tra': 1.6, 'cie': 1.2, 'usl': 1.15, 'tur': 1.5, 'ene': 0.9}, ['porty', 'stocznie i rafineria', 'IT', 'turystyka']),
    'sla': ('śląskie', 4518, 12.3, 3.6, 5170, {'gor': 4.2, 'ene': 1.6, 'cie': 1.6, 'mot': 1.6, 'rol': 0.35, 'zbr': 1.2}, ['węgiel', 'hutnictwo', 'motoryzacja', 'energetyka']),
    'swi': ('świętokrzyskie', 1234, 2.2, 7.6, 4350, {'cie': 1.5, 'zbr': 2.0, 'rol': 1.5, 'usl': 0.6}, ['cement i wapno', 'amunicja', 'rolnictwo']),
    'war': ('warmińsko-mazurskie', 1423, 2.6, 8.7, 4180, {'rol': 1.8, 'lek': 1.4, 'tur': 2.0, 'usl': 0.6}, ['meble i drewno', 'turystyka (Mazury)', 'rolnictwo']),
    'wlk': ('wielkopolskie', 3497, 9.9, 2.8, 4720, {'rol': 1.5, 'lek': 1.3, 'mot': 1.6, 'han': 1.05, 'tra': 1.1}, ['przetwórstwo żywności', 'motoryzacja', 'rolnictwo']),
    'zach': ('zachodniopomorskie', 1697, 3.7, 6.6, 4570, {'tra': 1.5, 'tur': 2.1, 'cie': 1.1, 'rol': 0.9}, ['porty (Szczecin, Świnoujście)', 'turystyka', 'chemia (Police)']),
}

# Makro, stan na koniec 2019 / 1 stycznia 2020.
MACRO = {
    'gdp': GDP_2019, 'gdp_growth': 4.5, 'population': POP,
    'cpi': 3.4,                 # inflacja CPI r/r, grudzień 2019
    'cpi_target': 2.5,
    'policy_rate': 1.50,        # stopa referencyjna NBP
    'fx_eur': 4.2585, 'fx_usd': 3.7977,     # kursy średnie NBP 31.12.2019 (zł za 1 EUR, 1 USD)
    'term_premium': 0.65,       # o ile 10-letnie obligacje są zwykle ponad stopę banku centralnego
    'bond_10y': 2.15,           # rentowność 10-letnich obligacji, koniec 2019
    'debt': 1045.0,             # dług sektora instytucji rządowych i samorządowych (def. UE), mld zł
    'debt_avg_cost': 3.0,       # średni koszt obsługi długu, %
    'unemployment': 5.2,        # stopa bezrobocia rejestrowanego, XII 2019
    'avg_wage': 4918.0,         # przeciętne wynagrodzenie brutto w gospodarce narodowej 2019
    'min_wage': 2600.0,         # płaca minimalna od 1.01.2020
    'labour_force_ratio': 0.434,
    # struktura PKB po stronie popytu (udział w PKB, %): konsumpcja, inwestycje prywatne,
    # zakupy państwa (bez transferów), eksport, import.
    'demand': {'C': 57.5, 'I': 15.0, 'G': 25.0, 'X': 55.5, 'M': 53.0},
    'rating': 'A-',
    'foreign_growth': 1.3,      # wzrost popytu w strefie euro, %
    'oil_usd': 66.0, 'gas_eur_mwh': 12.0,
    'wage_growth': 6.5,         # wzrost płac nominalnych (tempo z końca 2019), %
    'children': 6.9,            # mln dzieci (do ulgi na dziecko)
    # Trendy długookresowe: wydajność (doganianie), bezrobocie naturalne, zyskiwanie udziałów
    # w eksporcie, zmiana liczby osób aktywnych (demografia).
    'trend': {'productivity': 2.5, 'u_nat': 5.5, 'export_gain': 5.0, 'labour_force': -0.25},
}


def ras(base, row_t, col_t, it=200):
    m = [row[:] for row in base]
    for _ in range(it):
        for i, rt in enumerate(row_t):
            s = sum(m[i])
            m[i] = [v * rt / s for v in m[i]]
        for j, ct in enumerate(col_t):
            s = sum(m[i][j] for i in range(len(m)))
            for i in range(len(m)):
                m[i][j] *= ct / s
    return m


def build(out_path, SECTORS, PROVINCES, MACRO, note):
    GDP_2019 = MACRO['gdp']
    POP = MACRO['population']
    sec_ids = [s[0] for s in SECTORS]
    gva_tot = sum(s[2] for s in SECTORS)
    sec_share = [s[2] / gva_tot for s in SECTORS]
    pids = list(PROVINCES)
    pop_tot = sum(PROVINCES[p][1] for p in pids)
    gdp_share_tot = sum(PROVINCES[p][2] for p in pids)
    prov_gdp = [GDP_2019 * PROVINCES[p][2] / gdp_share_tot for p in pids]
    base = [[sec_share[j] * PROVINCES[p][5].get(sec_ids[j], 1.0) for j in range(len(sec_ids))] for p in pids]
    m = ras(base, prov_gdp, [GDP_2019 * s for s in sec_share])

    emp_tot_share = sum(s[3] for s in SECTORS)
    lf_tot = POP * 1000 * MACRO['labour_force_ratio']
    employed_tot = 0.0
    provinces = []
    # Liczymy pracujących: wydajność sektora (PKB na pracującego) z krajowej struktury,
    # w regionie skorygowana płacą (bogatsze regiony = wyższa wydajność).
    sec_prod = [GDP_2019 * sec_share[j] / (s[3] / emp_tot_share) for j, s in enumerate(SECTORS)]
    for i, p in enumerate(pids):
        name, pop, _, unemp, wage, mult, assets = PROVINCES[p]
        pop_m = pop / 1000 * POP / (pop_tot / 1000)
        lf = pop_m * 1000 * MACRO['labour_force_ratio']
        employed = lf * (1 - unemp / 100)
        raw = [m[i][j] / sec_prod[j] for j in range(len(sec_ids))]
        k = employed / sum(raw)
        provinces.append({
            'id': p, 'name': name, 'population': round(pop_m, 4), 'labour_force': round(lf, 1),
            'unemployment': unemp, 'avg_wage': wage, 'assets': assets,
            'sectors': {sec_ids[j]: {'gva': round(m[i][j], 3), 'jobs': round(raw[j] * k, 2)} for j in range(len(sec_ids))},
        })
        employed_tot += employed
    unemp_nat = 100 * (1 - employed_tot / lf_tot)
    out = {
        'note': note,
        'macro': MACRO,
        'sectors': [{'id': s[0], 'name': s[1], 'demand': s[4]} for s in SECTORS],
        'provinces': provinces,
    }
    json.dump(out, open(out_path, 'w'), ensure_ascii=False, indent=1)
    print('bezrobocie (z regionów) %.2f%%, pracujący %.0f tys.' % (unemp_nat, employed_tot))
    for i, p in enumerate(pids):
        top = sorted(range(len(sec_ids)), key=lambda j: -m[i][j] / (GDP_2019 * sec_share[j]) * GDP_2019 / prov_gdp[i])[:3]
        print(p, round(prov_gdp[i]), [sec_ids[j] for j in top])


def main():
    build(sys.argv[1], SECTORS, PROVINCES, MACRO,
          'Przybliżony stan Polski na 1 stycznia 2020 (dane za 2019). Mld zł rocznie, tys. osób, mln mieszkańców.')


if __name__ == '__main__':
    main()
