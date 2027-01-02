# ViaMontana

ViaMontana is a **pure-Flutter, static-host-ready** multiday hiking planner
between Swiss mountain huts — no runtime backend server required.

During offline preprocessing, ViaMontana loads hut data, builds a swisstopo
hiking trail graph, precomputes feasible daily hiking legs and public-transport
(PT) access walks, simplifies and encodes their geometries into a compact SQLite
database (`data/viamontana.sqlite`), and exports them via
`export_flutter_data.py` into compressed static assets bundled with the Flutter
app (`flutter_app/assets/data/`):

- **`graph.json.gz`** (~312 KB): All 526 huts, 390 PT stops, 14,880 directed
  route edges, 526 access routes, and a geometry→shard index. Loaded once on
  startup for instant map rendering and in-browser routing.
- **`geom_00..23.json.gz`** (22 spatial shards, ~2.73 MB total):
  Precision-5 Google Encoded Polylines partitioned across a 6×4 spatial grid and
  fetched lazily on demand.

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
`T6`, the Flutter app highlights and guards `Alpinwanderweg` routes:

- Both **Build a trip** and **Find itineraries** enable all trail difficulties
  up to **Alpinwanderweg (`T4–T6`)** by default (and on **Reset**); hikers can
  narrow the max difficulty filter to `T1` or `T2–T3` at any time.
- On the map, `Alpinwanderweg (T4–T6)` routes (candidate options, confirmed trip
  legs, and search itineraries) are visually distinct using a Swiss Alpine Blue
  (`#1565C0`) casing with per-option colored dotted stripes, and `T4–T6`
  candidate hut markers display a compact Alpine Blue warning badge.
- Adding an `Alpinwanderweg` leg in **Build a trip** or manually selecting a
  `T4–T6` itinerary in **Find itineraries** opens a safety warning dialog
  explaining the SAC scale and advising hikers to check official hut route
  descriptions. Users can check **Don't show this warning again**, which is
  persisted locally per browser/device via `shared_preferences`
  (`viamontana_alpine_warning_dismissed`).
- All route cards, map hover tooltips, trip details, and itinerary results show
  Swiss trail-color difficulty badges (with an **Unverified** cue when
  `difficulty_status` is `partial` or `unknown`).
- Any trip or itinerary containing an `Alpinwanderweg` leg continues to display
  a compact, non-blocking inline warning banner reminding hikers to check the
  official hut route descriptions, current alpine conditions, and required gear
  before going.

### Fitness Levels & Hiking Time

Baseline hiking times are precomputed per 3D swisstopo trail segment using a
calibrated **Tobler's hiking function** ($v(s) = 4.35 \cdot e^{-3.5|s + 0.05|}\text{ km/h}$,
giving $\approx 3.65\text{ km/h}$ on flat terrain to match official *Schweizer
Wanderwege* / SAC signposts, with local slopes clamped to $\pm 100\%$ to guard against
DEM elevation artifacts).

At runtime, five fitness levels scale **all** walking legs (hut-to-hut stages
and PT arrival/departure access walks) as well as `min_duration_h` /
`max_duration_h` filtering and ranking (`FitnessLevel` levels `1..5`):

| Level | Label | Duration Multiplier | Pace |
| :---: | :--- | :---: | :--- |
| `1` | Leisurely | `1.30×` | `+30% time` (~0.77× speed) |
| `2` | Relaxed | `1.15×` | `+15% time` (~0.87× speed) |
| `3` | **Standard** *(default)* | `1.00×` | Swiss signpost pace |
| `4` | Fit | `0.85×` | `−15% time` (~1.18× speed) |
| `5` | Fast | `0.75×` | `−25% time` (~1.33× speed) |

In the Flutter app, a discrete 5-stop Material Design 3 slider lets hikers adjust
their fitness level in the filter panel:

- Changing the fitness level mid-trip rescales already-added trip legs (arrival,
  hut-to-hut stages, departure) and totals immediately, and refreshes reachable
  next-hut options (or itinerary search results).
- The chosen fitness level is persisted locally via `shared_preferences` and
  preserved when clicking **Reset**.

### Exporting Trips (GPX Archive & PDF Trip Guide)

