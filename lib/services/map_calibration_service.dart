// ignore_for_file: avoid_print
import '../utils/app_constants.dart';
import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import '../models/map_anchor.dart';
import '../models/geo_point.dart';
import '../utils/geo_utils.dart';
import 'affine_transform.dart';
import 'point_selector.dart';
import '../models/map_working_pair.dart';
import '../transforms/similarity_transform.dart';
import '../transforms/photo_sever_transform.dart';
export '../models/geo_point.dart';
export '../transforms/similarity_transform.dart';

enum CalibrationMode { affine, pairFarthest, pairNearest, photoSever }

class _AffineTransformerAdapter implements MapTransformer {
  final AffineTransform _affine;
  final List<MapAnchor> _selectedPoints;
  final double _rmse;
  final double _selfError;

  _AffineTransformerAdapter._({
    required AffineTransform affine,
    required List<MapAnchor> selectedPoints,
    required double rmse,
    required double selfError,
  }) : _affine = affine,
       _selectedPoints = selectedPoints,
       _rmse = rmse,
       _selfError = selfError;

  factory _AffineTransformerAdapter.fromAnchorsThreePoints(
    List<MapAnchor> anchors,
  ) {
    final selected = PointSelector.selectBestThreePoints(anchors);
    if (selected.length < 3) {
      throw ArgumentError('Could not find valid triangle');
    }
    final three = selected.take(3).toList();
    final affine = AffineTransform.fromPoints(
      three.map((a) => Offset(a.imageX, a.imageY)).toList(),
      three.map((a) => Offset(a.longitude, a.latitude)).toList(),
      weights: PointSelector.buildWeights(three.length),
    );
    final rmse = PointSelector.computeRmse(three, affine);
    final selfError = PointSelector.computeSelfError(three, affine);
    return _AffineTransformerAdapter._(
      affine: affine,
      selectedPoints: three,
      rmse: rmse,
      selfError: selfError,
    );
  }

  @override
  double? get metersPerImagePixel {
    if (_selectedPoints.isEmpty) return null;
    final p = _selectedPoints.first;
    final a = _affine.m[0];
    final d = _affine.m[3];
    final latRad = p.latitude * math.pi / 180;
    final dxMeters = a * AppConstants.metersPerDegreeLat * math.cos(latRad);
    final dyMeters = d * AppConstants.metersPerDegreeLat;
    return math.sqrt(dxMeters * dxMeters + dyMeters * dyMeters);
  }

  @override
  Offset imageToGeo(Offset imagePoint) => _affine.transform(imagePoint);
  @override
  Offset geoToImage(Offset geoPoint) => _affine.inverseTransform(geoPoint);
  @override
  double? get rmseMeters => _rmse;
  @override
  int get usedAnchorCount => _selectedPoints.length;
  @override
  double? get selfPointErrorMeters => _selfError;
}

class MapCalibrationService {
  List<MapAnchor> _anchors = [];
  MapTransformer? _currentTransform;
  CalibrationMode _mode = CalibrationMode.affine;
  final Set<String> _pinnedAnchorIds = {};
  bool _manualMode = false; // true, если пользователь хоть раз коснулся якоря

  /// Колбэк: ручной набор применён (якорь добавлен или удалён).
  /// Вызывается после перестроения трансформации.
  VoidCallback? onManualSetApplied;

  // ✅ Данные ФотоСевера для режима P
  double _psLineMeters = 0.0;
  double _psLinePixels = 0.0;
  double _psNorthAngle = 0.0;
  double _magneticDeclination = 0.0;

  void setMagneticDeclination(double declinationDegrees) {
    _magneticDeclination = declinationDegrees;
    // Перестроить трансформацию, если сейчас активен режим P
    if (_mode == CalibrationMode.photoSever) {
      _buildTransformFromAnchors();
    }
  }

  void updatePhotoSeverData({
    required double lineMeters,
    required double linePixels,
    required double northAngle,
  }) {
    _psLineMeters = lineMeters;
    _psLinePixels = linePixels;
    _psNorthAngle = northAngle;
    if (_mode == CalibrationMode.photoSever) {
      _buildTransformFromAnchors();
    }
  }

  int get usedAnchorCount {
    final t = _currentTransform;
    if (t != null) return t.usedAnchorCount;
    return 0;
  }

  int get totalAnchorCount => _anchors.length;

  double? get rmseMeters => _currentTransform?.rmseMeters;
  double? get selfPointErrorMeters => _currentTransform?.selfPointErrorMeters;
  double? get metersPerImagePixel => _currentTransform?.metersPerImagePixel;

