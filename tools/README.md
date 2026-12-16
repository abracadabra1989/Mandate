# Narzędzia do budowy danych

Wymagają Pythona 3 i `pip install "shapely>=2.1"`.

- `build_map.py <katalog z geojson> ../data/world_map.json` – mapa świata z Natural Earth
  (pliki: `ne_10m_admin_0_countries_pol`, `ne_10m_admin_1_states_provinces`, `ne_10m_populated_places_simple`
  z https://github.com/nvkelso/natural-earth-vector, katalog `geojson`).
- `poland_data.py ../data/countries/POL/economy.json` – stan Polski na 1 stycznia 2020 (makro, województwa, sektory).
- `germany_data.py ../data/countries/DEU/economy.json` – stan Niemiec na 1 stycznia 2020 (makro, kraje związkowe, sektory).