Both **Build a trip** (any trip with at least one leg) and **Find itineraries**
(for the selected itinerary, alongside expandable **Trip details**) include
one-click client-side export buttons implemented in pure Dart:

- **Download GPX** (`GpxExportService`, `package:archive`): Generates a `.zip`
  archive directly in the browser containing `00_overall_trip.gpx` (ordered,
  deduplicated waypoints with hut altitudes plus one `<trk>` per leg) and one
  numbered GPX 1.1 file per stage (arrival, hut-to-hut hikes, and departure).
  Works completely offline with no external API calls.
- **Download PDF** (`PdfExportService`, `package:pdf` + `package:image`):
  Generates a compact, print-ready A4 trip guide directly in the browser:
  - **Page 1 — Trip Overview**: ViaMontana branding (`assets/images/logo.png`),
    trip title, selected fitness pace, KPI totals strip, conditional Alpine
    `T4–T6` warning banner, full-trip overview map matching your active
    **Swisstopo** or **OSM** layer (stitched raster basemap tiles with crisp PDF
    vector routes, markers, label pills, and scale bar), and a stage-by-stage
    summary table.
  - **Pages 2+ — Stage Details (2 legs per A4 page)**: Stage pill, route title,
    Swiss trail-color difficulty badge, duration (including standard signpost
    pace when customized), distance, ascent/descent, side-by-side leg map and
    **swisstopo elevation profile chart** (with peak elevation labeled), WGS84
    endpoint coordinates/altitudes, and access/alpine notes.
  - Map tiles and elevation profiles are fetched directly from swisstopo /
    OpenStreetMap (all return `Access-Control-Allow-Origin: *`) with in-memory
    caching and fall back gracefully to a built-in vector grid map and altitude
    summary when offline.

On Flutter Web, downloads are triggered via a browser Blob download
(`flutter_app/lib/services/file_downloader_web.dart`), behind a platform
abstraction ready for mobile targets later.

### Localization (EN, DE, FR, IT)

ViaMontana is fully localized in **English (`en`)**, **Swiss German (`de`)**,
**French (`fr`)**, and **Italian (`it`)** using Flutter's `gen-l10n` pipeline
(`flutter_app/l10n.yaml` and `flutter_app/lib/l10n/*.arb`):

- **Automatic detection & persistence**: On first launch, the app matches the
  device or browser locale by language code (e.g., `de_CH` → `de`, `fr_CH` →
  `fr`, `it_CH` → `it`, falling back to `en`). Manual selections in the AppBar
  language switcher (`EN`, `DE`, `FR`, `IT` with native names in the menu) are
  persisted locally via `shared_preferences` (`viamontana_locale`).
- **Official Swiss trail terminology**: DE uses Swiss High German (`ss`
  spelling), FR and IT use official Suisse Rando / Sentieri Svizzeri trail
  category names, and EN keeps the canonical `Wanderweg` / `Bergwanderweg` /
  `Alpinwanderweg` terms.
- **Localized exports**: Both the A4 **PDF Trip Guide** and **GPX** metadata/
  labels follow the active language, while exported archive/PDF filenames stay
  ASCII-slugified and GPX `<sym>` tags remain standard (`Transport` / `Lodging`).

## Architecture

- **Pure-Flutter App** (`flutter_app/`): Primary cross-platform Material Design
  3 app (Web first, static-host ready, with `android/` and `ios/` scaffolding)
  using `flutter_map` (OpenStreetMap and swisstopo + Wanderwege tile layers).
  All routing, itinerary search, GPX ZIP export, and A4 PDF generation run
  client-side in pure Dart via `LocalViaMontanaService` over
  `assets/data/*.json.gz`.
- **Offline Data Pipeline & Asset Exporter** (`find_hiking_routes.py`,
  `fill_hiking_route_database.py`, `research/`, `export_flutter_data.py`):
  Builds the swisstopo NetworkX graph, populates `data/viamontana.sqlite`, and
  exports deterministic `.json.gz` shards + optimized logo into `flutter_app/assets/`.

## Running Locally

No Python server is required to run ViaMontana locally.

### 1. Live Development Mode (Chrome)

```powershell
cd flutter_app
flutter pub get
flutter run -d chrome
```

### 2. Production Static Web Build

Build the release bundle and serve `flutter_app/build/web` with any static file
server:

