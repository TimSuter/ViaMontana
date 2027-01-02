import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Locale;

import 'package:archive/archive.dart';

import '../l10n/app_localizations.dart';
import '../l10n/l10n_extensions.dart';
import 'trip_export_models.dart';
import 'viamontana_service.dart';

const String _gpxNs = 'http://www.topografix.com/GPX/1/1';
const String _xsiNs = 'http://www.w3.org/2001/XMLSchema-instance';
const String _gpxSchemaLocation =
    'http://www.topografix.com/GPX/1/1 '
    'http://www.topografix.com/GPX/1/1/gpx.xsd';

String _escapeXml(String input) {
  return input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');
}

String _formatIsoUtc(DateTime dt) {
  final u = dt.toUtc();
  String p2(int n) => n.toString().padLeft(2, '0');
  return '${u.year}-${p2(u.month)}-${p2(u.day)}T${p2(u.hour)}:${p2(u.minute)}:${p2(u.second)}Z';
}

String _legDescription(ResolvedLeg rl, ResolvedTrip trip, AppLocalizations l10n) {
  final base = l10n.gpxLegDescription(
    l10n.formatDurationLocalized(rl.leg.durationH),
    l10n.fitnessLabel(trip.fitnessLevel),
    rl.leg.distanceKm.toStringAsFixed(1),
    rl.leg.ascentM.round().toString(),
    rl.leg.descentM.round().toString(),
    l10n.difficultyLabelWithSac(rl.leg.maxHikingCategory),
  );
  if (rl.kind == 'arrival' || rl.kind == 'departure') {
    return '$base | ${l10n.gpxAccessNote}';
  }
  return base;
}

void _writeWaypoint(StringBuffer sb, StopWaypoint wp, AppLocalizations l10n) {
  sb.writeln(
    '  <wpt lat="${wp.lat.toStringAsFixed(6)}" lon="${wp.lon.toStringAsFixed(6)}">',
  );
  if (wp.altitudeM != null) {
    sb.writeln('    <ele>${wp.altitudeM!.toStringAsFixed(1)}</ele>');
  }
  sb.writeln('    <name>${_escapeXml(wp.name)}</name>');
  sb.writeln('    <sym>${wp.isPtStop ? 'Transport' : 'Lodging'}</sym>');
  sb.writeln(
    '    <type>${_escapeXml(wp.isPtStop ? l10n.gpxWaypointPtStop : l10n.gpxWaypointHut)}</type>',
  );
  sb.writeln('  </wpt>');
}

void _writeTrack(
  StringBuffer sb,
  ResolvedLeg rl,
  ResolvedTrip trip,
  AppLocalizations l10n,
) {
  final routeTitle = l10n.exportTitleJoin(rl.leg.startHut, rl.leg.destinationHut);
  sb.writeln('  <trk>');
  sb.writeln(
    '    <name>${_escapeXml('${rl.stageLabel}: $routeTitle')}</name>',
  );
  sb.writeln('    <desc>${_escapeXml(_legDescription(rl, trip, l10n))}</desc>');
  sb.writeln('    <number>${rl.index}</number>');
  sb.writeln(
    '    <type>${_escapeXml(l10n.difficultyLabelWithSac(rl.leg.maxHikingCategory))}</type>',
  );
  sb.writeln('    <trkseg>');
  for (final pt in rl.points) {
    sb.writeln(
      '      <trkpt lat="${pt.latitude.toStringAsFixed(6)}" lon="${pt.longitude.toStringAsFixed(6)}" />',
    );
  }
  sb.writeln('    </trkseg>');
  sb.writeln('  </trk>');
}

/// Pure-Dart GPX 1.1 XML and ZIP archive generator matching `gpx_export.py`.
class GpxExportService {
  const GpxExportService();

