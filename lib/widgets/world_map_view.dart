import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/country_language.dart';
import '../theme/coser_theme.dart';

/// Interactive vector world map rendered from Natural Earth 110m polygons +
/// microstate/island markers. Supports pan, pinch-to-zoom, and 1-tap selection
/// of all ISO 3166-1 countries/territories offline, even on Android 10 devices.
class WorldMapView extends StatefulWidget {
  const WorldMapView({
    super.key,
    required this.polygons,
    required this.countries,
    required this.onCountrySelected,
    this.selectedCountryIso2,
    this.compact = false,
  });

  final List<WorldMapPolygon> polygons;
  final List<CountryRecord> countries;
  final String? selectedCountryIso2;
  final ValueChanged<CountryRecord> onCountrySelected;
  final bool compact;

  @override
  State<WorldMapView> createState() => _WorldMapViewState();
}

class _WorldMapViewState extends State<WorldMapView> {
  final TransformationController _transformController =
      TransformationController();

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _handleTap(TapUpDetails details, Size mapSize) {
    final local = details.localPosition;
    final lon = (local.dx / mapSize.width) * 360.0 - 180.0;
    final lat = 90.0 - (local.dy / mapSize.height) * 180.0;

    // 1. Exact point-in-polygon hit test across Natural Earth polygons.
    for (final feature in widget.polygons) {
      for (final ring in feature.rings) {
        if (_pointInPolygon(lon, lat, ring)) {
          final match = _findCountry(feature.iso2);
          if (match != null) {
            widget.onCountrySelected(match);
            return;
          }
        }
      }
    }

    // 2. Proximity hit test for small islands & microstates (within ~4.5 deg).
    CountryRecord? nearest;
    double bestDistSq = 4.5 * 4.5;
    for (final country in widget.countries) {
      final dx = country.lon - lon;
      final dy = country.lat - lat;
      final distSq = dx * dx + dy * dy;
      if (distSq < bestDistSq) {
        bestDistSq = distSq;
        nearest = country;
      }
    }
    if (nearest != null) {
      widget.onCountrySelected(nearest);
    }
  }

  CountryRecord? _findCountry(String iso2) {
    for (final c in widget.countries) {
      if (c.iso2 == iso2) return c;
    }
    return null;
  }