  Set<String>? get activeAnchorIds {
    // В ручном режиме показываем все выбранные точки
    if (_manualMode) {
      return _pinnedAnchorIds.toSet();
    }

    final t = _currentTransform;
    if (t is _AffineTransformerAdapter) {
      return t._selectedPoints.map((a) => a.id).toSet();
    }

    // ✅ ИСПРАВЛЕНИЕ: Для двухточечных режимов (F и N) берем ID из SimilarityTransform
    if (t is SimilarityTransform) {
      return t.activeAnchorIds; // Возвращает {latestId, referenceId}
    }

    return null;
  }

  List<MapAnchor> get pinnedAnchors =>
      _anchors.where((a) => _pinnedAnchorIds.contains(a.id)).toList();

  String get calibrationModeLetter {
    // ✅ Режим P всегда показывается как 'P', независимо от _manualMode
    if (_mode == CalibrationMode.photoSever) {
      return 'P';
    }
    if (_manualMode) {
      return '${_pinnedAnchorIds.length}';
    }
    switch (_mode) {
      case CalibrationMode.affine:
        return 'A';
      case CalibrationMode.pairFarthest:
        return 'F';
      case CalibrationMode.pairNearest:
        return 'N';
      case CalibrationMode.photoSever:
        return 'P';
    }
  }

  void setCalibrationMode(CalibrationMode mode) {
    // При переключении в режим P закрепляем только последний добавленный якорь
    if (mode == CalibrationMode.photoSever) {
      // Очищаем все закреплённые точки
      _pinnedAnchorIds.clear();
      // Берём последний якорь из общего списка (если есть)
      if (_anchors.isNotEmpty) {
        _pinnedAnchorIds.add(_anchors.last.id);
      }
      // В режиме P всегда ручной режим (для отображения одного якоря)
      _manualMode = _pinnedAnchorIds.isNotEmpty;
    } else {
      // Для остальных режимов ручной режим выключен
      _manualMode = false;
    }
    _mode = mode;
    _buildTransformFromAnchors();
  }

  void enableManualMode() {
    _manualMode = true;
    _buildTransformFromAnchors();
  }

  CalibrationMode get currentMode => _mode;
  bool get isManualMode => _manualMode;

  /// Переключает состояние всех якорей в ручном режиме.
  /// Если все выключены -> включает все.
  /// Если все включены -> выключает все.
  /// Если часть включена -> ничего не делает.
  /// Возвращает true, если состояние изменилось.
  bool toggleAllAnchors(List<MapAnchor> allAnchors) {
    if (allAnchors.isEmpty) return false;

    final allIds = allAnchors.map((a) => a.id).toSet();
    final pinnedCount = _pinnedAnchorIds.length;

    if (pinnedCount == allAnchors.length) {
      // Все включены -> выключаем все, но ОСТАЕМСЯ в ручном режиме
      _pinnedAnchorIds.clear();
      _manualMode = true;
      _buildTransformFromAnchors();
      return true;
    } else {
      // Не все включены -> включаем все
      _pinnedAnchorIds.clear();
      _pinnedAnchorIds.addAll(allIds);
      _manualMode = true;
      _buildTransformFromAnchors();
      return true;
    }
  }

  void restoreState({
    required CalibrationMode mode,
    required bool manual,
    required List<String> pinnedIds,
  }) {
    _mode = mode;
    _manualMode = manual;
    _pinnedAnchorIds.clear();
    _pinnedAnchorIds.addAll(pinnedIds);
    _buildTransformFromAnchors();
  }

  List<String> get pinnedAnchorIdsList => _pinnedAnchorIds.toList();

  void setPinnedAnchorIds(List<String> ids) {
    _pinnedAnchorIds.clear();
    _pinnedAnchorIds.addAll(ids);
    _manualMode = ids.isNotEmpty;
    _buildTransformFromAnchors();
  }