```powershell
cd flutter_app
flutter build web --release
cd build\web
..\..\.venv\Scripts\python.exe -m http.server 8080
```

Then open `http://localhost:8080` in your browser.

### 3. Static Web Hosting (GitHub Pages)

The repository includes `.github/workflows/deploy_web.yml`, which automatically
runs `flutter analyze --no-fatal-infos`, `flutter test`, and
`flutter build web --release`, and deploys `flutter_app/build/web` to GitHub
Pages on every push to `main` (since the compact `.json.gz` assets are committed
under `flutter_app/assets/data/`, CI builds require no `viamontana.sqlite`).

## Offline Data & Route Database

All precomputed data is stored in a single unified SQLite database:

```text
data/viamontana.sqlite
```

### 1. Full Database Rebuild Script (`rebuild_database.ps1`)

To rebuild the trail graph, hut-to-hut routes, and public-transport access
routes in one command on Windows PowerShell (while inhibiting Windows sleep and
running at `AboveNormal` priority so locking the screen does not throttle the
build):

```powershell
# Clean rebuild into a fresh SQLite file (backs up previous DB to .bak on success):
powershell -ExecutionPolicy Bypass -File .\rebuild_database.ps1 -Clean

# Clean rebuild with custom geometry detail (e.g., 5 m Douglas-Peucker tolerance):
powershell -ExecutionPolicy Bypass -File .\rebuild_database.ps1 -Clean -SimplifyToleranceM 5
```

You can also run each step manually as shown below.

### 2. Precompute Hut-to-Hut Routes

`fill_hiking_route_database.py` uses `find_hiking_routes.py` and the official
swisstopo `swissTLM3D Wanderwege` GeoPackage (automatically downloaded and
cached as a NetworkX graph in `data/swisstopo_wanderwege/`, schema v5) to
populate the `huts`, `routes`, `geometries`, and `metadata` tables in
`data/viamontana.sqlite`. Shortest paths are computed with a compact
`scipy.sparse.csgraph.dijkstra` CSR index for low memory usage and fast
execution.

Default generation command:

```powershell
.\.venv\Scripts\python.exe fill_hiking_route_database.py
```

Default constraints:

- minimum duration: `1.0` hour (at Level 3 Standard pace)
- maximum duration: `18.0` hours (at Level 3 Standard pace)
- nearest-neighbor hut radius: `30` km
- hiking-time model: calibrated Tobler (`--tobler-max-speed-kmh 4.35`)
- geometry simplification: `--simplify-tolerance-m 10.0` (in meters; `0` disables simplification)
- included huts only: `include_in_evaluation == 1` (when `--inclusion-csv` is passed, any enabled hut in the CSV missing from `my_geodataframe.pkl`, such as manually added huts, is automatically appended from its CSV coordinates)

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

### 3. Precompute Public Transport Access Routes

Run the two research scripts in order to compute candidate PT stops (up to
`18.0` hours on the v5 Tobler graph) and export the access legs into
`data/viamontana.sqlite`:

```powershell
.\.venv\Scripts\python.exe -m research.compute_pt_access_candidates
.\.venv\Scripts\python.exe -m research.export_pt_access_routes
```

The exporter reads `research/hut_pt_access_candidates.csv` and the cached trail
graph, and populates `pt_stops`, `access_routes`, and `geometries` in
`data/viamontana.sqlite`.

### 4. Export Static Flutter Assets (`export_flutter_data.py`)

After rebuilding `data/viamontana.sqlite` (or updating `media/logo.png`),
regenerate the deterministic `.json.gz` assets bundled in `flutter_app/assets/`:

```powershell
.\.venv\Scripts\python.exe export_flutter_data.py
```

### 5. Standalone Route Exploration (`find_hiking_routes.py`)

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
flutter gen-l10n
flutter analyze
flutter test
```

## Development Principles

- Keep runtime logic 100% pure Dart (`LocalPlanner`, `GpxExportService`,
  `PdfExportService`) so the app deploys as a static web bundle or native mobile
  app with zero backend server.
- Keep data formats compact, normalized, and reproducible (deterministic
  `mtime=0` gzip shards exported from `data/viamontana.sqlite`).
- Avoid paid APIs during local development and hosting.
