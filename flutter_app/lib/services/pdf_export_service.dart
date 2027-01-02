import 'dart:math' as math;
import 'dart:ui' show Locale;

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../l10n/app_localizations.dart';
import '../l10n/l10n_extensions.dart';
import '../models/models.dart';
import 'elevation_profile_service.dart';
import 'pdf_map_basemap_service.dart';
import 'trip_export_models.dart';
import 'viamontana_service.dart';

const double _pageMargin = 34.0;
const double _contentW = 595.2756 - 2 * _pageMargin; // A4 width - margins

// Alpine M3 palette matching app_theme.dart and pdf_export.py
final PdfColor _cPrimary = PdfColor.fromHex('#2E5A44');
final PdfColor _cTrip = PdfColor.fromHex('#174C3A');
final PdfColor _cSurface = PdfColor.fromHex('#F4F7F5');
final PdfColor _cSurfaceAlt = PdfColor.fromHex('#EBF1ED');
final PdfColor _cBorder = PdfColor.fromHex('#CFD9D3');
final PdfColor _cText = PdfColor.fromHex('#1B2620');
final PdfColor _cMuted = PdfColor.fromHex('#54635B');

final PdfColor _cWanderBg = PdfColor.fromHex('#FFF8DC');
final PdfColor _cWanderFg = PdfColor.fromHex('#6B5200');
final PdfColor _cWanderBlaze = PdfColor.fromHex('#F2C94C');

final PdfColor _cBergBg = PdfColor.fromHex('#FDECEC');
final PdfColor _cBergFg = PdfColor.fromHex('#8E1B1B');
final PdfColor _cBergBlaze = PdfColor.fromHex('#C62828');

final PdfColor _cAlpinBg = PdfColor.fromHex('#EAF3FF');
final PdfColor _cAlpinFg = PdfColor.fromHex('#0D3B7A');
final PdfColor _cAlpinBorder = PdfColor.fromHex('#1565C0');

final PdfColor _cPtBadge = PdfColor.fromHex('#1E5270');
final PdfColor _cConnector = PdfColor.fromHex('#5F5F5F');
final PdfColor _cElevFill = PdfColor.fromHex('#CDE2D6');

final List<PdfColor> _overviewStageColors = [
  PdfColor.fromHex('#174C3A'), // Deep Alpine Green
  PdfColor.fromHex('#0072B2'), // Cobalt Blue
  PdfColor.fromHex('#B84A18'), // Alpine Rust
  PdfColor.fromHex('#7B2CBF'), // Violet
  PdfColor.fromHex('#00876C'), // Teal
  PdfColor.fromHex('#A06800'), // Ochre
];

String _formatDateYmd(DateTime dt) {
  final u = dt.toUtc();
  String p2(int n) => n.toString().padLeft(2, '0');
  return '${u.year}-${p2(u.month)}-${p2(u.day)}';
}

String _truncate(String text, int maxChars) {
  if (text.length <= maxChars) return text;
  return '${text.substring(0, math.max(1, maxChars - 1)).trimRight()}…';
}

/// Pure-Dart compact A4 PDF trip guide generator matching `pdf_export.py`.
class PdfExportService {
  PdfExportService({
    required this.elevationService,
    required this.basemapService,
    AssetBundle? bundle,
  }) : _bundle = bundle ?? rootBundle;

  final ElevationProfileService elevationService;
  final PdfMapBasemapService basemapService;
  final AssetBundle _bundle;

  pw.Font? _fontRegular;
  pw.Font? _fontBold;
  Uint8List? _logoBytes;
  bool _assetsLoaded = false;

  Future<void> _ensureAssets() async {
    if (_assetsLoaded) return;
    try {
      final regData = await _bundle.load('assets/fonts/Roboto-Regular.ttf');
      final boldData = await _bundle.load('assets/fonts/Roboto-Bold.ttf');
      _fontRegular = pw.Font.ttf(regData);
      _fontBold = pw.Font.ttf(boldData);
    } catch (_) {
      _fontRegular = pw.Font.helvetica();
      _fontBold = pw.Font.helveticaBold();
    }
    try {
      final logoData = await _bundle.load('assets/images/logo.png');
      _logoBytes = logoData.buffer.asUint8List(
        logoData.offsetInBytes,
        logoData.lengthInBytes,
      );
    } catch (_) {
      _logoBytes = null;
    }
    _assetsLoaded = true;
  }

  double _computeOverviewMapHeight(ResolvedTrip trip) {
    var y = 841.8898 - _pageMargin;
    y -= 44.0 + 8.0; // brand header
    y -= 42.0 + 8.0; // KPI strip
    if (trip.hasAlpineLeg) {
      y -= 30.0 + 8.0; // Alpine warning banner
    }
    final rowCount = trip.legs.length + 2;
    final rowH = (220.0 / math.max(rowCount, 1)).clamp(13.5, 19.0);
    final tableNeededH = rowCount * rowH + 34.0;
    final availableForMap = y - (36.0 + tableNeededH);
    return availableForMap.clamp(165.0, 255.0);
  }