  void toggleAnchorPinned(String anchorId) {
    // ✅ Режим P: всегда ровно один активный якорь, переключение молча
    if (_mode == CalibrationMode.photoSever) {
      if (_pinnedAnchorIds.contains(anchorId)) {
        _pinnedAnchorIds.remove(anchorId);
      } else {
        _pinnedAnchorIds.clear();
        _pinnedAnchorIds.add(anchorId);
      }
      _manualMode = _pinnedAnchorIds.isNotEmpty;
      _buildTransformFromAnchors();
      return;
    }

    // Если не в ручном режиме, захватываем текущий автоматический набор
    if (!_manualMode) {
      _captureCurrentAutomaticSet();
    }

    // Переключаем точку в наборе
    if (_pinnedAnchorIds.contains(anchorId)) {
      _pinnedAnchorIds.remove(anchorId);
      _manualMode = true;
      _buildTransformFromAnchors();
      onManualSetApplied?.call();
    } else {
      _pinnedAnchorIds.add(anchorId);
      _manualMode = true;
      // НЕ вызываем _buildTransformFromAnchors() здесь — подождём проверки коллинеарности.
      // Запускаем таймер для проверки и последующего перестроения.
      //
      // Таймер не отменяется. Осознанно оставлено как есть.
      // Обоснование: событие редкое (быстрые множественные клики маловероятны),
      // при закрытии экрана карты вызов отработает на объекте, который уже
      // не в UI, и безвредно завершится. Возвращаться к этому — только если
      // появятся реальные проблемы.
      Future.delayed(const Duration(seconds: 1), () {
        _checkAndApplyManualSet(anchorId);
      });
    }
  }

  void _checkAndApplyManualSet(String addedAnchorId) {
    // Если точка уже была удалена пользователем до срабатывания таймера — ничего не делаем
    if (!_pinnedAnchorIds.contains(addedAnchorId)) {
      _buildTransformFromAnchors();
      onManualSetApplied?.call();
      return;
    }

    // Проверяем коллинеарность всего ручного набора
    final pinned = pinnedAnchors;
    if (pinned.length >= 3 && _isCollinear(pinned)) {
      // Набор коллинеарен — удаляем последнюю добавленную точку
      _pinnedAnchorIds.remove(addedAnchorId);
      _manualMode = true;
    }
    // Применяем результат
    _buildTransformFromAnchors();
    onManualSetApplied?.call();
  }

  /// Возвращает список якорей, где последний добавленный (по порядку
  /// в _anchors) стоит первым — но только если он входит в points.
  /// Если его там нет, первым становится первый элемент из points.
  ///
  /// В ручном режиме пользователь сам выбирает, какие точки важны,
  /// и порядок для веса не критичен. Осознанное упрощение.
  List<MapAnchor> _orderWithLatestFirst(List<MapAnchor> points) {
    if (points.isEmpty || _anchors.isEmpty) return points;
    final latestAnchor = _anchors.last;
    final latestInPoints = points.firstWhere(
      (a) => a.id == latestAnchor.id,
      orElse: () => points.first,
    );
    final rest = points.where((a) => a.id != latestInPoints.id).toList();
    return [latestInPoints, ...rest];
  }

  bool _isCollinear(List<MapAnchor> points) {
    if (points.length < 3) return false;
    // Ищем хотя бы одну неколлинеарную тройку
    for (int i = 0; i < points.length; i++) {
      for (int j = i + 1; j < points.length; j++) {
        for (int k = j + 1; k < points.length; k++) {
          double angle = _triangleMinAngle(points[i], points[j], points[k]);
          if (angle >= AppConstants.minTriangleAngleDegrees) {
            return false; // нашли неколлинеарную тройку — набор допустим
          }
        }
      }
    }
    return true; // все тройки вырождены
  }

  double _triangleMinAngle(MapAnchor a, MapAnchor b, MapAnchor c) {
    double distAB = distanceBetweenAnchorsMeters(a, b);
    double distBC = distanceBetweenAnchorsMeters(b, c);
    double distCA = distanceBetweenAnchorsMeters(c, a);
    if (distAB < AppConstants.minTriangleSideMeters ||
        distBC < AppConstants.minTriangleSideMeters ||
        distCA < AppConstants.minTriangleSideMeters) {
      return 0;
    }

    double angleA = _angleFromSides(distBC, distCA, distAB);
    double angleB = _angleFromSides(distCA, distAB, distBC);
    double angleC = _angleFromSides(distAB, distBC, distCA);
    return math.min(angleA, math.min(angleB, angleC));
  }

  double _angleFromSides(double opposite, double side1, double side2) {
    double cosAngle =
        (side1 * side1 + side2 * side2 - opposite * opposite) /
        (2 * side1 * side2);
    cosAngle = cosAngle.clamp(-1.0, 1.0);
    return math.acos(cosAngle) * 180 / math.pi;
  }

