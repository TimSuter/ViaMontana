import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:latlong2/latlong.dart';

const String _userAgent = 'ViaMontana/0.1 (Swiss Alpine Hiking Planner)';
const int _tileSize = 256;
const int _maxTilesPerMap = 25;

String _swisstopoBaseUrl(int z, int x, int y) =>
    'https://wmts.geo.admin.ch/1.0.0/ch.swisstopo.pixelkarte-farbe/'
    'default/current/3857/$z/$x/$y.jpeg';

String _swisstopoTrailsUrl(int z, int x, int y) =>
    'https://wmts.geo.admin.ch/1.0.0/ch.swisstopo.swisstlm3d-wanderwege/'
    'default/current/3857/$z/$x/$y.png';

String _osmTileUrl(int z, int x, int y) =>
    'https://tile.openstreetmap.org/$z/$x/$y.png';

(double, double) _lonLatToWorldPx(double lon, double lat, int zoom) {
  final latClamped = lat.clamp(-85.05112878, 85.05112878);
  final scale = _tileSize * math.pow(2, zoom).toDouble();
  final x = (lon + 180.0) / 360.0 * scale;
  final latRad = latClamped * math.pi / 180.0;
  final y = (1.0 -
          math.log(math.tan(latRad) + 1.0 / math.cos(latRad)) / math.pi) /
      2.0 *
      scale;
  return (x, y);
}

class MapBasemapResult {
  const MapBasemapResult({
    required this.jpegBytes,
    required this.widthPx,
    required this.heightPx,
    required this.zoom,
    required this.originX,
    required this.originY,
    required this.metersPerPx,
    required this.attribution,
    required this.isOfflineFallback,
  });

  final Uint8List? jpegBytes;
  final int widthPx;
  final int heightPx;
  final int zoom;
  final double originX;
  final double originY;
  final double metersPerPx;
  final String attribution;
  final bool isOfflineFallback;

  /// Projects a WGS84 [point] into pixel coordinates `(pxX, pxY)` with top-left
  /// origin inside `(0..widthPx, 0..heightPx)`.
  (double, double) projectTopLeft(LatLng point) {
    final (wx, wy) = _lonLatToWorldPx(point.longitude, point.latitude, zoom);
    return (wx - originX, wy - originY);
  }
}

