"""Buduje data/world_map.json: mapę świata (kraje) z Polską podzieloną na 16 województw.

Źródło: Natural Earth 10m (domena publiczna), wersja granic z punktu widzenia Polski
(ne_10m_admin_0_countries_pol), województwa z ne_10m_admin_1_states_provinces,
miasta z ne_10m_populated_places_simple.
Pliki: https://github.com/nvkelso/natural-earth-vector (katalog geojson).

Użycie:
  python build_map.py <katalog z geojson> ../data/world_map.json
Wymaga: pip install "shapely>=2.1"

Odwzorowanie: Millera (jak na wielu mapach świata), x rośnie na wschód, y na południe.
Prowincja to jednostka mapy. Kraje grywalne (DETAIL) mają prawdziwe prowincje
(Polska: województwa, Niemcy: kraje związkowe); reszta świata ma jedną prowincję na kraj.
"""
import json
import math
import os
import sys

import shapely
from shapely.geometry import shape, box, Polygon, MultiPolygon
from shapely.strtree import STRtree

S = 20.0                      # pikseli na stopień długości
R = S * 180.0 / math.pi
LAT_MIN, LAT_MAX = -57.0, 84.0
TOL = 0.02                    # uproszczenie granic w stopniach
MIN_PART = 0.03               # mniejsze wyspy pomijamy (stopnie kwadratowe)
DETAIL = ['POL', 'DEU']       # kraje grywalne: prowincje z admin-1

PROVINCE_IDS = {
    'PL-DS': 'dol', 'PL-KP': 'kuj', 'PL-LU': 'lbl', 'PL-LB': 'lbu', 'PL-LD': 'ldz', 'PL-MA': 'mal',
    'PL-MZ': 'maz', 'PL-OP': 'opo', 'PL-PK': 'pkr', 'PL-PD': 'pdl', 'PL-PM': 'pom', 'PL-SL': 'sla',
    'PL-SK': 'swi', 'PL-WN': 'war', 'PL-WP': 'wlk', 'PL-ZP': 'zach',
    'DE-BW': 'de_bw', 'DE-BY': 'de_by', 'DE-BE': 'de_be', 'DE-BB': 'de_bb', 'DE-HB': 'de_hb', 'DE-HH': 'de_hh',
    'DE-HE': 'de_he', 'DE-MV': 'de_mv', 'DE-NI': 'de_ni', 'DE-NW': 'de_nw', 'DE-RP': 'de_rp', 'DE-SL': 'de_sl',
    'DE-SN': 'de_sn', 'DE-ST': 'de_st', 'DE-SH': 'de_sh', 'DE-TH': 'de_th',
}
# Miasta pokazywane w krajach grywalnych: od tej liczby mieszkańców.
CITY_MIN = {'POL': 100000, 'DEU': 400000}
# Polskie nazwy stolic i miast (Natural Earth ma nazwy angielskie lub lokalne).
CITY_PL = {
    'Warsaw': 'Warszawa', 'Krakow': 'Kraków', 'Prague': 'Praga', 'Vienna': 'Wiedeń', 'Vilnius': 'Wilno',
    'Minsk': 'Mińsk', 'Kyiv': 'Kijów', 'Kiev': 'Kijów', 'Moscow': 'Moskwa', 'Riga': 'Ryga', 'Tallinn': 'Tallin',
    'Budapest': 'Budapeszt', 'Bucharest': 'Bukareszt', 'Rome': 'Rzym', 'Paris': 'Paryż', 'London': 'Londyn',
    'Brussels': 'Bruksela', 'Lisbon': 'Lizbona', 'Athens': 'Ateny', 'Copenhagen': 'Kopenhaga',
    'København': 'Kopenhaga', 'Stockholm': 'Sztokholm', 'Helsinki': 'Helsinki', 'Oslo': 'Oslo',
    'Belgrade': 'Belgrad', 'Bern': 'Berno', 'Chisinau': 'Kiszyniów', 'Chişinău': 'Kiszyniów', 'Dublin': 'Dublin',
    'Luxembourg': 'Luksemburg', 'Ljubljana': 'Lublana', 'Zagreb': 'Zagrzeb', 'Sarajevo': 'Sarajewo',
    'Skopje': 'Skopje', 'Tirana': 'Tirana', 'Podgorica': 'Podgorica', 'Sofia': 'Sofia', 'Valletta': 'La Valletta',
    'Reykjavík': 'Reykjavik', 'Beijing': 'Pekin', 'Tokyo': 'Tokio', 'Washington, D.C.': 'Waszyngton',
    'New Delhi': 'Nowe Delhi', 'Ankara': 'Ankara', 'Cairo': 'Kair', 'Tehran': 'Teheran', 'Baghdad': 'Bagdad',
    'Riyadh': 'Rijad', 'Damascus': 'Damaszek', 'Jerusalem': 'Jerozolima', 'Tbilisi': 'Tbilisi', 'Yerevan': 'Erywań',
    'Baku': 'Baku', 'Mexico City': 'Meksyk', 'Pretoria': 'Pretoria', 'Seoul': 'Seul', 'Pyongyang': 'Pjongjang',
    'Hanoi': 'Hanoi', 'Bangkok': 'Bangkok', 'Canberra': 'Canberra', 'Ottawa': 'Ottawa', 'Brasília': 'Brasília',
    'Buenos Aires': 'Buenos Aires', 'Amsterdam': 'Amsterdam', 'Madrid': 'Madryt', 'Berlin': 'Berlin',
    'Bratislava': 'Bratysława', 'Kabul': 'Kabul', 'Islamabad': 'Islamabad', 'Algiers': 'Algier', 'Tunis': 'Tunis',
    'Tripoli': 'Trypolis', 'Rabat': 'Rabat', 'Astana': 'Astana', 'Nur-Sultan': 'Astana', 'Tashkent': 'Taszkent',
    'Munich': 'Monachium', 'München': 'Monachium', 'Cologne': 'Kolonia', 'Köln': 'Kolonia',
    'Frankfurt': 'Frankfurt nad Menem', 'Frankfurt am Main': 'Frankfurt nad Menem', 'Hanover': 'Hanower',
    'Hannover': 'Hanower', 'Nuremberg': 'Norymberga', 'Nürnberg': 'Norymberga', 'Leipzig': 'Lipsk',
    'Dresden': 'Drezno', 'Bremen': 'Brema',
    'Warszawa': 'Warszawa', 'Lodz': 'Łódź', 'Wroclaw': 'Wrocław', 'Poznan': 'Poznań', 'Gdansk': 'Gdańsk',
}
# Miejsca napisów województw (dł., szer.), dobrane ręcznie, żeby nie wchodziły na miasta.
LABEL_POS = {
    'dol': (16.4, 51.05), 'kuj': (18.5, 53.1), 'lbl': (22.9, 51.2), 'lbu': (15.3, 52.15), 'ldz': (19.4, 51.5),
    'mal': (20.3, 49.85), 'maz': (21.2, 52.8), 'opo': (17.85, 50.65), 'pkr': (22.2, 49.95), 'pdl': (22.9, 53.35),
    'pom': (17.9, 54.15), 'sla': (19.0, 50.55), 'swi': (20.75, 50.75), 'war': (20.8, 53.85), 'wlk': (17.3, 52.25),
    'zach': (15.3, 53.5),
    'de_bb': (13.4, 52.0), 'de_be': (13.4, 52.52), 'de_hb': (8.8, 53.08), 'de_hh': (10.0, 53.55),
}