  Uint8List buildLegGpx(
    ResolvedLeg resolvedLeg,
    ResolvedTrip trip, {
    DateTime? generatedAt,
    AppLocalizations? l10n,
  }) {
    final loc = l10n ?? lookupAppLocalizations(const Locale('en'));
    final timestamp = _formatIsoUtc(generatedAt ?? DateTime.now());
    final routeTitle = loc.exportTitleJoin(
      resolvedLeg.leg.startHut,
      resolvedLeg.leg.destinationHut,
    );
    final sb = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="utf-8"?>')
      ..writeln(
        '<gpx version="1.1" creator="ViaMontana" xmlns="$_gpxNs" '
        'xmlns:xsi="$_xsiNs" xsi:schemaLocation="$_gpxSchemaLocation">',
      )
      ..writeln('  <metadata>')
      ..writeln(
        '    <name>${_escapeXml('${resolvedLeg.stageLabel}: $routeTitle')}</name>',
      )
      ..writeln(
        '    <desc>${_escapeXml(_legDescription(resolvedLeg, trip, loc))}</desc>',
      )
      ..writeln('    <time>$timestamp</time>')
      ..writeln('  </metadata>');

    _writeWaypoint(
      sb,
      StopWaypoint(
        name: resolvedLeg.leg.startHut,
        lat: resolvedLeg.startPoint.latitude,
        lon: resolvedLeg.startPoint.longitude,
        altitudeM: resolvedLeg.startAltitudeM,
        isPtStop: resolvedLeg.startIsPt,
      ),
      loc,
    );
    _writeWaypoint(
      sb,
      StopWaypoint(
        name: resolvedLeg.leg.destinationHut,
        lat: resolvedLeg.endPoint.latitude,
        lon: resolvedLeg.endPoint.longitude,
        altitudeM: resolvedLeg.endAltitudeM,
        isPtStop: resolvedLeg.endIsPt,
      ),
      loc,
    );
    _writeTrack(sb, resolvedLeg, trip, loc);
    sb.writeln('</gpx>');
    return Uint8List.fromList(utf8.encode(sb.toString()));
  }

  Uint8List buildOverallGpx(
    ResolvedTrip trip, {
    DateTime? generatedAt,
    AppLocalizations? l10n,
  }) {
    final loc = l10n ?? lookupAppLocalizations(const Locale('en'));
    final timestamp = _formatIsoUtc(generatedAt ?? DateTime.now());
    final desc = loc.gpxOverallDescription(
      loc.stagesCount(trip.legs.length),
      loc.formatDurationLocalized(trip.totalDurationH),
      loc.fitnessLabel(trip.fitnessLevel),
      trip.totalDistanceKm.toStringAsFixed(1),
      trip.totalAscentM.round().toString(),
      trip.totalDescentM.round().toString(),
      loc.difficultyLabelWithSac(trip.maxHikingCategory),
    );

    final sb = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="utf-8"?>')
      ..writeln(
        '<gpx version="1.1" creator="ViaMontana" xmlns="$_gpxNs" '
        'xmlns:xsi="$_xsiNs" xsi:schemaLocation="$_gpxSchemaLocation">',
      )
      ..writeln('  <metadata>')
      ..writeln('    <name>${_escapeXml('ViaMontana: ${trip.title}')}</name>')
      ..writeln('    <desc>${_escapeXml(desc)}</desc>')
      ..writeln('    <time>$timestamp</time>')
      ..writeln('  </metadata>');

    for (final wp in trip.waypoints) {
      _writeWaypoint(sb, wp, loc);
    }
    for (final rl in trip.legs) {
      _writeTrack(sb, rl, trip, loc);
    }
    sb.writeln('</gpx>');
    return Uint8List.fromList(utf8.encode(sb.toString()));
  }

  String legGpxFilename(ResolvedLeg resolvedLeg) {
    final startSlug =
        slugifyFilenamePart(resolvedLeg.leg.startHut, maxLen: 24);
    final endSlug =
        slugifyFilenamePart(resolvedLeg.leg.destinationHut, maxLen: 24);
    return '${resolvedLeg.filePrefix}_${startSlug}_to_$endSlug.gpx';
  }

  ExportedFile buildGpxZip(
    ResolvedTrip trip, {
    DateTime? generatedAt,
    AppLocalizations? l10n,
  }) {
    final loc = l10n ?? lookupAppLocalizations(const Locale('en'));
    final now = generatedAt ?? DateTime.now();
    final archive = Archive();

    final overallBytes = buildOverallGpx(trip, generatedAt: now, l10n: loc);
    archive.addFile(
      ArchiveFile('00_overall_trip.gpx', overallBytes.length, overallBytes),
    );
    for (final rl in trip.legs) {
      final legBytes = buildLegGpx(rl, trip, generatedAt: now, l10n: loc);
      archive.addFile(
        ArchiveFile(legGpxFilename(rl), legBytes.length, legBytes),
      );
    }

    final zipBytes = ZipEncoder().encodeBytes(archive);
    final filename = '${buildExportBasename(trip)}_gpx.zip';
    return ExportedFile(
      bytes: Uint8List.fromList(zipBytes),
      filename: filename,
      mimeType: 'application/zip',
    );
  }
}