  void _captureCurrentAutomaticSet() {
    _pinnedAnchorIds.clear();
    final t = _currentTransform;
    if (t is _AffineTransformerAdapter) {
      _pinnedAnchorIds.addAll(t._selectedPoints.map((a) => a.id));
    }
    // ✅ ИСПРАВЛЕНИЕ: Захватываем рабочую пару из режимов F и N
    else if (t is SimilarityTransform) {
      final ids = t.activeAnchorIds;
      if (ids != null) {
        _pinnedAnchorIds.addAll(ids);
      }
    }
  }

  void reset() {
    _anchors = [];
    _pinnedAnchorIds.clear();
    _currentTransform = null;
    _mode = CalibrationMode.affine;
    _manualMode = false;
    _psLineMeters = 0.0;
    _psLinePixels = 0.0;
    _psNorthAngle = 0.0;
  }

  void removeAnchor(String anchorId) {
    _anchors.removeWhere((a) => a.id == anchorId);
    _pinnedAnchorIds.remove(anchorId);
    _buildTransformFromAnchors();
  }

  void updateAnchors(List<MapAnchor> anchors) {
    _anchors = anchors;
    _buildTransformFromAnchors();
  }

  void _buildTransformFromAnchors() {
    // ✅ Режим P: одноточечная привязка по данным ФотоСевера
    if (_mode == CalibrationMode.photoSever) {
      if (_pinnedAnchorIds.length == 1 && _psLinePixels > 0) {
        final baseId = _pinnedAnchorIds.first;
        MapAnchor? baseAnchor;
        try {
          baseAnchor = _anchors.firstWhere((a) => a.id == baseId);
        } catch (_) {
          _currentTransform = null;
          return;
        }
        // Переводим магнитный угол в истинный: истинный_север = магнитный_север - склонение
        // (при восточном склонении магнитный север восточнее истинного, значит,
        // чтобы из магнитного угла получить истинный, нужно вычесть склонение)
        final trueNorthAngle =
            _psNorthAngle - _magneticDeclination * math.pi / 180;
        _currentTransform = PhotoSeverTransform(
          baseAnchor: baseAnchor,
          lineMeters: _psLineMeters,
          linePixels: _psLinePixels,
          northAngle: trueNorthAngle,
        );
      } else {
        _currentTransform = null;
      }
      return;
    }

    if (_manualMode) {
      final pinnedList = pinnedAnchors;
      if (pinnedList.length >= 3) {
        try {
          // Переупорядочиваем: последний добавленный якорь — первым.
          // buildWeights даёт вес latestPointWeight элементу [0],
          // а смысл веса — больше доверия свежей точке.
          final orderedList = _orderWithLatestFirst(pinnedList);
          final affine = AffineTransform.fromPoints(
            orderedList.map((a) => Offset(a.imageX, a.imageY)).toList(),
            orderedList.map((a) => Offset(a.longitude, a.latitude)).toList(),
            weights: PointSelector.buildWeights(orderedList.length),
          );
          final rmse = PointSelector.computeRmse(orderedList, affine);
          final selfError =
              PointSelector.computeSelfError(orderedList, affine);
          _currentTransform = _AffineTransformerAdapter._(
            affine: affine,
            selectedPoints: orderedList,
            rmse: rmse,
            selfError: selfError,
          );
          return;
        } catch (_) {}
      }
      _currentTransform = null;
      return;
    }

    // ----- Автоматический режим -----
    if (_mode == CalibrationMode.pairFarthest ||
        _mode == CalibrationMode.pairNearest) {
      if (_anchors.length >= 2) {
        MapWorkingPair? pair;
        if (_mode == CalibrationMode.pairFarthest) {
          pair = selectWorkingPair(_anchors);
        } else {
          pair = selectNearestValidPair(_anchors);
        }
        _currentTransform = pair != null
            ? SimilarityTransform.fromPair(pair.latest, pair.reference)
            : null;
      } else {
        _currentTransform = null;
      }
      return;
    }

    if (_mode == CalibrationMode.affine) {
      if (_anchors.length >= 2) {
        // Пытаемся построить аффинную тройку, если точек достаточно
        if (_anchors.length >= 3) {
          try {
            final adapter = _AffineTransformerAdapter.fromAnchorsThreePoints(
              _anchors,
            );
            if (adapter.usedAnchorCount == 3) {
              _currentTransform = adapter;
              return;
            }
          } catch (_) {}
        }
        // Fallback: двухточечная привязка (farthest pair) для 2+ якорей
        final pair = selectWorkingPair(
          _anchors,
          minDistanceMeters: AppConstants.minAnchorDistanceMeters,
        );
        if (pair != null) {
          _currentTransform = SimilarityTransform.fromPair(
            pair.latest,
            pair.reference,
          );
          return;
        }
      }
      _currentTransform = null;
      return;
    }

    // Если режим не распознан — сброс
    _currentTransform = null;
  }

