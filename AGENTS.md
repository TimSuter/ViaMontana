# ViaMontana — Repo Map

Hut-to-hut Swiss Alps hiking planner: pure-Flutter Material Design 3 app (`flutter_app/`) running completely client-side over pre-exported static route assets (with an offline Python data pipeline and legacy FastAPI reference oracle at `/`).

## Folders
- `/` — Python backend, DB builders, data scripts, and `pyproject.toml`.
- `data/` — Runtime SQLite DB (`viamontana.sqlite`) and cached swisstopo trail network (`swisstopo_wanderwege/`).
- `research/` — Offline public-transport (GTFS) access-route scripts and generated `hut_pt_access_candidates.csv`.
- `flutter_app/` — Pure-Flutter Material Design 3 app (Web first, static-host ready, with `android/` and `ios/` scaffolding) using `flutter_map`.
  - `assets/data/` — Compact `graph.json.gz` + 22 spatially sharded `geom_XX.json.gz` polyline bundles exported from `data/viamontana.sqlite` via `export_flutter_data.py`.
  - `lib/models/models.dart` — Typed DTOs, WKT fallback parser, and JS-safe polyline encoder/decoder.
  - `lib/services/viamontana_service.dart` & `local_viamontana_service.dart` — Pure-Dart service interface & default local implementation (`local_route_repository.dart`, `local_planner.dart`, `gpx_export_service.dart`, `pdf_export_service.dart`, `pdf_map_basemap_service.dart`, `elevation_profile_service.dart`).
  - `lib/services/api_client.dart` — Legacy REST client implementing `ViaMontanaService` (no longer used at runtime).
  - `lib/theme/app_theme.dart` — Alpine M3 `ColorScheme.fromSeed` (`#2E5A44`), Light & Dark themes.
  - `lib/widgets/hut_marker_widget.dart` — `HutMarkerWidget` (`Icons.cabin_rounded`) and `PtStopMarkerWidget`.
  - `lib/screens/home_screen.dart` — Adaptive map-first UI, trip builder, PT arrival/departure flow, search, and client-side GPX/PDF export.
- `tests/` — Python `pytest` suite (`test_access_api.py`, `test_geometry_codec.py`, `test_transport_planner.py`, `test_trip_builder.py`).
- `media/` — Static assets (e.g., `logo.png`), mounted at `/media`.

## Non-Obvious Files
- `db_schema.py` — Normalized SQLite schema, integer enum codes, and `DEFAULT_DATABASE_PATH` (`data/viamontana.sqlite`).
- `geometry_codec.py` — Google Encoded Polyline (precision 5) codec; runtime helpers use stdlib only.
- `planner.py` — Pure-Python read-only query, routing, and Pydantic models (`RouteLeg`, `NextHut`, `HutMarker`, `Itinerary`).
- `export_flutter_data.py` — Exports `data/viamontana.sqlite` and `media/logo.png` into deterministic `.json.gz` shards (`flutter_app/assets/data/`) and optimized `flutter_app/assets/images/logo.png`. Run after rebuilding the SQLite database.
- `app.py` — Legacy FastAPI server (kept as reference oracle; not required at runtime by Flutter).
- `fill_hiking_route_database.py` — Precomputes hut-to-hut routes into SQLite; pass `--inclusion-csv hut_inclusion.csv` to filter directly from the CSV instead of the pickled column.
- `my_geodataframe.pkl` & `hut_inclusion.csv` — Base OSM huts pickle (from `load_hut_data.py`) and manual inclusion review CSV; `update_hut_inclusion.py` syncs only existing `hut_index` rows (cannot append new manual IDs like `10000` for Berghaus Bargis).
- `research/compute_pt_access_candidates.py` → `research/export_pt_access_routes.py` — Must run in this order; the export script reads `research/hut_pt_access_candidates.csv`.

## Conventions & Commands
- **Python**: Always use the local `.venv` (e.g., `.venv\Scripts\uvicorn app:app --reload`, `.venv\Scripts\pytest.exe`).
- **Flutter**: Run from `flutter_app/` (`flutter analyze`, `flutter test`, `flutter run -d chrome`, `flutter build web`).
- **Coordinates**: Python `geometry_codec.py` uses `(lon, lat)` tuples; `planner.py` `start_point`/`end_point` and Flutter `LatLng` use `(lat, lon)`.
- **Dart2JS polyline decoding**: Never use bitwise `~` on negative polyline deltas in Dart (`~x` is unsigned 32-bit in Dart2JS); keep pure arithmetic (`result.isOdd ? -(result ~/ 2) - 1 : result ~/ 2`) in `flutter_app/lib/models/models.dart`.
- **Map performance**: Keep non-highlighted `HutMarkerWidget`s free of `BoxShadow` and `Tooltip` overhead (500+ huts).
