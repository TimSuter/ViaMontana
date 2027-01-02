import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:viamontana_app/models/models.dart';

void main() {
  test('encodePolyline matches canonical Google Encoded Polyline example', () {
    final pts = [
      const LatLng(38.5, -120.2),
      const LatLng(40.7, -120.95),
      const LatLng(43.252, -126.453),
    ];
    final encoded = encodePolyline(pts);
    expect(encoded, '_p~iF~ps|U_ulLnnqC_mqNvxq`@');
  });

  test('encodePolyline and decodePolyline round-trip Swiss route accurately', () {
    const original =
        r'yz`}G_skw@OwA{DvDeB_AaT`@eFxBoQh@mC~EiGbFeChH{HnKaNrNuLnIKfBwL}@cOwFcGT{@{AsFoAuG`CmL_DmUzFkK~GAjIjChFgAjA';
    final decoded = decodePolyline(original);
    expect(decoded.length, 26);

    final reencoded = encodePolyline(decoded);
    expect(reencoded, original);
  });

  test('reversePolyline reverses point order and double-reverse is identity', () {
    const original =
        r'yz`}G_skw@OwA{DvDeB_AaT`@eFxBoQh@mC~EiGbFeChH{HnKaNrNuLnIKfBwL}@cOwFcGT{@{AsFoAuG`CmL_DmUzFkK~GAjIjChFgAjA';
    final originalPts = decodePolyline(original);
    final reversed = reversePolyline(original);
    final reversedPts = decodePolyline(reversed);

    expect(reversedPts.length, originalPts.length);
    expect(reversedPts.first.latitude, closeTo(originalPts.last.latitude, 1e-5));
    expect(
      reversedPts.first.longitude,
      closeTo(originalPts.last.longitude, 1e-5),
    );
    expect(reversedPts.last.latitude, closeTo(originalPts.first.latitude, 1e-5));
    expect(
      reversedPts.last.longitude,
      closeTo(originalPts.first.longitude, 1e-5),
    );

    expect(reversePolyline(reversed), original);
  });

  test('scaleDurationH rounds to 3 decimals matching Python planner', () {
    expect(scaleDurationH(3.333, FitnessLevel.standard), 3.333);
    expect(scaleDurationH(2.0, FitnessLevel.leisurely), 2.6);
    expect(scaleDurationH(2.0, FitnessLevel.fast), 1.5);
    expect(scaleDurationH(3.7, FitnessLevel.fit), 3.145);
  });
}