  static bool _pointInPolygon(double x, double y, List<List<double>> ring) {
    bool inside = false;
    for (int i = 0, j = ring.length - 1; i < ring.length; j = i++) {
      final xi = ring[i][0];
      final yi = ring[i][1];
      final xj = ring[j][0];
      final yj = ring[j][1];
      final intersect =
          ((yi > y) != (yj > y)) &&
          (x < (xj - xi) * (y - yi) / ((yj - yi) == 0 ? 1e-9 : (yj - yi)) + xi);
      if (intersect) inside = !inside;
    }
    return inside;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 360.0;
        final height = widget.compact
            ? math.min(constraints.maxHeight, 140.0)
            : math.max(220.0, width * 0.52);
        final mapSize = Size(width, height);

        final painter = CustomPaint(
          size: mapSize,
          painter: _WorldMapPainter(
            polygons: widget.polygons,
            countries: widget.countries,
            selectedIso2: widget.selectedCountryIso2,
          ),
        );

        if (widget.compact) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              color: const Color(0xFFEAF2F8),
              child: SizedBox(
                width: mapSize.width,
                height: mapSize.height,
                child: painter,
              ),
            ),
          );
        }

        return ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFFEAF2F8),
              border: Border.all(color: CoserColors.borderSubtle),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Stack(
              children: <Widget>[
                InteractiveViewer(
                  transformationController: _transformController,
                  minScale: 1.0,
                  maxScale: 8.0,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (details) => _handleTap(details, mapSize),
                    child: SizedBox(
                      width: mapSize.width,
                      height: mapSize.height,
                      child: painter,
                    ),
                  ),
                ),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: Material(
                    color: CoserColors.surfaceWhite.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(10),
                    child: IconButton(
                      tooltip: 'Resetează zoom-ul hărții',
                      icon: const Icon(Icons.my_location, size: 20),
                      color: CoserColors.navy,
                      onPressed: () {
                        _transformController.value = Matrix4.identity();
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _WorldMapPainter extends CustomPainter {
  const _WorldMapPainter({
    required this.polygons,
    required this.countries,
    this.selectedIso2,
  });

  final List<WorldMapPolygon> polygons;
  final List<CountryRecord> countries;
  final String? selectedIso2;

  @override
  void paint(Canvas canvas, Size size) {
    final landFill = Paint()
      ..color = CoserColors.surfaceWhite
      ..style = PaintingStyle.fill;

    final selectedFill = Paint()
      ..color = CoserColors.emergencyRed
      ..style = PaintingStyle.fill;

    final borderPaint = Paint()
      ..color = const Color(0xFF94A3B8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6;

    final selectedBorderPaint = Paint()
      ..color = const Color(0xFF991B1B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    final graticulePaint = Paint()
      ..color = const Color(0xFFCBD5E1).withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.4;

    // Subtle equirectangular graticule
    for (int lat = -60; lat <= 60; lat += 30) {
      final y = (90.0 - lat) / 180.0 * size.height;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), graticulePaint);
    }
    for (int lon = -120; lon <= 120; lon += 60) {
      final x = (lon + 180.0) / 360.0 * size.width;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), graticulePaint);
    }

    for (final feature in polygons) {
      final isSelected = feature.iso2 == selectedIso2;
      final path = Path();
      for (final ring in feature.rings) {
        if (ring.length < 3) continue;
        final firstX = (ring[0][0] + 180.0) / 360.0 * size.width;
        final firstY = (90.0 - ring[0][1]) / 180.0 * size.height;
        path.moveTo(firstX, firstY);
        for (int i = 1; i < ring.length; i++) {
          final x = (ring[i][0] + 180.0) / 360.0 * size.width;
          final y = (90.0 - ring[i][1]) / 180.0 * size.height;
          path.lineTo(x, y);
        }
        path.close();
      }
      canvas.drawPath(path, isSelected ? selectedFill : landFill);
      canvas.drawPath(path, isSelected ? selectedBorderPaint : borderPaint);
    }

    // Draw subtle markers for microstates & island territories without 110m polygons
    final microPaint = Paint()
      ..color = CoserColors.teal.withValues(alpha: 0.65)
      ..style = PaintingStyle.fill;
    final selectedMarkerPaint = Paint()
      ..color = CoserColors.emergencyRed
      ..style = PaintingStyle.fill;
    final haloPaint = Paint()
      ..color = CoserColors.surfaceWhite
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;

    for (final c in countries) {
      if (!c.hasPolygon && (c.lon != 0 || c.lat != 0)) {
        final x = (c.lon + 180.0) / 360.0 * size.width;
        final y = (90.0 - c.lat) / 180.0 * size.height;
        final isSel = c.iso2 == selectedIso2;
        canvas.drawCircle(
          Offset(x, y),
          isSel ? 4.5 : 1.6,
          isSel ? selectedMarkerPaint : microPaint,
        );
        if (isSel) {
          canvas.drawCircle(Offset(x, y), 4.5, haloPaint);
        }
      } else if (c.iso2 == selectedIso2) {
        final x = (c.lon + 180.0) / 360.0 * size.width;
        final y = (90.0 - c.lat) / 180.0 * size.height;
        canvas.drawCircle(Offset(x, y), 4.0, selectedMarkerPaint);
        canvas.drawCircle(Offset(x, y), 4.0, haloPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WorldMapPainter oldDelegate) {
    return oldDelegate.selectedIso2 != selectedIso2 ||
        oldDelegate.polygons.length != polygons.length;
  }
}
