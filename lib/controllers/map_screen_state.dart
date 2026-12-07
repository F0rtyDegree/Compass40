import 'dart:async';
import 'package:flutter/widgets.dart';
import '../models/map_anchor.dart';
import '../models/map_project.dart';
import '../models/map_target.dart';
import '../models/map_transform_state.dart';
import '../models/map_working_pair.dart';
import '../utils/app_constants.dart';

/// Состояние экрана карты.
///
/// ВНИМАНИЕ: обычные поля и ValueNotifier смешаны исторически.
/// Часть значений обновляется через setState (workingPair, followMode,
/// transformState и т.д.), часть — через ValueNotifier (crosshairFeedback).
/// Это не ошибка, а следствие эволюции кода. Не рефакторить без явной
/// необходимости — затрагивает все контроллеры и виджеты карты, риск
/// сломать работающее выше пользы.
class MapScreenState {
  // Проект и изображение
  String? imagePath;
  Size? imageSize;
  MapProject? project;

  // Размер области отображения карты
  Size? viewportSize;

  // Трансформация карты (pan / zoom / rotate)
  MapTransformState transformState = const MapTransformState();
    double? magneticHeading;

  // Угол поворота самой карты относительно севера (вычисляется при калибровке)
  double mapRotation = 0.0;

  // Режимы
  bool followMode = false;
  bool crosshairInCenter = true;
  bool rotateMode = false;
  
  // Текущая рабочая пара привязок
  MapWorkingPair? workingPair;

  // Состояния доступности действий
  bool canPlaceTarget = false;

  // Позиция прицела
  Offset? crosshairImagePoint;

  // Обратная связь при копировании
  final ValueNotifier<bool> crosshairFeedback = ValueNotifier<bool>(false);

  /// Временный якорь, отображается серым до получения точных координат GPS.
  MapAnchor? pendingAnchor;

  /// Id якоря, поставленного через интент в follow mode.
  /// При следующем таком якоре он удаляется и заменяется новым.
  String? lastAutoAnchorId;

  /// Id якоря, для которого ждём координаты под прицелом.
  /// Пока не null — пользователь наводит прицел и тапает по нему.
  String? pendingAnchorCoordId;

  /// Точки трека в пикселях карты. Заполняется при открытии карты
  /// из CSV-файла и пополняется из GPS-потока, пока идёт запись.
  /// Живёт только в памяти сессии, в проект не сохраняется.
  List<Offset> trackImagePoints = [];
  int trackVersion = 0;

  /// Отмеченные КП текущей сессии: (номер, пиксель карты).
  List<(int number, Offset imagePoint)> waypointImagePoints = [];
  int waypointsVersion = 0;

  /// GPS-точки загруженного GPX-трека (dx = долгота, dy = широта).
  /// Используется для пересчёта пикселей при смене привязки.
  List<Offset> loadedTrackGpsPoints = [];

  /// Пиксели загруженного GPX-трека. Производное от loadedTrackGpsPoints.
  List<Offset> loadedTrackImagePoints = [];
  int loadedTrackVersion = 0;

  /// GPS-точки маршрута BRouter (dx = долгота, dy = широта).
  List<Offset> routeGpsPoints = [];

  /// Пиксели маршрута BRouter на текущей карте.
  List<Offset> routeImagePoints = [];

  /// Суммарная длина маршрута BRouter по дорогам (в метрах).
  double? routeDistanceMeters;

  /// Счётчик версии маршрута BRouter для MapOverlayPainter.shouldRepaint.
  int routeVersion = 0;

  /// Цвет загруженного трека (ARGB int).
  int loadedTrackColor = AppConstants.loadedTrackColorDefault;

  /// Стиль линии активного трека: 0 — сплошная, 1 — пунктир, 2 — точки, 3 — стрелки.
  int trackLineStyle = AppConstants.trackLineStyleDefault;

  /// Цвет активного трека (ARGB int).
  int trackColor = AppConstants.trackColorDefault;

  /// Стиль линии загруженного трека: 0 — сплошная, 1 — пунктир, 2 — точки, 3 — стрелки.
  int loadedTrackLineStyle = AppConstants.loadedTrackLineStyleDefault;

  /// Множитель толщины всех линий на карте (курс, маршрут, треки).
  double mapLineScale = AppConstants.mapLineScaleDefault;

  // Текущая позиция пользователя
  Offset? currentUserImagePoint;
  bool isGpsActive = false;

  // Предпросмотр расстояния/азимута (до точки под прицелом или до цели)
  double? previewDistanceMeters;
  double? previewBearingDegrees;

  // Единственная активная цель и способ ведения на неё
  MapTarget? activeTarget;
  String activeNavigationMethodId = AppConstants.navMethodDefault;

  Timer? rotateModeTimer; // Таймер автоматического отключения режима вращения

  // Флаг для предотвращения утечек
  bool isDisposed = false;

  // Удобные геттеры
  Offset get crosshairScreenPoint {
    if (viewportSize == null) return Offset.zero;
    final vp = viewportSize!;
    if (crosshairInCenter) {
      return Offset(vp.width / 2, vp.height / 2);
    } else {
      return Offset(vp.width / 2, vp.height * 3 / 4);
    }
  }

  void recalculateCrosshairImagePoint(Offset Function(Offset) screenToImage) {
    if (imageSize == null || viewportSize == null) return;
    crosshairImagePoint = screenToImage(crosshairScreenPoint);
  }

}