  GeoPoint? imagePointToGeoFromCurrent(Offset imagePoint) {
    final t = _currentTransform;
    if (t == null) return null;
    final geo = t.imageToGeo(imagePoint);
    return GeoPoint(latitude: geo.dy, longitude: geo.dx);
  }

  Offset? geoToImagePointFromCurrent(double latitude, double longitude) {
    final t = _currentTransform;
    if (t == null) return null;
    return t.geoToImage(Offset(longitude, latitude));
  }

  double distanceBetweenAnchorsMeters(MapAnchor a, MapAnchor b) {
    return calculateDistance(a.latitude, a.longitude, b.latitude, b.longitude);
  }

  MapWorkingPair? selectNearestValidPair(
    List<MapAnchor> anchors, {
    double minDistanceMeters = AppConstants.minAnchorDistanceMeters,
  }) {
    if (anchors.length < 2) return null;
    final latest = anchors.last;
    for (int i = anchors.length - 2; i >= 0; i--) {
      final candidate = anchors[i];
      final dist = distanceBetweenAnchorsMeters(latest, candidate);
      if (dist >= minDistanceMeters) {
        return MapWorkingPair(latest: latest, reference: candidate);
      }
    }
    return selectWorkingPair(anchors, minDistanceMeters: 0);
  }

  double? getMapRotation(MapWorkingPair pair) {
    return _computeAngleBetweenAnchors(pair.latest, pair.reference);
  }

  MapWorkingPair? selectWorkingPair(
    List<MapAnchor> anchors, {
    double minDistanceMeters = AppConstants.minAnchorDistanceMeters,
  }) {
    if (anchors.length < 2) return null;
    final latest = anchors.last;
    MapAnchor? farthest;
    double maxDist = -1;
    for (int i = 0; i < anchors.length - 1; i++) {
      final candidate = anchors[i];
      final dist = distanceBetweenAnchorsMeters(latest, candidate);
      if (dist >= minDistanceMeters && dist > maxDist) {
        maxDist = dist;
        farthest = candidate;
      }
    }
    if (farthest == null) return null;
    return MapWorkingPair(latest: latest, reference: farthest);
  }

  /// Возвращает угол (в радианах) между двумя якорями в системе координат карты.
  /// Угол считается от направления на географический север (долгота вправо, широта вверх).
  double _computeAngleBetweenAnchors(MapAnchor a, MapAnchor b) {
    final dx = b.imageX - a.imageX;
    final dy = b.imageY - a.imageY;
    final dLon = b.longitude - a.longitude;
    final dLat = b.latitude - a.latitude;

    // угол в географической системе: направление от a к b
    final geoAngle = math.atan2(
      dLon * math.cos(a.latitude * math.pi / 180),
      dLat,
    );
    // угол в системе координат изображения (Y вниз)
    final imageAngle = math.atan2(dx, -dy);
    // необходимая коррекция поворота карты
    return geoAngle - imageAngle;
  }

  String getWorstAnchorInfo() {
    final t = _currentTransform;
    if (t == null || t is! _AffineTransformerAdapter) return '---';
    if (_anchors.isEmpty) return '---';

    double maxError = -1;
    int worstIndex = -1;

    for (int i = 0; i < _anchors.length; i++) {
      final a = _anchors[i];
      final pred = t.imageToGeo(Offset(a.imageX, a.imageY));
      final err = calculateDistance(a.latitude, a.longitude, pred.dy, pred.dx);
      if (err > maxError) {
        maxError = err;
        worstIndex = i;
      }
    }

    if (worstIndex == -1) return '---';
    
    final indexFromEnd = _anchors.length - worstIndex;
    return '$indexFromEnd-${maxError.round()}';
  }

  /// Возвращает ошибку (невязку) в метрах для указанного якоря относительно
  /// текущей трансформации, или null, если трансформация не готова.
  double? getAnchorErrorMeters(MapAnchor anchor) {
    final t = _currentTransform;
    if (t == null) return null;
    final pred = t.imageToGeo(Offset(anchor.imageX, anchor.imageY));
    return calculateDistance(anchor.latitude, anchor.longitude, pred.dy, pred.dx);
  }
}
