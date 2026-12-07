import 'dart:math' as math;
import 'dart:ui' show PointMode;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/map_anchor.dart';
import '../models/map_target.dart';
import '../models/map_transform_state.dart';
import '../utils/angle_utils.dart';
import '../utils/app_constants.dart';

class MapOverlayPainter extends CustomPainter {
  final Size imageSize;
  final MapTransformState transformState;
  final Size viewportSize;

  final List<MapAnchor> anchors;
  final List<MapTarget> targets;
  final MapAnchor? pendingAnchor;
  final Set<String> activeAnchorIds;
  final List<Offset> trackImagePoints;
  final int trackVersion;
  final List<(int number, Offset imagePoint)> waypointImagePoints;
  final int waypointsVersion;

  final Offset? currentUserImagePoint;
  final Offset? activeTargetImagePoint;

  final double? previewDistanceMeters;
  final double? previewBearingDegrees;
  final List<Offset> routeImagePoints;
  final double? routeDistanceMeters;
  final int routeVersion;
  final double? heading;
  final bool isGpsActive;
  final double mapRotation;
  final double magneticDeclination;

  /// Метров на один экранный пиксель. Нужно для кругов расстояния.
  /// Если null — круги не рисуются.
  final double? metersPerScreenPixel;

  /// Пиксели загруженного GPX-трека. Рисуется стрелками.
  final List<Offset> loadedTrackImagePoints;
  final int loadedTrackVersion;

  /// Цвет загруженного трека (ARGB int).
  final int loadedTrackColor;

  /// Стиль линии активного трека: 0 — сплошная, 1 — пунктир, 2 — точки, 3 — стрелки.
  final int trackLineStyle;

  /// Цвет активного трека (ARGB int).
  final int trackColor;

  /// Стиль линии загруженного трека.
  final int loadedTrackLineStyle;

  /// Множитель толщины всех линий на карте.
  final double mapLineScale;

  /// Экранная позиция прицела. Центр кругов расстояния.
  final Offset? crosshairScreenPoint;

  const MapOverlayPainter({
    required this.imageSize,
    required this.transformState,
    required this.viewportSize,
    required this.anchors,
    required this.targets,
    this.pendingAnchor,
    this.activeAnchorIds = const {},
    this.trackImagePoints = const [],
    this.trackVersion = 0,
    this.waypointImagePoints = const [],
    this.waypointsVersion = 0,
    this.currentUserImagePoint,
    this.activeTargetImagePoint,
    this.previewDistanceMeters,
    this.previewBearingDegrees,
    this.routeImagePoints = const [],
    this.routeDistanceMeters,
    this.routeVersion = 0,
    this.heading,
    this.isGpsActive = false,
    this.mapRotation = 0.0,
    this.magneticDeclination = 0.0,
    this.metersPerScreenPixel,
    this.crosshairScreenPoint,
    this.loadedTrackImagePoints = const [],
    this.loadedTrackVersion = 0,
    this.loadedTrackColor = AppConstants.loadedTrackColorDefault,
    this.trackLineStyle = AppConstants.trackLineStyleDefault,
    this.trackColor = AppConstants.trackColorDefault,
    this.loadedTrackLineStyle = AppConstants.loadedTrackLineStyleDefault,
    this.mapLineScale = AppConstants.mapLineScaleDefault,
  });