  Future<ExportedFile> buildTripPdf(
    ResolvedTrip trip, {
    String mapSource = 'swisstopo',
    DateTime? generatedAt,
    AppLocalizations? l10n,
  }) async {
    final loc = l10n ?? lookupAppLocalizations(const Locale('en'));
    await _ensureAssets();
    final fontReg = _fontRegular ?? pw.Font.helvetica();
    final fontBold = _fontBold ?? pw.Font.helveticaBold();
    final theme = pw.ThemeData.withFont(base: fontReg, bold: fontBold);
    final dateStr = _formatDateYmd(generatedAt ?? DateTime.now());

    final overviewMapH = _computeOverviewMapHeight(trip);
    final overviewWPx = math.max(600, (_contentW * 2.1).round());
    final overviewHPx = math.max(300, (overviewMapH * 2.1).round());

    const legCardW = _contentW;
    const legMapW = (legCardW - 24.0) * 0.54;
    const legMapH = 265.0;
    final legWPx = math.max(400, (legMapW * 2.1).round());
    final legHPx = math.max(360, (legMapH * 2.1).round());

    // Collect all points for overview bounds
    final overviewPts = <LatLng>[];
    for (final rl in trip.legs) {
      overviewPts
        ..addAll(rl.points)
        ..add(rl.startPoint)
        ..add(rl.endPoint);
    }

    // Fetch overview basemap, leg basemaps, and elevation profiles concurrently
    final overviewFuture = basemapService.composeBasemap(
      points: overviewPts,
      mapSource: mapSource,
      widthPx: overviewWPx,
      heightPx: overviewHPx,
      minZoom: 8,
      maxZoom: 14,
    );
    final legBasemapFutures = [
      for (final rl in trip.legs)
        basemapService.composeBasemap(
          points: [...rl.points, rl.startPoint, rl.endPoint],
          mapSource: mapSource,
          widthPx: legWPx,
          heightPx: legHPx,
          minZoom: 10,
          maxZoom: 15,
        ),
    ];
    final profileFutures = [
      for (final rl in trip.legs) elevationService.fetchProfile(rl.points),
    ];

    final overviewBasemap = await overviewFuture;
    final legBasemaps = await Future.wait(legBasemapFutures);
    final legProfiles = await Future.wait(profileFutures);

    final legPages = (trip.legs.length / 2).ceil();
    final totalPages = 1 + legPages;

    final doc = pw.Document(
      title: 'ViaMontana — ${trip.title}',
      author: 'ViaMontana',
      theme: theme,
    );

    final logoImage =
        _logoBytes != null ? pw.MemoryImage(_logoBytes!) : null;

    // Page 1: Trip Overview
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(
          _pageMargin,
          _pageMargin,
          _pageMargin,
          16,
        ),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            _buildBrandHeader(trip, logoImage, dateStr, loc),
            pw.SizedBox(height: 8),
            _buildKpiStrip(trip, loc),
            if (trip.hasAlpineLeg) ...[
              pw.SizedBox(height: 8),
              _buildAlpineWarningBanner(loc),
            ],
            pw.SizedBox(height: 8),
            _buildOverviewMapBox(
              trip: trip,
              basemap: overviewBasemap,
              width: _contentW,
              height: overviewMapH,
              l10n: loc,
            ),
            pw.SizedBox(height: 10),
            pw.Text(
              loc.pdfStageOverviewTitle,
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                color: _cText,
              ),
            ),
            pw.SizedBox(height: 5),
            _buildStageTable(trip, loc),
            if (trip.hasUnverifiedDifficulty) ...[
              pw.SizedBox(height: 4),
              pw.Text(
                loc.pdfUnverifiedFootnote,
                style: pw.TextStyle(fontSize: 6.8, color: _cMuted),
              ),
            ],
            pw.Spacer(),
            _buildFooter(dateStr, 1, totalPages, loc),
          ],
        ),
      ),
    );

    // Pages 2+: 2 detailed leg cards per A4 page
    for (var pageIdx = 0; pageIdx < legPages; pageIdx++) {
      final pageNum = 2 + pageIdx;
      final firstI = pageIdx * 2;
      final secondI = firstI + 1;
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(
            _pageMargin,
            _pageMargin,
            _pageMargin,
            16,
          ),
          build: (_) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _buildRunningHeader(trip, loc),
              pw.SizedBox(height: 8),
              pw.Expanded(
                child: _buildLegCard(
                  rl: trip.legs[firstI],
                  trip: trip,
                  basemap: legBasemaps[firstI],
                  profile: legProfiles[firstI],
                  mapHeight: legMapH,
                  l10n: loc,
                ),
              ),
              pw.SizedBox(height: 12),
              if (secondI < trip.legs.length)
                pw.Expanded(
                  child: _buildLegCard(
                    rl: trip.legs[secondI],
                    trip: trip,
                    basemap: legBasemaps[secondI],
                    profile: legProfiles[secondI],
                    mapHeight: legMapH,
                    l10n: loc,
                  ),
                )
              else
                pw.Expanded(child: pw.SizedBox()),
              pw.SizedBox(height: 8),
              _buildFooter(dateStr, pageNum, totalPages, loc),
            ],
          ),
        ),
      );
    }

    final bytes = await doc.save();
    return ExportedFile(
      bytes: bytes,
      filename: '${buildExportBasename(trip)}.pdf',
      mimeType: 'application/pdf',
    );
  }

  pw.Widget _buildBrandHeader(
    ResolvedTrip trip,
    pw.MemoryImage? logo,
    String dateStr,
    AppLocalizations l10n,
  ) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        if (logo != null) ...[
          pw.Image(logo, width: 36, height: 36, fit: pw.BoxFit.contain),
          pw.SizedBox(width: 8),
        ],
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                l10n.appTitle,
                style: pw.TextStyle(
                  fontSize: 10,
                  fontWeight: pw.FontWeight.bold,
                  color: _cPrimary,
                ),
              ),
              pw.Text(
                _truncate(
                  '${trip.legs.first.leg.startHut} -> ${trip.legs.last.leg.destinationHut}',
                  54,
                ),
                style: pw.TextStyle(
                  fontSize: 15,
                  fontWeight: pw.FontWeight.bold,
                  color: _cText,
                ),
              ),
              pw.SizedBox(height: 1),
              pw.Text(
                l10n.pdfHeaderSubtitle(
                  l10n.stagesCount(trip.legs.length),
                  l10n.hutsCount(trip.hutNames.length),
                  l10n.fitnessLabel(trip.fitnessLevel),
                  l10n.fitnessPaceHint(trip.fitnessLevel),
                  dateStr,
                ),
                style: pw.TextStyle(fontSize: 8, color: _cMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }

  pw.Widget _buildKpiStrip(ResolvedTrip trip, AppLocalizations l10n) {
    final durSub = trip.fitnessLevel != FitnessLevel.standard
        ? l10n.pdfKpiSignpostDuration(
            l10n.formatDurationLocalized(trip.totalStandardDurationH),
          )
        : l10n.fitnessHintStandard;
    final diffName = l10n.difficultyLabel(trip.maxHikingCategory);
    var sacPart = l10n.difficultySacScale(trip.maxHikingCategory);
    if (trip.hasUnverifiedDifficulty) {
      sacPart = sacPart.isEmpty
          ? l10n.difficultyUnverified
          : '$sacPart · ${l10n.difficultyUnverified}';
    }

    pw.Widget box(String label, pw.Widget value, String sub, {int flex = 10}) {
      return pw.Expanded(
        flex: flex,
        child: pw.Container(
          height: 44,
          padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          decoration: pw.BoxDecoration(
            color: _cSurface,
            border: pw.Border.all(color: _cBorder, width: 0.6),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                label,
                maxLines: 1,
                style: pw.TextStyle(
                  fontSize: 6.1,
                  fontWeight: pw.FontWeight.bold,
                  color: _cMuted,
                ),
              ),
              value,
              pw.Text(
                sub,
                maxLines: 1,
                style: pw.TextStyle(fontSize: 6.4, color: _cMuted),
              ),
            ],
          ),
        ),
      );
    }

    return pw.Row(
      children: [
        box(
          l10n.pdfKpiTotalTime,
          pw.Text(
            l10n.formatDurationLocalized(trip.totalDurationH),
            style: pw.TextStyle(
              fontSize: 10.5,
              fontWeight: pw.FontWeight.bold,
              color: _cText,
            ),
          ),
          durSub,
        ),
        pw.SizedBox(width: 6),
        box(
          l10n.pdfKpiDistance,
          pw.Text(
            '${trip.totalDistanceKm.toStringAsFixed(1)} km',
            style: pw.TextStyle(
              fontSize: 10.5,
              fontWeight: pw.FontWeight.bold,
              color: _cText,
            ),
          ),
          l10n.stagesCount(trip.legs.length),
          flex: 9,
        ),
        pw.SizedBox(width: 6),
        box(
          l10n.pdfKpiTotalAscent,
          pw.Text(
            '+${trip.totalAscentM.round()} m',
            style: pw.TextStyle(
              fontSize: 10.5,
              fontWeight: pw.FontWeight.bold,
              color: _cText,
            ),
          ),
          l10n.pdfKpiCumulativeClimb,
        ),
        pw.SizedBox(width: 6),
        box(
          l10n.pdfKpiTotalDescent,
          pw.Text(
            '-${trip.totalDescentM.round()} m',
            style: pw.TextStyle(
              fontSize: 10.5,
              fontWeight: pw.FontWeight.bold,
              color: _cText,
            ),
          ),
          l10n.pdfKpiCumulativeDrop,
        ),
        pw.SizedBox(width: 6),
        box(
          l10n.pdfKpiMaxDifficulty,
          pw.Row(
            children: [
              _buildTrailBlaze(trip.maxHikingCategory, 11, 7),
              pw.SizedBox(width: 4),
              pw.Expanded(
                child: pw.Text(
                  _truncate(diffName, 20),
                  maxLines: 1,
                  style: pw.TextStyle(
                    fontSize: 7.4,
                    fontWeight: pw.FontWeight.bold,
                    color: _cText,
                  ),
                ),
              ),
            ],
          ),
          sacPart,
          flex: 12,
        ),
      ],
    );
  }

  pw.Widget _buildAlpineWarningBanner(AppLocalizations l10n) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: pw.BoxDecoration(
        color: _cAlpinBg,
        border: pw.Border.all(color: _cAlpinBorder, width: 0.8),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            l10n.pdfAlpineWarningTitle,
            style: pw.TextStyle(
              fontSize: 7.8,
              fontWeight: pw.FontWeight.bold,
              color: _cAlpinFg,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            l10n.pdfAlpineWarningBody,
            style: pw.TextStyle(fontSize: 7.0, color: _cAlpinFg),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildTrailBlaze(String category, double w, double h) {
    if (category == 'Wanderweg') {
      return pw.Container(
        width: w,
        height: h,
        decoration: pw.BoxDecoration(
          color: _cWanderBlaze,
          border: pw.Border.all(color: _cWanderFg, width: 0.5),
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(1.5)),
        ),
      );
    }
    if (category == 'Bergwanderweg' || category == 'Alpinwanderweg') {
      final stripe =
          category == 'Alpinwanderweg' ? _cAlpinBorder : _cBergBlaze;
      return pw.Container(
        width: w,
        height: h,
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: stripe, width: 0.5),
        ),
        child: pw.Row(
          children: [
            pw.Expanded(child: pw.Container(color: stripe)),
            pw.Expanded(child: pw.Container(color: PdfColors.white)),
            pw.Expanded(child: pw.Container(color: stripe)),
          ],
        ),
      );
    }
    return pw.Container(
      width: w,
      height: h,
      decoration: pw.BoxDecoration(
        color: _cBorder,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(1.5)),
      ),
    );
  }

  pw.Widget _buildDifficultyBadge(
    String category,
    String difficultyStatus,
    AppLocalizations l10n,
  ) {
    var label = l10n.difficultyLabelWithSac(category);
    if ((difficultyStatus == 'partial' || difficultyStatus == 'unknown') &&
        category != 'unknown') {
      label = '$label · ${l10n.difficultyUnverified}';
    }
    late PdfColor bg;
    late PdfColor fg;
    late PdfColor border;
    if (category == 'Alpinwanderweg') {
      bg = _cAlpinBg;
      fg = _cAlpinFg;
      border = _cAlpinBorder;
    } else if (category == 'Bergwanderweg') {
      bg = _cBergBg;
      fg = _cBergFg;
      border = _cBergBlaze;
    } else if (category == 'Wanderweg') {
      bg = _cWanderBg;
      fg = _cWanderFg;
      border = _cWanderFg;
    } else {
      bg = _cSurfaceAlt;
      fg = _cMuted;
      border = _cBorder;
    }

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 5.5, vertical: 2.5),
      decoration: pw.BoxDecoration(
        color: bg,
        border: pw.Border.all(color: border, width: 0.6),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
      ),
      child: pw.Row(
        mainAxisSize: pw.MainAxisSize.min,
        children: [
          _buildTrailBlaze(category, 10, 6),
          pw.SizedBox(width: 4),
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 7.2,
              fontWeight: pw.FontWeight.bold,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildStageTable(ResolvedTrip trip, AppLocalizations l10n) {
    final headerStyle = pw.TextStyle(
      fontSize: 7.5,
      fontWeight: pw.FontWeight.bold,
      color: PdfColors.white,
    );
    final cellStyle = pw.TextStyle(fontSize: 7.2, color: _cText);
    final boldCell = pw.TextStyle(
      fontSize: 7.2,
      fontWeight: pw.FontWeight.bold,
      color: _cText,
    );

    final rows = <pw.TableRow>[
      pw.TableRow(
        decoration: pw.BoxDecoration(color: _cPrimary),
        children: [
          _tableCell(l10n.pdfTableStage, headerStyle),
          _tableCell(l10n.pdfTableRoute, headerStyle),
          _tableCell(l10n.pdfTableTime, headerStyle, align: pw.TextAlign.right),
          _tableCell(l10n.pdfTableDist, headerStyle, align: pw.TextAlign.right),
          _tableCell(
            l10n.pdfTableAscDesc,
            headerStyle,
            align: pw.TextAlign.right,
          ),
          _tableCell(l10n.pdfTableDifficulty, headerStyle),
        ],
      ),
    ];

    for (var i = 0; i < trip.legs.length; i++) {
      final rl = trip.legs[i];
      var diffText = l10n.difficultyLabelWithSac(rl.leg.maxHikingCategory);
      if ((rl.leg.difficultyStatus == 'partial' ||
              rl.leg.difficultyStatus == 'unknown') &&
          rl.leg.maxHikingCategory != 'unknown') {
        diffText = '$diffText *';
      }
      rows.add(
        pw.TableRow(
          decoration: pw.BoxDecoration(
            color: i.isOdd ? _cSurface : PdfColors.white,
            border: pw.Border(
              bottom: pw.BorderSide(color: _cBorder, width: 0.35),
            ),
          ),
          children: [
            _tableCell(_truncate(rl.stageLabel, 18), boldCell),
            _tableCell(
              _truncate('${rl.leg.startHut} -> ${rl.leg.destinationHut}', 36),
              cellStyle,
            ),
            _tableCell(
              l10n.formatDurationLocalized(rl.leg.durationH),
              cellStyle,
              align: pw.TextAlign.right,
            ),
            _tableCell(
              '${rl.leg.distanceKm.toStringAsFixed(1)} km',
              cellStyle,
              align: pw.TextAlign.right,
            ),
            _tableCell(
              '+${rl.leg.ascentM.round()} / -${rl.leg.descentM.round()}m',
              cellStyle,
              align: pw.TextAlign.right,
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
              child: pw.Row(
                children: [
                  _buildTrailBlaze(rl.leg.maxHikingCategory, 8.5, 5.2),
                  pw.SizedBox(width: 4),
                  pw.Expanded(
                    child: pw.Text(
                      _truncate(diffText, 30),
                      style: pw.TextStyle(fontSize: 6.5, color: _cText),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Totals row
    rows.add(
      pw.TableRow(
        decoration: pw.BoxDecoration(
          color: _cSurfaceAlt,
          border: pw.Border(
            top: pw.BorderSide(color: _cPrimary, width: 0.7),
            bottom: pw.BorderSide(color: _cPrimary, width: 0.7),
          ),
        ),
        children: [
          _tableCell(l10n.pdfTableTotal, boldCell),
          _tableCell(
            '${l10n.stagesCount(trip.legs.length)} · ${l10n.hutsCount(trip.hutNames.length)}',
            boldCell,
          ),
          _tableCell(
            l10n.formatDurationLocalized(trip.totalDurationH),
            boldCell,
            align: pw.TextAlign.right,
          ),
          _tableCell(
            '${trip.totalDistanceKm.toStringAsFixed(1)} km',
            boldCell,
            align: pw.TextAlign.right,
          ),
          _tableCell(
            '+${trip.totalAscentM.round()} / -${trip.totalDescentM.round()}m',
            boldCell,
            align: pw.TextAlign.right,
          ),
          _tableCell(
            _truncate(l10n.difficultyLabelWithSac(trip.maxHikingCategory), 30),
            pw.TextStyle(
              fontSize: 6.5,
              fontWeight: pw.FontWeight.bold,
              color: _cText,
            ),
          ),
        ],
      ),
    );

    return pw.Table(
      columnWidths: const {
        0: pw.FixedColumnWidth(76),
        1: pw.FlexColumnWidth(2.4),
        2: pw.FixedColumnWidth(46),
        3: pw.FixedColumnWidth(42),
        4: pw.FixedColumnWidth(66),
        5: pw.FixedColumnWidth(128),
      },
      children: rows,
    );
  }

  pw.Widget _tableCell(
    String text,
    pw.TextStyle style, {
    pw.TextAlign align = pw.TextAlign.left,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4.5, vertical: 3.2),
      child: pw.Text(text, style: style, textAlign: align),
    );
  }

  pw.Widget _buildRunningHeader(ResolvedTrip trip, AppLocalizations l10n) {
    return pw.Column(
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              l10n.appTitle,
              style: pw.TextStyle(
                fontSize: 8.5,
                fontWeight: pw.FontWeight.bold,
                color: _cPrimary,
              ),
            ),
            pw.Text(
              _truncate(l10n.pdfRunningHeader(trip.title), 70),
              style: pw.TextStyle(fontSize: 8.0, color: _cMuted),
            ),
          ],
        ),
        pw.SizedBox(height: 3),
        pw.Divider(color: _cBorder, thickness: 0.5, height: 1),
      ],
    );
  }

  pw.Widget _buildFooter(
    String dateStr,
    int pageNum,
    int totalPages,
    AppLocalizations l10n,
  ) {
    return pw.Column(
      children: [
        pw.Divider(color: _cBorder, thickness: 0.5, height: 1),
        pw.SizedBox(height: 4),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              l10n.pdfFooterText(dateStr),
              style: pw.TextStyle(fontSize: 7.2, color: _cMuted),
            ),
            pw.Text(
              l10n.pdfPageOf(pageNum, totalPages),
              style: pw.TextStyle(fontSize: 7.2, color: _cMuted),
            ),
          ],
        ),
      ],
    );
  }

  pw.Widget _buildOverviewMapBox({
    required ResolvedTrip trip,
    required MapBasemapResult basemap,
    required double width,
    required double height,
    required AppLocalizations l10n,
  }) {
    final sx = width / basemap.widthPx;
    final sy = height / basemap.heightPx;

    (double, double) toBoxTopLeft(LatLng pt) {
      final (px, py) = basemap.projectTopLeft(pt);
      return (px * sx, py * sy);
    }

    final markers = <_MapMarkerSpec>[];
    var hutCounter = 0;
    for (final wp in trip.waypoints) {
      final (mx, my) = toBoxTopLeft(LatLng(wp.lat, wp.lon));
      if (wp.isPtStop) {
        markers.add(
          _MapMarkerSpec(
            x: mx,
            y: my,
            badge: l10n.pdfPtBadge,
            label: wp.name,
            color: _cPtBadge,
            labelAbove: true,
          ),
        );
      } else {
        hutCounter++;
        markers.add(
          _MapMarkerSpec(
            x: mx,
            y: my,
            badge: '$hutCounter',
            label: wp.name,
            color: _cTrip,
            labelAbove: true,
          ),
        );
      }
    }

    final routes = <_MapRouteSpec>[
      for (var i = 0; i < trip.legs.length; i++)
        _MapRouteSpec(
          points: trip.legs[i].points.map(toBoxTopLeft).toList(growable: false),
          color: _overviewStageColors[i % _overviewStageColors.length],
          startConnector: trip.legs[i].kind != 'hut_to_hut'
              ? toBoxTopLeft(trip.legs[i].startPoint)
              : null,
          endConnector: trip.legs[i].kind != 'hut_to_hut'
              ? toBoxTopLeft(trip.legs[i].endPoint)
              : null,
        ),
    ];

    return _buildVectorMapWidget(
      basemap: basemap,
      width: width,
      height: height,
      routes: routes,
      markers: markers,
      l10n: l10n,
    );
  }

  pw.Widget _buildLegMapBox({
    required ResolvedLeg rl,
    required MapBasemapResult basemap,
    required double width,
    required double height,
    required AppLocalizations l10n,
  }) {
    final sx = width / basemap.widthPx;
    final sy = height / basemap.heightPx;

    (double, double) toBoxTopLeft(LatLng pt) {
      final (px, py) = basemap.projectTopLeft(pt);
      return (px * sx, py * sy);
    }

    final sp = toBoxTopLeft(rl.startPoint);
    final ep = toBoxTopLeft(rl.endPoint);

    final routes = <_MapRouteSpec>[
      _MapRouteSpec(
        points: rl.points.map(toBoxTopLeft).toList(growable: false),
        color: _cTrip,
        startConnector: rl.kind != 'hut_to_hut' ? sp : null,
        endConnector: rl.kind != 'hut_to_hut' ? ep : null,
      ),
    ];

    final markers = <_MapMarkerSpec>[
      _MapMarkerSpec(
        x: sp.$1,
        y: sp.$2,
        badge: rl.startIsPt ? l10n.pdfPtBadge : 'A',
        label: rl.leg.startHut,
        color: rl.startIsPt ? _cPtBadge : _cTrip,
        labelAbove: true,
      ),
      _MapMarkerSpec(
        x: ep.$1,
        y: ep.$2,
        badge: rl.endIsPt ? l10n.pdfPtBadge : 'B',
        label: rl.leg.destinationHut,
        color: rl.endIsPt ? _cPtBadge : PdfColor.fromHex('#0072B2'),
        labelAbove: false,
      ),
    ];

    return _buildVectorMapWidget(
      basemap: basemap,
      width: width,
      height: height,
      routes: routes,
      markers: markers,
      l10n: l10n,
    );
  }

  pw.Widget _buildVectorMapWidget({
    required MapBasemapResult basemap,
    required double width,
    required double height,
    required List<_MapRouteSpec> routes,
    required List<_MapMarkerSpec> markers,
    required AppLocalizations l10n,
  }) {
    // Scale bar calculation in PDF points
    final metersPerPt = basemap.metersPerPx * (basemap.widthPx / width);
    final targetM = metersPerPt * math.max(36.0, width * 0.14);
    const niceSteps = [100, 200, 500, 1000, 2000, 5000, 10000, 20000, 50000];
    var barM = niceSteps.first;
    var bestDiff = (niceSteps.first - targetM).abs();
    for (final s in niceSteps.skip(1)) {
      final d = (s - targetM).abs();
      if (d < bestDiff) {
        bestDiff = d;
        barM = s;
      }
    }
    final barW =
        (barM / math.max(metersPerPt, 1e-6)).clamp(18.0, width * 0.28);
    final scaleText = barM >= 1000 ? '${barM ~/ 1000} km' : '$barM m';

    return pw.Container(
      width: width,
      height: height,
      decoration: pw.BoxDecoration(
        color: _cSurface,
        border: pw.Border.all(color: _cBorder, width: 0.7),
      ),
      child: pw.ClipRect(
        child: pw.Stack(
          children: [
            // Basemap JPEG or offline vector grid
            if (!basemap.isOfflineFallback && basemap.jpegBytes != null)
              pw.Positioned.fill(
                child: pw.Image(
                  pw.MemoryImage(basemap.jpegBytes!),
                  fit: pw.BoxFit.fill,
                ),
              )
            else
              pw.Positioned.fill(
                child: pw.CustomPaint(
                  size: PdfPoint(width, height),
                  painter: (canvas, size) {
                    canvas
                      ..setFillColor(_cSurface)
                      ..drawRect(0, 0, size.x, size.y)
                      ..fillPath()
                      ..setStrokeColor(PdfColor.fromHex('#DCE4DF'))
                      ..setLineWidth(0.5);
                    final step = math.max(30.0, size.x / 8.0);
                    for (var gx = step; gx < size.x; gx += step) {
                      canvas
                        ..moveTo(gx, 0)
                        ..lineTo(gx, size.y);
                    }
                    for (var gy = step; gy < size.y; gy += step) {
                      canvas
                        ..moveTo(0, gy)
                        ..lineTo(size.x, gy);
                    }
                    canvas.strokePath();
                  },
                ),
              ),

            // Vector route polylines + white halo + dashed PT connectors
            pw.Positioned.fill(
              child: pw.CustomPaint(
                size: PdfPoint(width, height),
                painter: (canvas, size) {
                  void drawPolyline(
                    List<(double, double)> pts,
                    PdfColor color,
                    double strokeW,
                  ) {
                    if (pts.length < 2) return;
                    canvas
                      ..setStrokeColor(color)
                      ..setLineWidth(strokeW)
                      ..setLineCap(PdfLineCap.round)
                      ..setLineJoin(PdfLineJoin.round)
                      ..moveTo(pts.first.$1, size.y - pts.first.$2);
                    for (var i = 1; i < pts.length; i++) {
                      canvas.lineTo(pts[i].$1, size.y - pts[i].$2);
                    }
                    canvas.strokePath();
                  }

                  void drawDashed(
                    (double, double) p1,
                    (double, double) p2,
                  ) {
                    canvas
                      ..saveContext()
                      ..setLineDashPattern([4, 3])
                      ..setStrokeColor(_cConnector)
                      ..setLineWidth(1.4)
                      ..moveTo(p1.$1, size.y - p1.$2)
                      ..lineTo(p2.$1, size.y - p2.$2)
                      ..strokePath()
                      ..restoreContext();
                  }

                  for (final r in routes) {
                    if (r.points.isNotEmpty) {
                      if (r.startConnector != null) {
                        drawDashed(r.startConnector!, r.points.first);
                      }
                      if (r.endConnector != null) {
                        drawDashed(r.points.last, r.endConnector!);
                      }
                    }
                    drawPolyline(r.points, PdfColors.white, 3.8);
                    drawPolyline(r.points, r.color, 2.2);
                  }
                },
              ),
            ),

            // Markers & label pills
            for (final m in markers) ...[
              pw.Positioned(
                left: (m.x - 6.5).clamp(2.0, width - 15.0),
                top: (m.y - 6.5).clamp(2.0, height - 15.0),
                child: pw.Container(
                  width: 13,
                  height: 13,
                  alignment: pw.Alignment.center,
                  decoration: pw.BoxDecoration(
                    color: m.color,
                    shape: pw.BoxShape.circle,
                    border: pw.Border.all(color: PdfColors.white, width: 1.2),
                  ),
                  child: pw.Text(
                    m.badge,
                    style: pw.TextStyle(
                      fontSize: 5.5,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                    ),
                  ),
                ),
              ),
              _buildMapLabelPill(
                m: m,
                mapW: width,
                mapH: height,
              ),
            ],

            // Bottom-left scale bar
            pw.Positioned(
              left: 6,
              bottom: 6,
              child: pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
                decoration: pw.BoxDecoration(
                  color: const PdfColor(1, 1, 1, 0.88),
                  border: pw.Border.all(color: _cBorder, width: 0.5),
                  borderRadius:
                      const pw.BorderRadius.all(pw.Radius.circular(3)),
                ),
                child: pw.Row(
                  mainAxisSize: pw.MainAxisSize.min,
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Container(
                      width: barW,
                      height: 4,
                      decoration: pw.BoxDecoration(
                        border: pw.Border(
                          bottom: pw.BorderSide(color: _cText, width: 1.0),
                          left: pw.BorderSide(color: _cText, width: 1.0),
                          right: pw.BorderSide(color: _cText, width: 1.0),
                        ),
                      ),
                    ),
                    pw.SizedBox(width: 4),
                    pw.Text(
                      scaleText,
                      style: pw.TextStyle(fontSize: 6.0, color: _cText),
                    ),
                  ],
                ),
              ),
            ),

            // Bottom-right attribution
            pw.Positioned(
              right: 6,
              bottom: 6,
              child: pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 4.5, vertical: 2),
                decoration: const pw.BoxDecoration(
                  color: PdfColor(1, 1, 1, 0.86),
                  borderRadius: pw.BorderRadius.all(pw.Radius.circular(3)),
                ),
                child: pw.Text(
                  basemap.isOfflineFallback
                      ? l10n.attributionOffline
                      : basemap.attribution,
                  style: pw.TextStyle(fontSize: 5.8, color: _cText),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  pw.Widget _buildMapLabelPill({
    required _MapMarkerSpec m,
    required double mapW,
    required double mapH,
  }) {
    final short = _truncate(m.label, 22);
    final estW = short.length * 3.6 + 10.0;
    final left = (m.x - estW / 2.0)
        .clamp(4.0, math.max(4.0, mapW - estW - 4.0))
        .toDouble();
    var top = m.labelAbove ? m.y - 20.0 : m.y + 9.0;
    if (top < 4.0) top = m.y + 9.0;
    top = top.clamp(4.0, math.max(4.0, mapH - 28.0)).toDouble();

    return pw.Positioned(
      left: left,
      top: top,
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
        decoration: pw.BoxDecoration(
          color: const PdfColor(1, 1, 1, 0.88),
          border: pw.Border.all(color: _cPrimary, width: 0.5),
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(3)),
        ),
        child: pw.Text(
          short,
          style: pw.TextStyle(
            fontSize: 6.2,
            fontWeight: pw.FontWeight.bold,
            color: _cText,
          ),
        ),
      ),
    );
  }

  pw.Widget _buildLegCard({
    required ResolvedLeg rl,
    required ResolvedTrip trip,
    required MapBasemapResult basemap,
    required List<ElevationPoint>? profile,
    required double mapHeight,
    required AppLocalizations l10n,
  }) {
    var durTxt = l10n.formatDurationLocalized(rl.leg.durationH);
    if (trip.fitnessLevel != FitnessLevel.standard) {
      durTxt = l10n.pdfDurationStd(
        durTxt,
        l10n.formatDurationLocalized(rl.standardDurationH),
      );
    }
    final altStart = rl.startAltitudeM != null
        ? '${rl.startAltitudeM!.round()}m'
        : l10n.pdfNotAvailable;
    final altEnd = rl.endAltitudeM != null
        ? '${rl.endAltitudeM!.round()}m'
        : l10n.pdfNotAvailable;

    final startRole = l10n.accessLegRoleLabel(
      isPtStop: rl.startIsPt,
      isStart: true,
    );
    final endRole = l10n.accessLegRoleLabel(
      isPtStop: rl.endIsPt,
      isStart: false,
    );
    final startAltS =
        rl.startAltitudeM != null ? ' · ${rl.startAltitudeM!.round()} m' : '';
    final endAltS =
        rl.endAltitudeM != null ? ' · ${rl.endAltitudeM!.round()} m' : '';

    final notes = <String>[
      if (rl.kind == 'arrival' || rl.kind == 'departure') l10n.pdfAccessNote,
      if (rl.leg.maxHikingCategory == 'Alpinwanderweg') l10n.pdfAlpineLegNote,
    ];

    return pw.Container(
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        border: pw.Border.all(color: _cBorder, width: 0.8),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(7)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          // Header band
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: pw.BoxDecoration(
              color: _cSurface,
              borderRadius: const pw.BorderRadius.only(
                topLeft: pw.Radius.circular(7),
                topRight: pw.Radius.circular(7),
              ),
            ),
            child: pw.Row(
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2.5,
                  ),
                  decoration: pw.BoxDecoration(
                    color: _cPrimary,
                    borderRadius:
                        const pw.BorderRadius.all(pw.Radius.circular(4)),
                  ),
                  child: pw.Text(
                    rl.stageLabel,
                    style: pw.TextStyle(
                      fontSize: 7.4,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                    ),
                  ),
                ),
                pw.SizedBox(width: 7),
                pw.Expanded(
                  child: pw.Text(
                    _truncate(
                      '${rl.leg.startHut} -> ${rl.leg.destinationHut}',
                      34,
                    ),
                    style: pw.TextStyle(
                      fontSize: 9.2,
                      fontWeight: pw.FontWeight.bold,
                      color: _cText,
                    ),
                  ),
                ),
                pw.SizedBox(width: 6),
                _buildDifficultyBadge(
                  rl.leg.maxHikingCategory,
                  rl.leg.difficultyStatus,
                  l10n,
                ),
              ],
            ),
          ),

          // Metrics strip
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#FAFBF9'),
              border: pw.Border(
                top: pw.BorderSide(color: _cBorder, width: 0.5),
                bottom: pw.BorderSide(color: _cBorder, width: 0.4),
              ),
            ),
            child: pw.Text(
              l10n.pdfLegMetrics(
                durTxt,
                rl.leg.distanceKm.toStringAsFixed(1),
                rl.leg.ascentM.round().toString(),
                rl.leg.descentM.round().toString(),
                altStart,
                altEnd,
              ),
              style: pw.TextStyle(
                fontSize: 7.1,
                fontWeight: pw.FontWeight.bold,
                color: _cText,
              ),
            ),
          ),

          // Two-column body: Map left, Elevation + Endpoints right
          pw.Expanded(
            child: pw.Padding(
              padding: const pw.EdgeInsets.all(8),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  pw.Expanded(
                    flex: 55,
                    child: pw.LayoutBuilder(
                      builder: (context, constraints) => _buildLegMapBox(
                        rl: rl,
                        basemap: basemap,
                        width: constraints?.maxWidth ?? 275,
                        height: constraints?.maxHeight ?? mapHeight,
                        l10n: l10n,
                      ),
                    ),
                  ),
                  pw.SizedBox(width: 8),
                  pw.Expanded(
                    flex: 45,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                      children: [
                        pw.Expanded(
                          flex: 57,
                          child: _buildElevationChart(profile, rl, l10n),
                        ),
                        pw.SizedBox(height: 6),
                        pw.Expanded(
                          flex: 43,
                          child: pw.Container(
                            padding: const pw.EdgeInsets.all(7),
                            decoration: pw.BoxDecoration(
                              color: _cSurface,
                              border: pw.Border.all(color: _cBorder, width: 0.6),
                              borderRadius: const pw.BorderRadius.all(
                                pw.Radius.circular(5),
                              ),
                            ),
                            child: pw.Column(
                              crossAxisAlignment: pw.CrossAxisAlignment.start,
                              children: [
                                pw.Text(
                                  l10n.pdfEndpointsTitle,
                                  style: pw.TextStyle(
                                    fontSize: 7.4,
                                    fontWeight: pw.FontWeight.bold,
                                    color: _cPrimary,
                                  ),
                                ),
                                pw.SizedBox(height: 4),
                                pw.Text(
                                  _truncate(
                                    '$startRole: ${rl.leg.startHut}$startAltS',
                                    38,
                                  ),
                                  style: pw.TextStyle(
                                    fontSize: 7.0,
                                    fontWeight: pw.FontWeight.bold,
                                    color: _cText,
                                  ),
                                ),
                                pw.Text(
                                  '${rl.startPoint.latitude.toStringAsFixed(5)} N, ${rl.startPoint.longitude.toStringAsFixed(5)} E',
                                  style: pw.TextStyle(
                                    fontSize: 6.7,
                                    color: _cMuted,
                                  ),
                                ),
                                pw.SizedBox(height: 4),
                                pw.Text(
                                  _truncate(
                                    '$endRole: ${rl.leg.destinationHut}$endAltS',
                                    38,
                                  ),
                                  style: pw.TextStyle(
                                    fontSize: 7.0,
                                    fontWeight: pw.FontWeight.bold,
                                    color: _cText,
                                  ),
                                ),
                                pw.Text(
                                  '${rl.endPoint.latitude.toStringAsFixed(5)} N, ${rl.endPoint.longitude.toStringAsFixed(5)} E',
                                  style: pw.TextStyle(
                                    fontSize: 6.7,
                                    color: _cMuted,
                                  ),
                                ),
                                if (notes.isNotEmpty) ...[
                                  pw.SizedBox(height: 4),
                                  for (final note in notes.take(2))
                                    pw.Text(
                                      _truncate(note, 52),
                                      style: pw.TextStyle(
                                        fontSize: 6.4,
                                        color: rl.leg.maxHikingCategory ==
                                                'Alpinwanderweg'
                                            ? _cAlpinFg
                                            : _cMuted,
                                      ),
                                    ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildElevationChart(
    List<ElevationPoint>? profile,
    ResolvedLeg rl,
    AppLocalizations l10n,
  ) {
    if (profile == null || profile.length < 2) {
      final startAlt = rl.startAltitudeM != null
          ? '${rl.startAltitudeM!.round()} m'
          : l10n.pdfNotAvailable;
      final endAlt = rl.endAltitudeM != null
          ? '${rl.endAltitudeM!.round()} m'
          : l10n.pdfNotAvailable;
      return pw.Container(
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          color: _cSurface,
          border: pw.Border.all(color: _cBorder, width: 0.6),
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5)),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              l10n.pdfElevationProfileTitle,
              style: pw.TextStyle(
                fontSize: 7.8,
                fontWeight: pw.FontWeight.bold,
                color: _cText,
              ),
            ),
            pw.Spacer(),
            pw.Text(
              l10n.pdfElevationStartEnd(startAlt, endAlt),
              style: pw.TextStyle(fontSize: 7.4, color: _cMuted),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              l10n.pdfElevationTotals(
                rl.leg.ascentM.round().toString(),
                rl.leg.descentM.round().toString(),
              ),
              style: pw.TextStyle(fontSize: 7.4, color: _cMuted),
            ),
            pw.Spacer(),
            pw.Text(
              l10n.pdfElevationOffline,
              style: pw.TextStyle(fontSize: 6.6, color: _cMuted),
            ),
          ],
        ),
      );
    }

    var minAlt = profile.first.elevationM;
    var maxAlt = profile.first.elevationM;
    var peakIdx = 0;
    for (var i = 1; i < profile.length; i++) {
      final alt = profile[i].elevationM;
      if (alt < minAlt) minAlt = alt;
      if (alt > maxAlt) {
        maxAlt = alt;
        peakIdx = i;
      }
    }
    final maxDist = math.max(profile.last.distanceKm, 0.01);
    final yMin = ((minAlt - 40.0) / 100.0).floor() * 100.0;
    var yMax = ((maxAlt + 60.0) / 100.0).ceil() * 100.0;
    if (yMax <= yMin) yMax = yMin + 200.0;

    return pw.Container(
      padding: const pw.EdgeInsets.fromLTRB(7, 5, 7, 4),
      decoration: pw.BoxDecoration(
        color: _cSurface,
        border: pw.Border.all(color: _cBorder, width: 0.6),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                l10n.pdfElevationProfileTitle,
                style: pw.TextStyle(
                  fontSize: 7.8,
                  fontWeight: pw.FontWeight.bold,
                  color: _cText,
                ),
              ),
              pw.Text(
                l10n.pdfElevationMinMax(
                  minAlt.round().toString(),
                  maxAlt.round().toString(),
                ),
                style: pw.TextStyle(fontSize: 6.7, color: _cMuted),
              ),
            ],
          ),
          pw.SizedBox(height: 4),
          pw.Expanded(
            child: pw.LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints?.maxWidth ?? 200;
                final h = constraints?.maxHeight ?? 90;
                const padL = 28.0;
                const padR = 4.0;
                const padT = 8.0;
                const padB = 12.0;
                final plotW = math.max(w - padL - padR, 20.0);
                final plotH = math.max(h - padT - padB, 20.0);

                final peakPt = profile[peakIdx];
                final peakX = padL + (peakPt.distanceKm / maxDist) * plotW;
                final peakYBottom =
                    padB + ((peakPt.elevationM - yMin) / (yMax - yMin)) * plotH;
                final peakYTop = h - peakYBottom;

                return pw.Stack(
                  children: [
                    pw.Positioned.fill(
                      child: pw.CustomPaint(
                        size: PdfPoint(w, h),
                        painter: (canvas, size) {
                          // Gridlines
                          canvas
                            ..setStrokeColor(_cBorder)
                            ..setLineWidth(0.4);
                          for (var i = 0; i <= 3; i++) {
                            final gy = padB + (i / 3.0) * plotH;
                            canvas
                              ..moveTo(padL, gy)
                              ..lineTo(padL + plotW, gy);
                          }
                          canvas.strokePath();

                          double px(double d) => padL + (d / maxDist) * plotW;
                          double py(double a) =>
                              padB + ((a - yMin) / (yMax - yMin)) * plotH;

                          // Shaded area fill
                          canvas
                            ..setFillColor(_cElevFill)
                            ..moveTo(px(profile.first.distanceKm), padB);
                          for (final pt in profile) {
                            canvas.lineTo(px(pt.distanceKm), py(pt.elevationM));
                          }
                          canvas
                            ..lineTo(px(profile.last.distanceKm), padB)
                            ..closePath()
                            ..fillPath();

                          // Elevation curve
                          canvas
                            ..setStrokeColor(_cTrip)
                            ..setLineWidth(1.3)
                            ..moveTo(
                              px(profile.first.distanceKm),
                              py(profile.first.elevationM),
                            );
                          for (final pt in profile.skip(1)) {
                            canvas.lineTo(px(pt.distanceKm), py(pt.elevationM));
                          }
                          canvas.strokePath();

                          // Peak marker dot
                          canvas
                            ..setFillColor(_cTrip)
                            ..drawEllipse(peakX, peakYBottom, 2.2, 2.2)
                            ..fillPath();
                        },
                      ),
                    ),

                    // Y-axis ticks
                    for (var i = 0; i <= 3; i++)
                      pw.Positioned(
                        left: 0,
                        top: (h - (padB + (i / 3.0) * plotH) - 4)
                            .clamp(0.0, h - 8.0),
                        child: pw.SizedBox(
                          width: padL - 3,
                          child: pw.Text(
                            '${(yMin + (i / 3.0) * (yMax - yMin)).round()}m',
                            textAlign: pw.TextAlign.right,
                            style: pw.TextStyle(fontSize: 6.0, color: _cMuted),
                          ),
                        ),
                      ),

                    // Peak elevation callout
                    pw.Positioned(
                      left: (peakX - 18.0)
                          .clamp(padL, math.max(padL, padL + plotW - 36.0))
                          .toDouble(),
                      top: (peakYTop - 11.0)
                          .clamp(0.0, math.max(0.0, h - padB - 10.0))
                          .toDouble(),
                      child: pw.Text(
                        '${peakPt.elevationM.round()} m',
                        style: pw.TextStyle(
                          fontSize: 6.2,
                          fontWeight: pw.FontWeight.bold,
                          color: _cTrip,
                        ),
                      ),
                    ),

                    // X-axis distance ticks
                    pw.Positioned(
                      left: padL,
                      bottom: 0,
                      child: pw.Text(
                        '0 km',
                        style: pw.TextStyle(fontSize: 6.0, color: _cMuted),
                      ),
                    ),
                    pw.Positioned(
                      left: padL + plotW / 2 - 14,
                      bottom: 0,
                      child: pw.Text(
                        '${(maxDist / 2.0).toStringAsFixed(1)} km',
                        style: pw.TextStyle(fontSize: 6.0, color: _cMuted),
                      ),
                    ),
                    pw.Positioned(
                      right: padR,
                      bottom: 0,
                      child: pw.Text(
                        '${maxDist.toStringAsFixed(1)} km',
                        style: pw.TextStyle(fontSize: 6.0, color: _cMuted),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _MapRouteSpec {
  const _MapRouteSpec({
    required this.points,
    required this.color,
    this.startConnector,
    this.endConnector,
  });

  final List<(double, double)> points;
  final PdfColor color;
  final (double, double)? startConnector;
  final (double, double)? endConnector;
}

class _MapMarkerSpec {
  const _MapMarkerSpec({
    required this.x,
    required this.y,
    required this.badge,
    required this.label,
    required this.color,
    required this.labelAbove,
  });

  final double x;
  final double y;
  final String badge;
  final String label;
  final PdfColor color;
  final bool labelAbove;
}
