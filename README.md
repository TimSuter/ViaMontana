# ViaMontana

ViaMontana is a local-first multiday hiking planner between Swiss mountain huts.

It uses precomputed hut-to-hut and public-transport (PT) access routes stored in
a compact, normalized SQLite database (`data/viamontana.sqlite`). During offline
preprocessing, ViaMontana loads hut data, builds a swisstopo hiking trail graph,
precomputes feasible daily hiking legs and PT access walks, simplifies and
encodes their geometries, and writes everything to SQLite.

The live app never loads the full trail graph during user requests — it queries
only `data/viamontana.sqlite`.

## Features

Users can plan trips in two modes:

- **Build a trip** (default): Interactive day-by-day map planner. Pick a starting
  hut to automatically attach its public-transport arrival walk, explore reachable
  next huts within your time, elevation-change, and trail-difficulty limits, and
  revisit previously visited huts if desired. When fewer than three routes match
  the time/elevation limits, up to three nearest alternatives are shown as dashed
  suggestions. Click **Finish via public transport** to append the return walk to
  the nearest PT stop.
- **Find itineraries**: Multi-day itinerary search (`2–10` days, where **days
  includes arrival and departure**). Day 1 is the walk from public transport to
  the starting hut, and the final day is the walk from the last hut back to
  public transport (minimum 2 days = 1 overnight stay; 3 days = 2 overnight stays
  and 1 hut-to-hut leg). Time and elevation-change limits apply to hut-to-hut
  legs, while the max trail-difficulty filter applies to hut-to-hut legs **and**
  arrival/departure access legs.

### Trail Difficulty & Alpinwanderweg Safety

Routes carry the hardest swisstopo trail category found along the path, mapped
to the Swiss SAC hiking scale:

- **Wanderweg (`T1`)** — yellow
- **Bergwanderweg (`T2–T3`)** — red-white-red
- **Alpinwanderweg (`T4–T6`)** — blue-white-blue

Because swisstopo data groups `T4–T6` together and cannot distinguish `T4` from
`T6`, the Flutter app includes a safety mechanism:

- Both **Build a trip** and **Find itineraries** default to a maximum difficulty
  of **Bergwanderweg (`T2–T3`)** on every fresh launch, hiding `Alpinwanderweg`
  routes until explicitly enabled.
- Selecting **Alpinwanderweg (`T4–T6`)** for the first time requires confirming
  a safety disclaimer dialog explaining the SAC scale and advising users to
  verify official hut route descriptions. Acknowledgment is persisted locally
  via `shared_preferences`, so experienced hikers can switch to `T4–T6` in one
  click on future visits without repeat popups.
- All route cards, map hover tooltips, trip details, and itinerary results show
  Swiss trail-color difficulty badges (with an **Unverified** cue when
  `difficulty_status` is `partial` or `unknown`).
- Any trip or itinerary containing an `Alpinwanderweg` leg displays a compact,
  non-blocking inline warning reminding hikers to check the official hut route
  descriptions, current alpine conditions, and required gear before going.

## Architecture

- **Backend** (`app.py`, `planner.py`, `db_schema.py`, `geometry_codec.py`):
  Pure-Python query/routing logic wrapped in a FastAPI server reading
  `data/viamontana.sqlite` in read-only mode, with localhost CORS enabled for
  Flutter Web development.
- **Flutter Frontend** (`flutter_app/`): Primary cross-platform Material Design 3
  app (Web first, with `android/` and `ios/` scaffolding) using `flutter_map`
  (OpenStreetMap and swisstopo + Wanderwege tile layers).
- **Legacy Web Prototype** (`web/`): Earlier vanilla HTML/CSS/JS + Leaflet UI,
  still served by FastAPI at `/` and `/static` until Flutter reaches full parity.
- **Offline Data Pipeline** (`find_hiking_routes.py`,
  `fill_hiking_route_database.py`, `research/`): Builds the swisstopo NetworkX
  graph and populates `data/viamontana.sqlite`.

## Running Locally

### 1. Backend API (FastAPI)

Install the API extras in the local `.venv` if not already installed:

```powershell
.\.venv\Scripts\python.exe -m pip install -e ".[api]"
```

Start the FastAPI server:

```powershell
.\.venv\Scripts\uvicorn.exe app:app --reload
```

The API runs at `http://127.0.0.1:8000` (and serves the legacy `web/` UI at `/`).

If port `8000` is occupied by a stale Python process on Windows (`WinError 10013`),
stop it or run on another port:

```powershell
Get-Process python
Stop-Process -Id <PROCESS_ID>
# or use another port:
.\.venv\Scripts\uvicorn.exe app:app --reload --host 127.0.0.1 --port 8080
```

### 2. Flutter App (`flutter_app/`)

Run the Material Design 3 Flutter app in Chrome from `flutter_app/`:

```powershell
cd flutter_app
flutter pub get
flutter run -d chrome
```

To point the Flutter app at a custom API URL:

```powershell
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8080
```