  @override
  void paint(Canvas canvas, Size size) {
    _drawDistanceCircles(canvas);
    _drawLoadedTrack(canvas);
    _drawTrack(canvas);
    _drawWaypoints(canvas);

    for (final anchor in anchors) {
      final screen = imageToScreen(Offset(anchor.imageX, anchor.imageY));
      _drawAnchor(canvas, screen, anchor);
    }

    if (pendingAnchor != null) {
      final screen = imageToScreen(
        Offset(pendingAnchor!.imageX, pendingAnchor!.imageY),
      );
      _drawPendingAnchor(canvas, screen);
    }

    for (final target in targets) {
      final screen = imageToScreen(Offset(target.imageX, target.imageY));
      _drawTarget(canvas, screen, target.status);
    }

    if (currentUserImagePoint != null) {
      final screen = imageToScreen(currentUserImagePoint!);

      if (activeTargetImagePoint != null) {
        final targetScreen = imageToScreen(activeTargetImagePoint!);
        if (routeImagePoints.length >= 2) {
          _drawRoute(canvas, screen, targetScreen);
          if (routeDistanceMeters != null) {
            // В режиме маршрута BRouter на карте осознанно выводится только
            // оставшаяся длина пути по дорогам (без азимута): направление
            // задаёт линия трека, а азимут по прямой доступен на компасе.
            _drawRouteDistanceLabel(
              canvas,
              screen,
              targetScreen,
              routeDistanceMeters!,
            );
          }
        }
 else {
          _drawLine(canvas, screen, targetScreen);
          if (previewDistanceMeters != null && previewBearingDegrees != null) {
            _drawLabels(
              canvas,
              screen,
              targetScreen,
              previewDistanceMeters!,
              previewBearingDegrees!,
            );
          }
        }
      }
      _drawCurrentPosition(canvas, screen);
    }
  }

  Offset imageToScreen(Offset imagePoint) {
    final center = Offset(viewportSize.width / 2, viewportSize.height / 2);
    final local =
        imagePoint - Offset(imageSize.width / 2, imageSize.height / 2);
    final scaled = local * transformState.scale;
    final angle = transformState.rotationRadians;
    final cos = math.cos(angle);
    final sin = math.sin(angle);
    final rotated = Offset(
      scaled.dx * cos - scaled.dy * sin,
      scaled.dx * sin + scaled.dy * cos,
    );
    return center + transformState.translation + rotated;
  }

  void _drawAnchor(Canvas canvas, Offset screen, MapAnchor anchor) {
    final bool isActive = activeAnchorIds.contains(anchor.id);
    final Color baseColor = isActive ? Colors.green : Colors.purple;

    final paint = Paint()
      ..color = baseColor
      ..style = PaintingStyle.fill;

    final borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    canvas.drawCircle(screen, 10, borderPaint);
    canvas.drawCircle(
      screen,
      10,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );

    final linePaint = Paint()
      ..color = baseColor
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    canvas.drawLine(
      screen + const Offset(-5, 0),
      screen + const Offset(5, 0),
      linePaint,
    );
    canvas.drawLine(
      screen + const Offset(0, -8),
      screen + const Offset(0, 5),
      linePaint,
    );

    final path = Path()
      ..moveTo(screen.dx - 5, screen.dy + 5)
      ..lineTo(screen.dx, screen.dy + 10)
      ..lineTo(screen.dx + 5, screen.dy + 5);
    canvas.drawPath(path, linePaint);
  }