def miller_y(lat):
    lat = max(min(lat, 89.0), -89.0)
    return 1.25 * math.log(math.tan(math.pi / 4 + 0.4 * math.radians(lat)))


Y_TOP = miller_y(LAT_MAX)


def proj(lon, lat):
    return ((lon + 180.0) * S, (Y_TOP - miller_y(lat)) * R)


def polys_of(g):
    if g is None or g.is_empty:
        return []
    if g.geom_type == 'Polygon':
        return [g]
    return [p for p in getattr(g, 'geoms', []) if p.geom_type == 'Polygon' or p.geom_type == 'MultiPolygon']


def flat_polys(g):
    out = []
    for p in polys_of(g):
        if p.geom_type == 'MultiPolygon':
            out += flat_polys(p)
        else:
            out.append(p)
    return out


def ring_arrays(g, keep_largest=True):
    ps = flat_polys(g)
    if not ps:
        return []
    largest = max(ps, key=lambda p: p.area)
    out = []
    for p in ps:
        if p.area < MIN_PART and not (keep_largest and p is largest):
            continue
        coords = list(shapely.orient_polygons(Polygon(p.exterior)).exterior.coords)[:-1]
        pts = []
        for x, y in coords:
            px, py = proj(x, y)
            pts += [round(px, 1), round(py, 1)]
        if len(pts) >= 6:
            out.append(pts)
    return out


def line_arrays(g):
    out = []
    if g is None or g.is_empty:
        return out
    g = shapely.line_merge(g) if g.geom_type in ('MultiLineString', 'GeometryCollection') else g
    parts = [g] if g.geom_type == 'LineString' else [x for x in getattr(g, 'geoms', []) if x.geom_type == 'LineString']
    for ln in parts:
        if ln.length < 0.01:
            continue
        pts = []
        for x, y in ln.coords:
            px, py = proj(x, y)
            pts += [round(px, 1), round(py, 1)]
        out.append(pts)
    return out