/// Fetches and composites Swisstopo or OSM map tiles into a cropped JPEG
/// basemap for PDF rendering, leaving vector overlays to the PDF engine.
class PdfMapBasemapService {
  PdfMapBasemapService({
    http.Client? client,
    this.tileTimeout = const Duration(seconds: 6),
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;
  final Duration tileTimeout;

  final Map<String, Uint8List?> _tileCache = {};
  static const int _maxCachedTiles = 512;

  Future<Uint8List?> _fetchTileBytes(String url) async {
    if (_tileCache.containsKey(url)) return _tileCache[url];
    Uint8List? bytes;
    try {
      final headers = <String, String>{
        if (!kIsWeb) 'User-Agent': _userAgent,
      };
      final response = await _client
          .get(Uri.parse(url), headers: headers)
          .timeout(tileTimeout);
      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        bytes = response.bodyBytes;
      }
    } catch (_) {
      bytes = null;
    }
    if (_tileCache.length >= _maxCachedTiles) {
      _tileCache.clear();
    }
    _tileCache[url] = bytes;
    return bytes;
  }

  Future<img.Image?> _loadTileImage(
    String mapSource,
    int z,
    int x,
    int y,
  ) async {
    final n = 1 << z;
    if (y < 0 || y >= n) return null;
    final xWrapped = ((x % n) + n) % n;

    if (mapSource == 'swisstopo') {
      final baseBytes = await _fetchTileBytes(_swisstopoBaseUrl(z, xWrapped, y));
      if (baseBytes == null) return null;
      img.Image? baseImg;
      try {
        baseImg = img.decodeImage(baseBytes);
      } catch (_) {
        return null;
      }
      if (baseImg == null) return null;

      final trailsBytes =
          await _fetchTileBytes(_swisstopoTrailsUrl(z, xWrapped, y));
      if (trailsBytes != null) {
        try {
          final trailsImg = img.decodePng(trailsBytes);
          if (trailsImg != null &&
              trailsImg.width == baseImg.width &&
              trailsImg.height == baseImg.height) {
            baseImg = img.compositeImage(baseImg, trailsImg);
          }
        } catch (_) {
          // Proceed with base tile if trail overlay fails.
        }
      }
      return baseImg;
    }

    final osmBytes = await _fetchTileBytes(_osmTileUrl(z, xWrapped, y));
    if (osmBytes == null) return null;
    try {
      return img.decodeImage(osmBytes);
    } catch (_) {
      return null;
    }
  }

  (double, double, double, double) _computeBounds(List<LatLng> points) {
    var minLon = points.first.longitude;
    var maxLon = points.first.longitude;
    var minLat = points.first.latitude;
    var maxLat = points.first.latitude;
    for (final p in points) {
      if (p.longitude < minLon) minLon = p.longitude;
      if (p.longitude > maxLon) maxLon = p.longitude;
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
    }
    final lonSpan = math.max(maxLon - minLon, 0.008);
    final latSpan = math.max(maxLat - minLat, 0.006);
    final padLon = lonSpan * 0.16;
    final padLat = latSpan * 0.18;
    return (minLon - padLon, minLat - padLat, maxLon + padLon, maxLat + padLat);
  }

  int _chooseZoom(
    double minLon,
    double minLat,
    double maxLon,
    double maxLat,
    int widthPx,
    int heightPx,
    int minZoom,
    int maxZoom,
  ) {
    var chosen = minZoom;
    for (var z = maxZoom; z >= minZoom; z--) {
      final (x0, y1) = _lonLatToWorldPx(minLon, minLat, z);
      final (x1, y0) = _lonLatToWorldPx(maxLon, maxLat, z);
      final spanX = math.max(x1 - x0, 1.0);
      final spanY = math.max(y1 - y0, 1.0);
      if (spanX <= widthPx * 0.92 && spanY <= heightPx * 0.92) {
        final cx = (x0 + x1) / 2.0;
        final cy = (y0 + y1) / 2.0;
        final tx0 = ((cx - widthPx / 2.0) / _tileSize).floor();
        final tx1 = ((cx + widthPx / 2.0) / _tileSize).floor();
        final ty0 = ((cy - heightPx / 2.0) / _tileSize).floor();
        final ty1 = ((cy + heightPx / 2.0) / _tileSize).floor();
        final tileCount = (tx1 - tx0 + 1) * (ty1 - ty0 + 1);
        if (tileCount <= _maxTilesPerMap) {
          chosen = z;
          break;
        }
      }
    }
    return chosen;
  }

  Future<MapBasemapResult> composeBasemap({
    required List<LatLng> points,
    required String mapSource,
    required int widthPx,
    required int heightPx,
    required int minZoom,
    required int maxZoom,
  }) async {
    final (minLon, minLat, maxLon, maxLat) = _computeBounds(points);
    final zoom = _chooseZoom(
      minLon,
      minLat,
      maxLon,
      maxLat,
      widthPx,
      heightPx,
      minZoom,
      maxZoom,
    );
    final (x0, y1) = _lonLatToWorldPx(minLon, minLat, zoom);
    final (x1, y0) = _lonLatToWorldPx(maxLon, maxLat, zoom);
    final centerX = (x0 + x1) / 2.0;
    final centerY = (y0 + y1) / 2.0;
    final originX = centerX - widthPx / 2.0;
    final originY = centerY - heightPx / 2.0;

    final tx0 = (originX / _tileSize).floor();
    final tx1 = ((originX + widthPx - 1) / _tileSize).floor();
    final ty0 = (originY / _tileSize).floor();
    final ty1 = ((originY + heightPx - 1) / _tileSize).floor();

    final coordsGrid = <(int, int)>[
      for (var tx = tx0; tx <= tx1; tx++)
        for (var ty = ty0; ty <= ty1; ty++) (tx, ty),
    ];

    final canvas = img.Image(width: widthPx, height: heightPx);
    img.fill(canvas, color: img.ColorRgb8(242, 245, 242));

    var fetched = 0;
    const batchSize = 6;
    for (var i = 0; i < coordsGrid.length; i += batchSize) {
      final batch = coordsGrid.sublist(
        i,
        math.min(i + batchSize, coordsGrid.length),
      );
      final tiles = await Future.wait(
        batch.map((c) => _loadTileImage(mapSource, zoom, c.$1, c.$2)),
      );
      for (var j = 0; j < batch.length; j++) {
        final tile = tiles[j];
        if (tile == null) continue;
        final (tx, ty) = batch[j];
        final px = (tx * _tileSize - originX).round();
        final py = (ty * _tileSize - originY).round();
        img.compositeImage(canvas, tile, dstX: px, dstY: py);
        fetched++;
      }
    }

    final centerLat = (minLat + maxLat) / 2.0;
    final metersPerPx = 156543.03392 *
        math.cos(centerLat * math.pi / 180.0) /
        math.pow(2, zoom).toDouble();

    final minNeeded = math.max(1, coordsGrid.length ~/ 2);
    if (fetched < minNeeded) {
      return MapBasemapResult(
        jpegBytes: null,
        widthPx: widthPx,
        heightPx: heightPx,
        zoom: zoom,
        originX: originX,
        originY: originY,
        metersPerPx: metersPerPx,
        attribution: 'Vector route map (offline)',
        isOfflineFallback: true,
      );
    }

    final jpeg = Uint8List.fromList(img.encodeJpg(canvas, quality: 86));
    return MapBasemapResult(
      jpegBytes: jpeg,
      widthPx: widthPx,
      heightPx: heightPx,
      zoom: zoom,
      originX: originX,
      originY: originY,
      metersPerPx: metersPerPx,
      attribution:
          mapSource == 'swisstopo' ? '© swisstopo' : '© OpenStreetMap contributors',
      isOfflineFallback: false,
    );
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