  /// Рисует взятые КП текущей сессии: оранжевый круг с галочкой и номером.
  void _drawWaypoints(Canvas canvas) {
    if (waypointImagePoints.isEmpty) return;

    final borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5;

    final fillPaint = Paint()
      ..color = Colors.orange.withAlpha(60)
      ..style = PaintingStyle.fill;

    final circlePaint = Paint()
      ..color = Colors.orange.shade800
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;

    final checkWhitePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final checkPaint = Paint()
      ..color = Colors.orange.shade900
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final (number, imgPt) in waypointImagePoints) {
      final screen = imageToScreen(imgPt);
      if (screen.dx < -40 ||
          screen.dx > viewportSize.width + 40 ||
          screen.dy < -40 ||
          screen.dy > viewportSize.height + 40) {
        continue;
      }

      const radius = 11.0;
      canvas.drawCircle(screen, radius, fillPaint);
      canvas.drawCircle(screen, radius, borderPaint);
      canvas.drawCircle(screen, radius, circlePaint);

      final checkPath = Path()
        ..moveTo(screen.dx - 5.0, screen.dy + 0.5)
        ..lineTo(screen.dx - 1.5, screen.dy + 4.5)
        ..lineTo(screen.dx + 5.5, screen.dy - 4.0);
      canvas.drawPath(checkPath, checkWhitePaint);
      canvas.drawPath(checkPath, checkPaint);

      final tp = TextPainter(
        text: TextSpan(
          text: 'КП$number',
          style: TextStyle(
            color: Colors.orange.shade900,
            fontSize: 13,
            fontWeight: FontWeight.bold,
            shadows: const [
              Shadow(color: Colors.white, blurRadius: 4),
              Shadow(color: Colors.white, blurRadius: 2),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      tp.paint(
        canvas,
        Offset(screen.dx + radius + 4, screen.dy - tp.height / 2),
      );
    }
  }

  /// Рисует трек без обрезки по viewport: все сегменты передаются
  /// в canvas.drawLine, Flutter сам отсекает невидимое при рендере.
  /// На больших треках (10k+ точек) это тратит немного CPU, но не
  /// оптимизировано осознанно: 3600 линий за кадр — норма для Flutter.
  /// Возвращаться — при реальных просадках.
  /// Рисует пунктирные круги расстояния вокруг прицела.
  /// Набор радиусов фиксированный, отображаются те, что влезают в вид.
  void _drawDistanceCircles(Canvas canvas) {
    final mpp = metersPerScreenPixel;
    final center = crosshairScreenPoint;
    if (mpp == null || mpp <= 0 || center == null) return;

    const radiiMeters = [
      1.0,
      2.0,
      5.0,
      10.0,
      20.0,
      50.0,
      100.0,
      200.0,
      500.0,
      1000.0,
      2000.0,
      5000.0,
      10000.0,
    ];
    final maxVisible =
        math.max(viewportSize.width, viewportSize.height) * 0.7;

    final circlePaint = Paint()
      ..color = Colors.black.withAlpha(180)
      ..strokeWidth = 2.0 * mapLineScale
      ..style = PaintingStyle.stroke;

    for (final radiusM in radiiMeters) {
      final radiusPx = radiusM / mpp;
      if (radiusPx < 30) continue;
      if (radiusPx > maxVisible) continue;
      if (_drawDashedCircle(canvas, center, radiusPx, circlePaint)) {
        _drawRadiusLabel(canvas, center, radiusPx, radiusM);
      }
    }
  }

  /// Рисует пунктирную окружность. Возвращает false, если окружность
  /// слишком мала и не может быть показана как пунктир (сегментов < 8).
  bool _drawDashedCircle(
    Canvas canvas,
    Offset center,
    double radius,
    Paint paint,
  ) {
    const dashLength = 20.0;
    const gapLength = 40.0;
    final circumference = 2 * math.pi * radius;
    final period = dashLength + gapLength;
    final segments = (circumference / period).round();
    if (segments < 8) return false;
    final segmentAngle = 2 * math.pi / segments;
    final dashAngle = segmentAngle * dashLength / period;
    final rect = Rect.fromCircle(center: center, radius: radius);
    for (int i = 0; i < segments; i++) {
      canvas.drawArc(
        rect,
        i * segmentAngle,
        dashAngle,
        false,
        paint,
      );
    }
    return true;
  }

  void _drawRadiusLabel(
    Canvas canvas,
    Offset center,
    double radiusPx,
    double radiusM,
  ) {
    final label = radiusM >= 1000
        ? '${(radiusM / 1000).toStringAsFixed(0)} км'
        : '${radiusM.toStringAsFixed(0)} м';

    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          color: Colors.black,
          fontSize: 16,
          fontWeight: FontWeight.bold,
          shadows: [
            Shadow(color: Colors.white, blurRadius: 6),
            Shadow(color: Colors.white, blurRadius: 4),
            Shadow(color: Colors.white, blurRadius: 2),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final pos = center + Offset(0, -radiusPx - tp.height / 2 - 8);
    tp.paint(canvas, pos - Offset(tp.width / 2, 0));
  }

  /// Рисует загруженный GPX-трек: стрелки по направлению движения.
  /// Стрелка может занимать несколько сегментов трека — длина стрелки
  /// и шаг между стрелками заданы в экранных пикселях.
  void _drawLoadedTrack(Canvas canvas) {
    if (loadedTrackImagePoints.length < 2) return;

    if (loadedTrackLineStyle != 3) {
      final paint = Paint()
        ..color = Color(loadedTrackColor)
        ..strokeWidth = 3.0 * mapLineScale
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      final path = Path();
      final first = imageToScreen(loadedTrackImagePoints.first);
      path.moveTo(first.dx, first.dy);
      for (int i = 1; i < loadedTrackImagePoints.length; i++) {
        final p = imageToScreen(loadedTrackImagePoints[i]);
        path.lineTo(p.dx, p.dy);
      }

      if (loadedTrackLineStyle == 0) {
        canvas.drawPath(path, paint);
      } else if (loadedTrackLineStyle == 1) {
        for (final metric in path.computeMetrics()) {
          double distance = 0.0;
          while (distance < metric.length) {
            final end = (distance + AppConstants.trackDashLength)
                .clamp(0.0, metric.length);
            canvas.drawPath(metric.extractPath(distance, end), paint);
            distance += AppConstants.trackDashLength + AppConstants.trackDashGap;
          }
        }
      } else if (loadedTrackLineStyle == 2) {
        for (final metric in path.computeMetrics()) {
          final offsets = <Offset>[];
          double distance = 0.0;
          while (distance < metric.length) {
            final tangent = metric.getTangentForOffset(distance);
            if (tangent != null) offsets.add(tangent.position);
            distance += AppConstants.trackDotStep;
          }
          canvas.drawPoints(PointMode.points, offsets, paint);
        }
      }
      return;
    }

    final paint = Paint()
      ..color = Color(loadedTrackColor)
      ..strokeWidth = 3.0 * mapLineScale
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    const stepPx = AppConstants.loadedTrackStepPx;
    const arrowLenPx = AppConstants.loadedTrackArrowLenPx;
    const headLen = AppConstants.loadedTrackArrowHeadLen;
    const headAngle = AppConstants.loadedTrackArrowHeadAngle;

    // sinceArrow — пройдено с начала последней стрелки или её конца.
    // Стартуем сразу со stepPx, чтобы первая стрелка нарисовалась в начале.
    double sinceArrow = stepPx;
    // arrowRemaining — сколько ещё осталось рисовать текущую стрелку.
    double arrowRemaining = 0.0;
    Offset? prevScreen;
    Offset? arrowDir;

    for (int i = 1; i < loadedTrackImagePoints.length; i++) {
      final p1 = imageToScreen(loadedTrackImagePoints[i - 1]);
      final p2 = imageToScreen(loadedTrackImagePoints[i]);
      final segLen = (p2 - p1).distance;
      if (segLen < 0.5) continue;

      final dir = (p2 - p1) / segLen;
      double cursor = 0.0;

      while (cursor < segLen) {
        if (arrowRemaining > 0) {
          final avail = segLen - cursor;
          final take = avail < arrowRemaining ? avail : arrowRemaining;
          final end = p1 + dir * (cursor + take);
          canvas.drawLine(prevScreen!, end, paint);
          prevScreen = end;
          arrowDir = dir;
          cursor += take;
          arrowRemaining -= take;
          if (arrowRemaining <= 0.001) {
            _drawArrowHead(canvas, end, arrowDir, headLen, headAngle, paint);
            arrowRemaining = 0.0;
          }
        } else {
          final avail = segLen - cursor;
          final need = stepPx - sinceArrow;
          if (avail < need) {
            sinceArrow += avail;
            cursor = segLen;
          } else {
            cursor += need;
            sinceArrow = 0.0;
            arrowRemaining = arrowLenPx;
            prevScreen = p1 + dir * cursor;
          }
        }
      }
    }
  }

  void _drawArrowHead(
    Canvas canvas,
    Offset tip,
    Offset? dir,
    double headLen,
    double headAngle,
    Paint paint,
  ) {
    if (dir == null) return;
    final cosA = math.cos(headAngle);
    final sinA = math.sin(headAngle);
    final backX = -dir.dx * headLen;
    final backY = -dir.dy * headLen;
    final leftX = backX * cosA - backY * sinA;
    final leftY = backX * sinA + backY * cosA;
    final rightX = backX * cosA + backY * sinA;
    final rightY = -backX * sinA + backY * cosA;
    canvas.drawLine(tip, tip + Offset(leftX, leftY), paint);
    canvas.drawLine(tip, tip + Offset(rightX, rightY), paint);
  }
  
  void _drawTrack(Canvas canvas) {
    if (trackImagePoints.length < 2) return;

    final trackPaint = Paint()
      ..color = Color(trackColor).withAlpha((255 * 0.8).round())
      ..strokeWidth = 6.0 * mapLineScale
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    if (trackLineStyle == 0) {
      final path = Path();
      final first = imageToScreen(trackImagePoints.first);
      path.moveTo(first.dx, first.dy);
      for (int i = 1; i < trackImagePoints.length; i++) {
        final p = imageToScreen(trackImagePoints[i]);
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, trackPaint);
      return;
    }

    if (trackLineStyle == 3) {
      final linePaint = Paint()
        ..color = Color(trackColor).withAlpha((255 * 0.8).round())
        ..strokeWidth = 3.0 * mapLineScale
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final arrowPaint = Paint()
        ..color = Color(trackColor)
        ..style = PaintingStyle.fill;

      final path = Path();
      final first = imageToScreen(trackImagePoints.first);
      path.moveTo(first.dx, first.dy);
      for (int i = 1; i < trackImagePoints.length; i++) {
        final p = imageToScreen(trackImagePoints[i]);
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, linePaint);

      for (final metric in path.computeMetrics()) {
        double distance = AppConstants.trackArrowStepPx;
        while (distance < metric.length) {
          final tangent = metric.getTangentForOffset(distance);
          if (tangent != null) {
            final dir = tangent.vector;
            final tip = tangent.position;
            final backX = -dir.dx * AppConstants.trackArrowHeadLen;
            final backY = -dir.dy * AppConstants.trackArrowHeadLen;
            final cosA = math.cos(AppConstants.trackArrowHeadAngle);
            final sinA = math.sin(AppConstants.trackArrowHeadAngle);
            final leftX = backX * cosA - backY * sinA;
            final leftY = backX * sinA + backY * cosA;
            final rightX = backX * cosA + backY * sinA;
            final rightY = -backX * sinA + backY * cosA;
            final arrowPath = Path()
              ..moveTo(tip.dx, tip.dy)
              ..lineTo(tip.dx + leftX, tip.dy + leftY)
              ..lineTo(tip.dx + rightX, tip.dy + rightY)
              ..close();
            canvas.drawPath(arrowPath, arrowPaint);
          }
          distance += AppConstants.trackArrowStepPx;
        }
      }
      return;
    }

    final path = Path();
    final first = imageToScreen(trackImagePoints.first);
    path.moveTo(first.dx, first.dy);
    for (int i = 1; i < trackImagePoints.length; i++) {
      final p = imageToScreen(trackImagePoints[i]);
      path.lineTo(p.dx, p.dy);
    }

    for (final metric in path.computeMetrics()) {
      if (trackLineStyle == 1) {
        double distance = 0.0;
        while (distance < metric.length) {
          final end = (distance + AppConstants.trackDashLength).clamp(0.0, metric.length);
          canvas.drawPath(metric.extractPath(distance, end), trackPaint);
          distance += AppConstants.trackDashLength + AppConstants.trackDashGap;
        }
      } else if (trackLineStyle == 2) {
        final offsets = <Offset>[];
        double distance = 0.0;
        while (distance < metric.length) {
          final tangent = metric.getTangentForOffset(distance);
          if (tangent != null) offsets.add(tangent.position);
          distance += AppConstants.trackDotStep;
        }
        canvas.drawPoints(PointMode.points, offsets, trackPaint);
      }
    }
  }

  void _drawPendingAnchor(Canvas canvas, Offset screen) {
    final borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    final circlePaint = Paint()
      ..color = Colors.yellow
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    canvas.drawCircle(screen, 10, borderPaint);
    canvas.drawCircle(screen, 10, circlePaint);

    final linePaint = Paint()
      ..color = Colors.yellow
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    canvas.drawLine(
      screen + const Offset(-5, 0),
      screen + const Offset(5, 0),
      linePaint,
    );
    canvas.drawLine(
      screen + const Offset(0, -8),
      screen + const Offset(0, 5),
      linePaint,
    );
  }

  void _drawCurrentPosition(Canvas canvas, Offset screen) {
    final shapeScale = 1.0 + (mapLineScale - 1.0) * 0.5;

    final outlinePaint = Paint()
      ..color = Colors.red
      ..strokeWidth = 4.0 * mapLineScale
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;

    final innerShadowPaint = Paint()
      ..color = Colors.black.withAlpha((255 * 0.5).round())
      ..strokeWidth = 1.5 * mapLineScale
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;

    if (!isGpsActive) {
      canvas.drawCircle(screen, 12 * shapeScale, innerShadowPaint);
      canvas.drawCircle(screen, 12 * shapeScale, outlinePaint);
      return;
    }

    final path = Path()
      ..moveTo(0, -30 * shapeScale)
      ..lineTo(15 * shapeScale, 15 * shapeScale)
      ..lineTo(0, 10 * shapeScale)
      ..lineTo(-15 * shapeScale, 15 * shapeScale)
      ..close();

    canvas.save();
    canvas.translate(screen.dx, screen.dy);

    final magneticHeadingRad = (heading ?? 0) * (math.pi / 180);
    final angleFromNorth =
        magneticHeadingRad + (transformState.rotationRadians - mapRotation);
    canvas.rotate(angleFromNorth);
    canvas.drawPath(path, innerShadowPaint);
    canvas.drawPath(path, outlinePaint);
    canvas.restore();
  }

  void _drawTarget(Canvas canvas, Offset screen, MapTargetStatus status) {
    final color = switch (status) {
      MapTargetStatus.planned => Colors.yellow,
      MapTargetStatus.active => Colors.red,
      MapTargetStatus.passed => Colors.green,
    };

    final staffPaint = Paint()
      ..color = Colors.black87
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    final flagPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final flagBorder = Paint()
      ..color = Colors.black54
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    canvas.drawLine(screen, screen + const Offset(0, -28), staffPaint);

    final flag = Path()
      ..moveTo(screen.dx, screen.dy - 28)
      ..lineTo(screen.dx + 14, screen.dy - 22)
      ..lineTo(screen.dx, screen.dy - 16)
      ..close();

    canvas.drawPath(flag, flagPaint);
    canvas.drawPath(flag, flagBorder);
  }

  void _drawLine(Canvas canvas, Offset from, Offset to) {
    _drawTargetDashedPath(canvas, [from, to]);
  }

  void _drawRoute(Canvas canvas, Offset userScreen, Offset targetScreen) {
    final screenPoints = <Offset>[
      userScreen,
      ...routeImagePoints.map(imageToScreen),
      targetScreen,
    ];
    _drawTargetDashedPath(canvas, screenPoints);
  }

  void _drawTargetDashedPath(Canvas canvas, List<Offset> screenPoints) {
    if (screenPoints.length < 2) return;

    final backgroundPaint = Paint()
      ..color = Colors.white.withAlpha(235)
      ..strokeWidth = 8.5 * mapLineScale
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final paint = Paint()
      ..color = Colors.red.withAlpha(235)
      ..strokeWidth = 4.5 * mapLineScale
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final path = Path()..moveTo(screenPoints.first.dx, screenPoints.first.dy);
    for (int i = 1; i < screenPoints.length; i++) {
      path.lineTo(screenPoints[i].dx, screenPoints[i].dy);
    }

    const dashLength = 14.0;
    const gapLength = 10.0;

    for (final metric in path.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + dashLength, metric.length);
        final segment = metric.extractPath(distance, end);
        canvas.drawPath(segment, backgroundPaint);
        canvas.drawPath(segment, paint);
        distance += dashLength + gapLength;
      }
    }
  }

  void _drawRouteDistanceLabel(
    Canvas canvas,
    Offset from,
    Offset to,
    double distanceMeters,
  ) {
    final distText = distanceMeters >= 1000
        ? '${(distanceMeters / 1000).toStringAsFixed(2)} km'
        : '${distanceMeters.round()} m';
    final color = _overlayTextColor();
    final distTp = _buildLabelTextPainter(distText, color);

    const padH = 10.0;
    const padV = 4.0;
    const labelOffset = 48.0;
    const flagRightExtent = 14.0;

    final halfW = distTp.width / 2 + padH;
    final halfH = distTp.height / 2 + padV;

    final fitsAboveFlag =
        to.dy - labelOffset - halfH >= 0 &&
        to.dy <= viewportSize.height &&
        to.dx - halfW >= 0 &&
        to.dx + math.max(halfW, flagRightExtent) <= viewportSize.width;

    if (fitsAboveFlag) {
      _drawPreparedLabel(canvas, distTp, to + const Offset(0, -labelOffset));
      return;
    }

    final dir = (to - from);
    final len = dir.distance;
    if (len < 1e-3) return;
    final unit = dir / len;
    final behindCursor = from - unit * 48.0;
    final clampedPos = Offset(
      behindCursor.dx.clamp(halfW + 4.0, viewportSize.width - halfW - 4.0),
      behindCursor.dy.clamp(halfH + 4.0, viewportSize.height - halfH - 4.0),
    );

    _drawPreparedLabel(canvas, distTp, clampedPos);
  }

  /// Цвет текста — как в индикаторе расстояния до курсора.
  /// Зависит от количества якорей: 3+ — зелёный, 2 активных — оранжевый,
  /// иначе красный.
  Color _overlayTextColor() {
    final total = anchors.length;
    final used = activeAnchorIds.length;
    if (total >= 3) return Colors.green.shade900;
    if (total == 2 && used == 2) return Colors.orange.shade900;
    return Colors.red.shade900;
  }

  void _drawLabels(
    Canvas canvas,
    Offset from,
    Offset to,
    double distanceMeters,
    double bearingDegrees,
  ) {
    final distText = distanceMeters >= 1000
        ? '${(distanceMeters / 1000).toStringAsFixed(2)} km'
        : '${distanceMeters.round()} m';
    final bearText = formatBearing(bearingDegrees);
    final color = _overlayTextColor();

    final distTp = _buildLabelTextPainter(distText, color);
    final bearTp = _buildLabelTextPainter(bearText, color);

    const padH = 10.0;
    const padV = 4.0;
    const topOffset = 82.0;
    const bottomOffset = 48.0;
    const flagRightExtent = 14.0;

    final maxHalfW = math.max(distTp.width, bearTp.width) / 2 + padH;
    final halfH = distTp.height / 2 + padV;

    final fitsAboveFlag =
        to.dy - topOffset - halfH >= 0 &&
        to.dy <= viewportSize.height &&
        to.dx - maxHalfW >= 0 &&
        to.dx + math.max(maxHalfW, flagRightExtent) <= viewportSize.width;

    if (fitsAboveFlag) {
      _drawPreparedLabel(canvas, distTp, to + const Offset(0, -topOffset));
      _drawPreparedLabel(canvas, bearTp, to + const Offset(0, -bottomOffset));
      return;
    }

    final dir = (to - from);
    final len = dir.distance;
    if (len < 1e-3) return;
    final unit = dir / len;
    final behindCursor = from - unit * 56.0;
    final clampedPos = Offset(
      behindCursor.dx.clamp(maxHalfW + 4.0, viewportSize.width - maxHalfW - 4.0),
      behindCursor.dy.clamp(halfH + 22.0, viewportSize.height - halfH - 22.0),
    );

    _drawPreparedLabel(canvas, distTp, clampedPos + const Offset(0, -18));
    _drawPreparedLabel(canvas, bearTp, clampedPos + const Offset(0, 18));
  }

  TextPainter _buildLabelTextPainter(String text, Color color) {
    return TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  /// Рисует текст в белой полупрозрачной плашке с овальными краями.
  void _drawPreparedLabel(
    Canvas canvas,
    TextPainter tp,
    Offset position,
  ) {
    const padH = 10.0;
    const padV = 4.0;
    final rect = Rect.fromCenter(
      center: position,
      width: tp.width + padH * 2,
      height: tp.height + padV * 2,
    );

    final bgPaint = Paint()
      ..color = Colors.white.withAlpha(180)
      ..style = PaintingStyle.fill;
    // Овальные края: радиус равен половине высоты — форма капсулы.
    final rrect = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.height / 2),
    );
    canvas.drawRRect(rrect, bgPaint);

    tp.paint(canvas, position - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant MapOverlayPainter oldDelegate) {
    // Базовые размеры
    if (oldDelegate.imageSize != imageSize ||
        oldDelegate.viewportSize != viewportSize) {
      return true;
    }

    // Трансформация и навигация
    if (oldDelegate.transformState != transformState ||
        oldDelegate.heading != heading ||
        oldDelegate.mapRotation != mapRotation ||
        oldDelegate.magneticDeclination != magneticDeclination) {
      return true;
    }

    // Превью и состояние GPS
    if (oldDelegate.previewDistanceMeters != previewDistanceMeters ||
        oldDelegate.previewBearingDegrees != previewBearingDegrees ||
        oldDelegate.isGpsActive != isGpsActive) {
      return true;
    }

    if (oldDelegate.metersPerScreenPixel != metersPerScreenPixel ||
        oldDelegate.crosshairScreenPoint != crosshairScreenPoint) {
      return true;
    }

    // Текущая позиция и цель
    if (oldDelegate.currentUserImagePoint != currentUserImagePoint ||
        oldDelegate.activeTargetImagePoint != activeTargetImagePoint) {
      return true;
    }

    // Активные якоря
    if (!_setEquals(oldDelegate.activeAnchorIds, activeAnchorIds)) {
      return true;
    }

    // Pending-якорь: полное сравнение (Equatable).
    if (oldDelegate.pendingAnchor != pendingAnchor) {
      return true;
    }

    // Поэлементное сравнение списков. Модели наследуют Equatable,
    // поэтому listEquals даёт точный результат без эвристик.
    if (!listEquals(oldDelegate.anchors, anchors)) return true;
    if (!listEquals(oldDelegate.targets, targets)) return true;
    if (oldDelegate.trackVersion != trackVersion) return true;
    if (oldDelegate.waypointsVersion != waypointsVersion) return true;
    if (oldDelegate.loadedTrackVersion != loadedTrackVersion) return true;
    if (oldDelegate.routeVersion != routeVersion) return true;
    if (oldDelegate.routeDistanceMeters != routeDistanceMeters) return true;
    if (oldDelegate.loadedTrackColor != loadedTrackColor) {
      return true;
    }
    if (oldDelegate.trackLineStyle != trackLineStyle) {
      return true;
    }
    if (oldDelegate.trackColor != trackColor) {
      return true;
    }
    if (oldDelegate.loadedTrackLineStyle != loadedTrackLineStyle) {
      return true;
    }
    if (oldDelegate.mapLineScale != mapLineScale) {
      return true;
    }

    return false;
  }

  // Вспомогательный метод для сравнения Set
  bool _setEquals(Set<String> a, Set<String> b) {
    if (a.length != b.length) return false;
    for (final item in a) {
      if (!b.contains(item)) return false;
    }
    return true;
  }
}
