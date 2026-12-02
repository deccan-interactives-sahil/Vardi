import 'dart:math' as math;
import 'dart:ui';

import '../../core/catalog.dart';

const routeSlow = Color(0xfff06868);
const routeCruise = Color(0xff65d98a);
const routeFast = Color(0xff559cff);
const routeUnknown = Color(0xff9ca3af);

class SpeedScale {
  const SpeedScale(this.low, this.mid, this.high);
  factory SpeedScale.forRun({required bool benchmark, double? target}) =>
      benchmark && target != null && target.isFinite && target > 0
      ? SpeedScale(target * .65, target, target * 1.35)
      : const SpeedScale(6, 12, 18);
  final double low, mid, high;

  Color color(double? kmh) {
    if (kmh == null || !kmh.isFinite || kmh < 0) return routeUnknown;
    return kmh <= mid
        ? Color.lerp(
            routeSlow,
            routeCruise,
            ((kmh - low) / (mid - low)).clamp(0, 1),
          )!
        : Color.lerp(
            routeCruise,
            routeFast,
            ((kmh - mid) / (high - mid)).clamp(0, 1),
          )!;
  }

  Color between(double? a, double? b, double t) => a == null || b == null
      ? Color.lerp(color(a), color(b), t)!
      : color(a + (b - a) * t);
}

class RouteObservation {
  const RouteObservation(this.position, this.speed, this.weak);
  final Offset position;
  final double? speed;
  final bool weak;
}

/// Interpolating cubic B-spline in Bézier form. Each span uses an open
/// clamped knot vector. Adjacent spans share a knot and a chord-length
/// tangent, except at preserved corners where both handles collapse.
class RouteSpan {
  const RouteSpan(this.start, this.end, this.handleA, this.handleB);
  final RouteObservation start, end;
  final Offset handleA, handleB;
  bool get weak => end.weak;

  Offset at(double t) {
    final s = 1 - t;
    return start.position * (s * s * s) +
        handleA * (3 * s * s * t) +
        handleB * (3 * s * t * t) +
        end.position * (t * t * t);
  }
}

class RouteGeometry {
  const RouteGeometry(this.sections, this.bounds, this.start, this.end);
  final List<List<RouteSpan>> sections;
  final Rect? bounds;
  final Offset? start, end;

  factory RouteGeometry.fromRows(List<Json> rows) {
    const metresPerDegree = 111195.08;
    double? originLat, originLon;
    var scaleX = metresPerDegree;
    final runs = <List<RouteObservation>>[];
    var current = <RouteObservation>[];
    Rect? bounds;
    for (final row in rows) {
      final lat = number(row['la']), lon = number(row['lo']);
      if (lat == null || lon == null || lat.abs() > 90 || lon.abs() > 180) {
        current = [];
        continue;
      }
      if (originLat == null) {
        originLat = lat;
        originLon = lon;
        scaleX *= math.cos(lat * math.pi / 180).abs().clamp(.000001, 1);
      }
      final position = Offset(
        ((lon - originLon! + 540) % 360 - 180) * scaleX,
        (originLat - lat) * metresPerDegree,
      );
      final speed = number(row['spd']);
      final point = RouteObservation(
        position,
        speed != null && speed >= 0 ? speed : null,
        row['weak'] == true,
      );
      final pixel = Rect.fromPoints(position, position);
      bounds = bounds?.expandToInclude(pixel) ?? pixel;
      if (row['gap'] == true) current = [];
      if (current.isEmpty) runs.add(current);
      if (current.isNotEmpty &&
          (current.last.position - position).distance < .035) {
        // Coalesce consecutive observations at one location without erasing
        // a weak-signal boundary or the actual first and last position.
        if (current.length == 1) {
          if (current.first.position != position) current.add(point);
        } else {
          current[current.length - 1] = RouteObservation(
            position,
            point.speed,
            point.weak || current.last.weak,
          );
        }
        continue;
      }
      current.add(point);
    }

    List<RouteSpan> fit(List<RouteObservation> points) {
      Offset direction(int index) {
        if (index == 0 || index == points.length - 1) return Offset.zero;
        final a = points[index].position - points[index - 1].position;
        final b = points[index + 1].position - points[index].position;
        final lenA = a.distance, lenB = b.distance;
        if (lenA < .035 || lenB < .035) return Offset.zero;
        final av = a / lenA, bv = b / lenB;
        final dot = av.dx * bv.dx + av.dy * bv.dy;
        if (dot < .55 || points[index].weak || points[index + 1].weak)
          return Offset.zero;
        final tangent = av * lenB + bv * lenA;
        return tangent /
            tangent.distance *
            math.min(2.2, math.min(lenA, lenB) * .28);
      }

      final tangents = List.generate(points.length, direction);
      return [
        for (var i = 1; i < points.length; i++)
          if (points[i - 1].position != points[i].position)
            RouteSpan(
              points[i - 1],
              points[i],
              points[i - 1].position + tangents[i - 1],
              points[i].position - tangents[i],
            ),
      ];
    }

    return RouteGeometry(
      [for (final run in runs) fit(run)],
      bounds,
      runs.firstOrNull?.first.position,
      runs.lastOrNull?.last.position,
    );
  }
}