To build a production Web bundle:

```powershell
flutter build web
```

## Offline Data & Route Database

All precomputed data is stored in a single unified SQLite database:

```text
data/viamontana.sqlite
```

### 1. Precompute Hut-to-Hut Routes

`fill_hiking_route_database.py` uses `find_hiking_routes.py` and the official
swisstopo `swissTLM3D Wanderwege` GeoPackage (automatically downloaded and
cached as a NetworkX graph in `data/swisstopo_wanderwege/`) to populate the
`huts`, `routes`, `geometries`, and `metadata` tables in `data/viamontana.sqlite`.

Default generation command:

```powershell
.\.venv\Scripts\python.exe fill_hiking_route_database.py
```

Default constraints:

- minimum duration: `2` hours
- maximum duration: `14` hours
- nearest-neighbor hut radius: `30` km
- included huts only: `include_in_evaluation == 1`

Useful options:

```powershell
# Filter huts directly from the manual review CSV:
.\.venv\Scripts\python.exe fill_hiking_route_database.py --inclusion-csv .\hut_inclusion.csv

# Force a rebuild of the cached NetworkX trail graph:
.\.venv\Scripts\python.exe fill_hiking_route_database.py --rebuild-graph
```

By default, the script clears and refills `routes` so stale rows do not remain
(pass `--append` to keep existing rows). Geometries are simplified with
Douglas-Peucker, encoded as precision-5 Google Polylines, and deduplicated
between `A -> B` and `B -> A` via `is_reversed`.

### 2. Precompute Public Transport Access Routes

Run the two research scripts in order to compute candidate PT stops and export
the access legs into `data/viamontana.sqlite`:

```powershell
.\.venv\Scripts\python.exe -m research.compute_pt_access_candidates
.\.venv\Scripts\python.exe -m research.export_pt_access_routes
```

The exporter reads `research/hut_pt_access_candidates.csv` and the cached trail
graph, and populates `pt_stops`, `access_routes`, and `geometries` in
`data/viamontana.sqlite`.

### 3. Standalone Route Exploration (`find_hiking_routes.py`)

You can also run `find_hiking_routes.py` directly for ad-hoc CSV/Folium map
exports:

```powershell
.\.venv\Scripts\python.exe find_hiking_routes.py
.\.venv\Scripts\python.exe find_hiking_routes.py --all-huts --skip-map
.\.venv\Scripts\python.exe find_hiking_routes.py --days 3 --min-hours 5 --max-hours 8 --neighbor-radius-km 20
```

### Database Schema (`db_schema.py`, schema v2)

`data/viamontana.sqlite` uses a normalized schema:

- **`huts`** (`id`, `source_id`, `name`, `lat`, `lon`, `altitude_m`)
- **`pt_stops`** (`id`, `name`, `lat`, `lon`)
- **`geometries`** (`id`, `encoding` = `'polyline5'`, `data` BLOB)
- **`routes`** (`start_hut_id`, `end_hut_id`, `duration_h`, `distance_km`,
  `ascent_m`, `descent_m`, `elevation_change_m`, `max_category`,
  `difficulty_status`, `geometry_id`, `is_reversed`)
- **`access_routes`** (`hut_id`, `pt_stop_id`, `status`, `arrival_duration_h`,
  `departure_duration_h`, `distance_km`, `ascent_m`, `descent_m`,
  `max_category`, `difficulty_status`, `hut_snap_m`, `pt_stop_snap_m`,
  `geometry_id`)
- **`metadata`** (`key`, `value`)

Integer enum codes:

- `max_category`: `0 = unknown`, `1 = Wanderweg`, `2 = Bergwanderweg`, `3 = Alpinwanderweg`
- `difficulty_status`: `0 = unknown`, `1 = partial`, `2 = mapped`
- `access_routes.status`: `0 = no_route`, `1 = candidate_computed`, `2 = no_mapped_walking_segment`, `3 = no_connected_route`

Example query for routes from a given hut:

```sql
SELECT
    he.name AS destination_hut,
    r.duration_h,
    r.distance_km,
    r.ascent_m,
    r.descent_m,
    r.elevation_change_m,
    r.max_category,
    r.difficulty_status
FROM routes r
JOIN huts hs ON hs.id = r.start_hut_id
JOIN huts he ON he.id = r.end_hut_id
WHERE hs.name = ?
  AND r.duration_h BETWEEN ? AND ?
  AND r.elevation_change_m BETWEEN ? AND ?
  AND r.max_category <= ?
ORDER BY r.duration_h, he.name;
```

## Testing

Backend tests (from repo root):

```powershell
.\.venv\Scripts\pytest.exe
```

Flutter static analysis and unit/widget tests (from `flutter_app/`):

```powershell
cd flutter_app
flutter analyze
flutter test
```

## Development Principles

- Keep business logic pure Python (`planner.py` is testable without a web server).
- Keep data formats compact, normalized, and reproducible.
- Avoid paid APIs during local development.