def main():
    src, out_path = sys.argv[1], sys.argv[2]
    clip = box(-180, LAT_MIN, 180, LAT_MAX)
    countries = json.load(open(os.path.join(src, 'ne_10m_admin_0_countries_pol.geojson')))['features']
    admin1 = json.load(open(os.path.join(src, 'ne_10m_admin_1_states_provinces.geojson')))['features']
    places = json.load(open(os.path.join(src, 'ne_10m_populated_places_simple.geojson')))['features']

    units = []   # (province_id, country_id, name, geometry)
    cinfo = {}
    for f in countries:
        p = f['properties']
        cid = p['ADM0_A3']
        if p['CONTINENT'] == 'Antarctica':
            continue
        g = shape(f['geometry']).buffer(0).intersection(clip)
        if g.is_empty:
            continue
        cinfo[cid] = {
            'id': cid, 'name': p.get('NAME_PL') or p['NAME'], 'name_en': p['NAME'],
            'color': int(p['MAPCOLOR9']), 'label': list(proj(p['LABEL_X'], p['LABEL_Y'])),
            'label_min': float(p['MIN_LABEL']), 'continent': p['CONTINENT'], 'pop': int(p['POP_EST'] or 0),
            'iso2': p['ISO_A2_EH'],
        }
        if cid in DETAIL:
            continue
        units.append((cid, cid, cinfo[cid]['name'], g))
    for f in admin1:
        p = f['properties']
        if p['adm0_a3'] not in DETAIL:
            continue
        pid = PROVINCE_IDS.get(p['iso_3166_2'], p['iso_3166_2'])
        name = (p.get('name_pl') or p['name']).replace('województwo ', '')
        if p['adm0_a3'] == 'POL':
            name = name.lower()
        units.append((pid, p['adm0_a3'], name, shape(f['geometry']).buffer(0)))

    geoms = [u[3] for u in units]
    simp = shapely.coverage_simplify(geoms, TOL, simplify_boundary=True)
    simp = [shapely.make_valid(g) for g in simp]

    tree = STRtree(simp)
    provinces = []
    country_lines, province_lines, coast_lines = [], [], []
    for i, (pid, cid, name, _) in enumerate(units):
        g = simp[i]
        rings = ring_arrays(g)
        if not rings:
            continue
        c = g.representative_point() if cid in DETAIL else None
        prov = {'id': pid, 'country': cid, 'name': name, 'polys': rings}
        if c is not None:
            lon, lat = LABEL_POS.get(pid, (c.x, c.y))
            prov['center'] = [round(v, 1) for v in proj(lon, lat)]
        provinces.append(prov)
        shared = []
        for j in tree.query(g):
            if j == i:
                continue
            inter = g.boundary.intersection(simp[j].boundary)
            if inter.is_empty or inter.length == 0:
                continue
            shared.append(inter)
            if j > i:
                if units[j][1] == cid:
                    province_lines += line_arrays(inter)
                else:
                    country_lines += line_arrays(inter)
        coast = g.boundary
        if shared:
            coast = coast.difference(shapely.unary_union(shared).buffer(1e-7))
        for ln in line_arrays(coast):
            if len(ln) >= 4:
                coast_lines.append(ln)

    cities = []
    for f in places:
        p = f['properties']
        if p['adm0_a3'] in CITY_MIN and p['pop_max'] >= CITY_MIN[p['adm0_a3']] or p['adm0cap'] == 1 and p['adm0_a3'] in cinfo:
            name = CITY_PL.get(p['name'], p['name'])
            cities.append({'name': name, 'country': p['adm0_a3'], 'capital': p['adm0cap'] == 1,
                           'pop': int(p['pop_max']), 'pos': [round(v, 1) for v in proj(p['longitude'], p['latitude'])]})

    w, h = proj(180, LAT_MIN)
    out = {
        'source': 'Natural Earth 10m (public domain), POL point of view',
        'projection': {'type': 'miller', 'px_per_deg': S, 'lat_min': LAT_MIN, 'lat_max': LAT_MAX},
        'size': [round(w, 1), round(h, 1)],
        'countries': sorted(cinfo.values(), key=lambda c: c['id']),
        'provinces': provinces,
        'lines': {'country': country_lines, 'province': province_lines, 'coast': coast_lines},
        'cities': cities,
    }
    json.dump(out, open(out_path, 'w'), ensure_ascii=False, separators=(',', ':'))
    npts = sum(len(r) for p in provinces for r in p['polys']) // 2
    print('prowincje', len(provinces), 'punkty', npts, 'linie', len(country_lines), len(province_lines), len(coast_lines),
          'miasta', len(cities), 'KB', os.path.getsize(out_path) // 1024)


if __name__ == '__main__':
    main()
