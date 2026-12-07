// ignore_for_file: avoid_print

import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/map_transform_state.dart';
import '../services/map_storage_service.dart';
import '../services/navigation_method_service.dart';
import '../controllers/map_screen_state.dart';
import '../controllers/map_screen_logic.dart';
import '../widgets/map_crosshair.dart';
import '../widgets/map_image_painter.dart';
import '../widgets/map_overlay_painter.dart';
import '../widgets/map_scale_badge.dart';
import '../widgets/map_zoom_buttons.dart';
import '../widgets/map_action_buttons.dart';
import 'help_viewer_screen.dart';
import 'settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:gps_info/gps_info.dart';
import '../controllers/map_screen_controller.dart';
import 'package:flutter/services.dart';
import '../services/background_tracker.dart';
import '../utils/app_constants.dart';
import '../widgets/record_button.dart';

typedef StartNavigationCallback = Future<void> Function(double lat, double lon);

class MapScreen extends StatefulWidget {
  final ValueNotifier<GpsData> gpsDataNotifier;
  final ValueNotifier<double> magneticDeclinationNotifier;
  final ValueNotifier<double> headingNotifier;
  final ValueNotifier<bool> isRecordingTrackNotifier;
  final ValueNotifier<int> trackPointTickNotifier;
  final ValueNotifier<String> trackTooltipNotifier;
  final ValueNotifier<double> recordedTrackDistanceNotifier;
  final ValueNotifier<DateTime?> recordedTrackStartTimeNotifier;
  final VoidCallback? onToggleRecording;
  final Future<void> Function()? onSettingsChanged;
  final Function(double lat, double lon, double? distance, DateTime createdAt)?
  onAnchorAdded;
  final StartNavigationCallback? onStartNavigation;
  final VoidCallback? onCancelNavigation;
  final Future<void> Function()? onSetWaypoint;

  const MapScreen({
    super.key,
    required this.gpsDataNotifier,
    required this.magneticDeclinationNotifier,
    required this.headingNotifier,
    required this.isRecordingTrackNotifier,
    required this.trackPointTickNotifier,
    required this.trackTooltipNotifier,
    required this.recordedTrackDistanceNotifier,
    required this.recordedTrackStartTimeNotifier,
    this.onToggleRecording,
    this.onSettingsChanged,
    this.onAnchorAdded,
    this.onStartNavigation,
    this.onCancelNavigation,
    this.onSetWaypoint,
  });
 

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapStorageService _storageService = MapStorageService();
  final MapScreenState _state = MapScreenState();
  late final MapScreenLogic _logic;
  final MethodChannel _controlChannel = MethodChannel(
    'by.fortydegree.compass40/control',
  );

  Offset _gestureStartTranslation = Offset.zero;
  double _gestureStartScale = 1.0;
  double _gestureStartRotation = 0.0;
  Offset _gestureStartFocalPoint = Offset.zero;
  Offset? _gestureStartPivotImage;
  double _accumulatedRotation = 0.0;
  double _lastAngle = 0.0;
  int _lastUsed = -1;
  int _lastTotal = -1;
  String _lastRmseStr = '';
  String _lastWorstInfo = '';
  FollowBadgeConfig _followBadgeConfig = const FollowBadgeConfig();
  double _mapButtonOpacity = AppConstants.mapButtonOpacityDefault;

  Future<void> _loadFollowBadgeConfig() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _mapButtonOpacity =
          (prefs.getDouble(AppConstants.prefMapButtonOpacity) ??
                  AppConstants.mapButtonOpacityDefault)
              .clamp(0.1, 1.0);
      _followBadgeConfig = FollowBadgeConfig(
        showDistance:
            prefs.getBool(AppConstants.prefFollowBadgeShowDistance) ?? true,
        showDuration:
            prefs.getBool(AppConstants.prefFollowBadgeShowDuration) ?? false,
        showTime:
            prefs.getBool(AppConstants.prefFollowBadgeShowTime) ?? false,
        showSpeed:
            prefs.getBool(AppConstants.prefFollowBadgeShowSpeed) ?? false,
        cycleIntervalSec:
            prefs.getInt(AppConstants.prefFollowBadgeCycleSec) ??
                AppConstants.followBadgeCycleDefaultSec,
      );
    });
  }

  @override
  void initState() {
    super.initState();
    _logic = MapScreenLogic(
      state: _state,
      setState: (fn) {
        if (mounted) setState(fn);
      },
      showSnackBar: (msg) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
          );
        }
      },
      storageService: _storageService,
      gpsDataNotifier: widget.gpsDataNotifier,
      magneticDeclinationNotifier: widget.magneticDeclinationNotifier,
      headingNotifier: widget.headingNotifier,
      onAnchorAdded: widget.onAnchorAdded,
      onStartNavigation: widget.onStartNavigation,
      onCancelNavigation: widget.onCancelNavigation,
      onSetWaypoint: widget.onSetWaypoint,
      askDistanceDialog: _showPhotoSeverDistanceDialog,
      onAnchorsChangedForStatus: _updateStatusText, // <-- Наша новая связь
    );
    _loadFollowBadgeConfig();
    _logic.init().then(
      (_) => _updateStatusText(),
    ); // Обновляем статус после инициализации

    MapScreenController().register(_logic);
    _controlChannel.invokeMethod('setMapActive', true);
  }

  void _updateStatusText() {
    final used = _logic.usedAnchorCount;
    final total = _logic.totalAnchorCount;
    final rmse = _logic.rmseMeters;
    final worst = _logic.worstAnchorInfo;

    final rmseStr = rmse != null ? rmse.round().toString() : '---';

    if (used == _lastUsed &&
        total == _lastTotal &&
        rmseStr == _lastRmseStr &&
        worst == _lastWorstInfo) {
      return;
    }
    _lastUsed = used;
    _lastTotal = total;
    _lastRmseStr = rmseStr;
    _lastWorstInfo = worst;
    updateNotification(title: 'Режим - Карта $used/$total | $rmseStr | $worst');
  }

  @override
  void dispose() {
    _controlChannel.invokeMethod('setMapActive', false);
    MapScreenController().unregister();
    updateNotification(title: 'Режим - Компас');
    _logic.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
        appBar: AppBar(
          centerTitle: true,
          actions: [
            RecordButton(
              isRecordingNotifier: widget.isRecordingTrackNotifier,
              tickNotifier: widget.trackPointTickNotifier,
              tooltipNotifier: widget.trackTooltipNotifier,
              onPressed: widget.onToggleRecording ?? () {},
            ),
            IconButton(
              icon: Icon(
                Icons.route,
                color: _state.loadedTrackImagePoints.isNotEmpty
                    ? Colors.cyan
                    : null,
              ),
              onPressed: () => _showTrackMenu(context),
              tooltip: 'Загруженный трек',
            ),
            IconButton(
              icon: const Icon(Icons.settings),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const SettingsScreen(),
                  ),
                ).then((_) async {
                  await _logic.trackManager.loadLoadedTrackColor();
                  await _logic.trackManager.loadTrackLineStyle();
                  await _logic.trackManager.loadTrackColor();
                  await _logic.trackManager.loadLoadedTrackLineStyle();
                  await _logic.trackManager.loadMapLineScale();
                  await _logic.followController.loadRotateModeTimeout();
                  await _logic.followController.loadAutoZoomSettings();
                  await _logic.loadRoutingSettings();
                  await _loadFollowBadgeConfig();
                  await widget.onSettingsChanged?.call();
                  await _logic.updateRouteForActiveTarget(
                    syncDefaultFromSettings: true,
                  );
                });
              },
            ),
            IconButton(
              icon: const Icon(Icons.help_outline),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const HelpViewerScreen(
                      helpFilePath: 'assets/help/map_help.md',
                    ),
                  ),
                );
              },
            ),
            if (_state.imagePath != null)
              Tooltip(
                message: 'Действия с картой',
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _showMapActionsDialog(context),
                  child: const Padding(
                    padding: EdgeInsets.all(12.0),
                    child: Icon(Icons.layers),
                  ),
                ),
              ),
          ],
        ),
        body: _buildBody(),
      );
  }

  Widget _buildBody() {
    if (_state.imagePath == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.map, size: 72, color: Colors.grey),
            const SizedBox(height: 16),
            const Text('Карта не загружена', style: TextStyle(fontSize: 18)),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => _logic.pickImage(context),
              icon: const Icon(Icons.add_photo_alternate),
              label: const Text('Выбрать фото карты'),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () => _logic.pickLocusXml(context),
              icon: const Icon(Icons.settings_backup_restore),
              label: const Text('Выбрать карту (XML)'),
            ),
          ],
        ),
      );
    }

    if (_state.imageSize == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return _buildMapView();
  }

  Widget _buildMapView() {
    final imageSize = _state.imageSize!;
    final imagePath = _state.imagePath!;

    return GestureDetector(
      onScaleStart: _onScaleStart,
      onScaleUpdate: _onScaleUpdate,
      onTapUp: (details) {
        _logic.handleTapOnMap(details.localPosition);
      },
      onLongPressStart: (details) {
        _logic.handleLongPressOnMap(context, details.localPosition);
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewportSize = Size(
            constraints.maxWidth,
            constraints.maxHeight,
          );
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _logic.updateViewportSize(viewportSize);
          });
          return Stack(
            children: [
              MapImageLayer(
                imagePath: imagePath,
                imageSize: imageSize,
                transformState: _state.transformState,
                viewportSize: viewportSize,
              ),
              CustomPaint(
                size: viewportSize,
                painter: MapOverlayPainter(
                  imageSize: imageSize,
                  transformState: _state.transformState,
                  viewportSize: viewportSize,
                  anchors: _state.project?.anchors ?? [],
                  pendingAnchor: _state.pendingAnchor,
                  trackImagePoints: _state.trackImagePoints,
                  trackVersion: _state.trackVersion,
                  waypointImagePoints: _state.waypointImagePoints,
                  waypointsVersion: _state.waypointsVersion,
                  loadedTrackImagePoints: _state.loadedTrackImagePoints,
                  loadedTrackVersion: _state.loadedTrackVersion,
                  loadedTrackColor: _state.loadedTrackColor,
                  trackLineStyle: _state.trackLineStyle,
                  trackColor: _state.trackColor,
                  loadedTrackLineStyle: _state.loadedTrackLineStyle,
                  mapLineScale: _state.mapLineScale,
                  targets: _state.activeTarget != null
                      ? [_state.activeTarget!]
                      : const [],
                  activeAnchorIds: _logic.activeAnchorIds ?? {},
                  currentUserImagePoint: _state.currentUserImagePoint,
                  activeTargetImagePoint: _state.activeTarget != null
                      ? Offset(
                          _state.activeTarget!.imageX,
                          _state.activeTarget!.imageY,
                        )
                      : null,
                  previewDistanceMeters: _state.previewDistanceMeters,
                  previewBearingDegrees: _state.previewBearingDegrees,
                  routeImagePoints: _state.routeImagePoints,
                  routeDistanceMeters: _state.routeDistanceMeters,
                  routeVersion: _state.routeVersion,
                  heading: _state.magneticHeading,
                  isGpsActive: _state.isGpsActive,
                  mapRotation: _state.mapRotation,
                  magneticDeclination: widget.magneticDeclinationNotifier.value,
                  metersPerScreenPixel: _logic.metersPerScreenPixel,
                  crosshairScreenPoint: _logic.getCrosshairScreenPoint(),
                ),
              ),
              Builder(
                builder: (context) {
                  final vp = _state.viewportSize;
                  if (vp == null) return const SizedBox.shrink();
                  final crosshairPosition = _logic.getCrosshairScreenPoint();
                  return Stack(
                    children: [
                      Positioned(
                        left: crosshairPosition.dx - 40,
                        top: crosshairPosition.dy - 40,
                        width: 80,
                        height: 80,
                        child: GestureDetector(
                          onTap: () {
                            if (_state.pendingAnchorCoordId != null) {
                              _logic.applyAnchorCoordFromCrosshair();
                            } else if (_logic.photoSeverController.isActive) {
                              _logic.photoSeverController.handleTap(
                                _state.crosshairImagePoint!,
                              );
                            }
                          },
                          onDoubleTap: _logic.toggleFollowMode,
                          onLongPress: () =>
                              _logic.copyCrosshairCoordinatesToClipboard(),
                          child: Container(color: Colors.transparent),
                        ),
                      ),
                      if (!_state.followMode)
                        MapCrosshair(
                          inCenter: _state.crosshairInCenter,
                          feedback: _state.crosshairFeedback,
                          lineScale: _state.mapLineScale,
                        ),
                    ],
                  );
                },
              ),

              if (_state.project != null && _state.project!.anchors.isNotEmpty)
                Positioned(
                  top: 12,
                  right: 12,
                  child: MapScaleBadge(
                    totalCount: _logic.totalAnchorCount,
                    usedCount: _logic.usedAnchorCount,
                    distanceMeters: _logic.distanceToCrosshairMeters,
                    followMode: _state.followMode,
                    followConfig: _followBadgeConfig,
                    gpsDataNotifier: widget.gpsDataNotifier,
                    isRecordingTrackNotifier: widget.isRecordingTrackNotifier,
                    recordedTrackDistanceNotifier:
                        widget.recordedTrackDistanceNotifier,
                    recordedTrackStartTimeNotifier:
                        widget.recordedTrackStartTimeNotifier,
                  ),
                ),
              Positioned(top: 12, left: 12, child: _buildModeIndicator()),

              if (_state.pendingAnchorCoordId != null)
                Positioned(
                  top: 12,
                  left: 60,
                  right: 60,
                  child: Material(
                    color: Colors.black.withAlpha(180),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Наведите прицел и тапните по нему',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _logic.cancelAnchorCoordPick,
                            child: const Text(
                              'Отмена',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              // Кнопки масштаба (справа)
              MapZoomButtons(
                visible: _state.imagePath != null && _state.imageSize != null,
                onZoomIn: _logic.zoomIn,
                onZoomOut: _logic.zoomOut,
                rotateMode: _state.rotateMode,
                onToggleRotateMode: () {
                  if (_state.rotateMode) {
                    _logic.disableRotateMode();
                  } else {
                    _logic.enableRotateMode();
                  }
                },
                onResetRotation: _resetRotation,
                buttonOpacity: _mapButtonOpacity,
              ),

              // Кнопки «ЦЕЛЬ» и «Я ЗДЕСЬ» (справа сверху)
              if (_state.imagePath != null && _state.imageSize != null)
                Positioned(
                  right: 12,
                  top: 45, // Чуть ниже индикатора расстояния
                  child: MapActionButtons(
                    onHereNowPressed: _logic.addAnchorFromCurrentGps,
                    onHereDoublePressed: () async {
                      await widget.onSetWaypoint?.call();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('КП отмечен'),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    },
                    onHereFromClipboard: () => _logic.showHereOptions(context),
                    hereEnabled: !_state.followMode,
                    onTargetPressed: _state.canPlaceTarget && !_state.followMode
                        ? () => _logic.startNewTargetAtCrosshair()
                        : null,
                    onTargetLongPressed: () => _handleTargetLongPress(context),
                    hasActiveTarget: _state.activeTarget != null,
                    targetEnabled: _state.canPlaceTarget && !_state.followMode,
                    buttonOpacity: _mapButtonOpacity,
                  ),
                ),

              // Кнопки перемещения < > ˄ ˅ (по краям экрана)
              if (_state.imagePath != null && _state.imageSize != null) ...[
                Positioned(
                  left: 3,
                  top: constraints.maxHeight * 0.4,
                  child: _buildPanButton(
                    Icons.chevron_left,
                    () => _logic.panBy(const Offset(10, 0)),
                  ),
                ),
                Positioned(
                  right: 3,
                  top: constraints.maxHeight * 0.4,
                  child: _buildPanButton(
                    Icons.chevron_right,
                    () => _logic.panBy(const Offset(-10, 0)),
                  ),
                ),
                Positioned(
                  top: 3,
                  left: constraints.maxWidth / 2 - 24,
                  child: _buildPanButton(
                    Icons.keyboard_arrow_up,
                    () => _logic.panBy(const Offset(0, 10)),
                  ),
                ),
                Positioned(
                  bottom: 3,
                  left: constraints.maxWidth / 2 - 24,
                  child: _buildPanButton(
                    Icons.keyboard_arrow_down,
                    () => _logic.panBy(const Offset(0, -10)),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _buildPanButton(
    IconData icon,
    VoidCallback onPressed, {
    bool enabled = true,
  }) {
    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onPressed : null,
          borderRadius: BorderRadius.circular(30),
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: _mapButtonOpacity),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white.withAlpha(230), size: 28),
          ),
        ),
      ),
    );
  }

  void _resetRotation() {
    final current = _state.transformState;

    // Вычисляем целевой поворот через статический метод логики
    final newRotation = MapScreenLogic.computeResetRotation(
      mapRotation: _state.mapRotation,
      photoSeverNorthAngle: _state.project?.photoSeverNorthAngle ?? 0.0,
      photoSeverLinePixels: _state.project?.photoSeverLinePixels ?? 0.0,
    );

    // Нормализация в [-π, π]
    double normalized = newRotation % (2 * math.pi);
    if (normalized > math.pi) normalized -= 2 * math.pi;
    if (normalized <= -math.pi) normalized += 2 * math.pi;

    // Применяем с удержанием перекрестия на месте
    if (_state.viewportSize != null && _state.imageSize != null) {
      final pivotScreen = _logic.getCrosshairScreenPoint();
      final pivotImage = _logic.screenToImage(pivotScreen);
      final tempTransform = MapTransformState(
        scale: current.scale,
        rotationRadians: normalized,
        translation: current.translation,
      );
      final oldTransform = _state.transformState;
      _state.transformState = tempTransform;
      final pivotScreenAfterReset = _logic.imageToScreen(pivotImage);
      _state.transformState = oldTransform;
      final delta = pivotScreen - pivotScreenAfterReset;
      final newTranslation = current.translation + delta;
      _logic.updateTransform(
        MapTransformState(
          scale: current.scale,
          rotationRadians: normalized,
          translation: newTranslation,
        ),
      );
    } else {
      _logic.updateTransform(
        MapTransformState(
          scale: current.scale,
          rotationRadians: normalized,
          translation: current.translation,
        ),
      );
    }
  }

  /// Применяет трансформацию (поворот + опционально масштаб) так, чтобы
  /// точка [pivotImage] осталась на экранной позиции [pivotScreen].
  ///
  /// Если [pivotImage] равен null — просто применяет трансформацию
  /// без удержания пивота.
  void _applyTransformWithPivot({
    required Offset? pivotImage,
    required Offset pivotScreen,
    required MapTransformState baseTransform,
    required double newScale,
    required double newRotation,
  }) {
    if (pivotImage == null) {
      _logic.updateTransform(
        baseTransform.copyWith(scale: newScale, rotationRadians: newRotation),
      );
      return;
    }
    final tempTransform = baseTransform.copyWith(
      scale: newScale,
      rotationRadians: newRotation,
    );
    final oldTransform = _state.transformState;
    _state.transformState = tempTransform;
    final pivotScreenAfter = _logic.imageToScreen(pivotImage);
    _state.transformState = oldTransform;
    final delta = pivotScreen - pivotScreenAfter;
    _logic.updateTransform(
      tempTransform.copyWith(translation: baseTransform.translation + delta),
    );
  }

  void _onScaleStart(ScaleStartDetails details) {
    _gestureStartTranslation = _state.transformState.translation;
    _gestureStartScale = _state.transformState.scale;
    _gestureStartRotation = _state.transformState.rotationRadians;
    _gestureStartFocalPoint = details.focalPoint;
    if (_state.viewportSize != null && _state.imageSize != null) {
      final pivotScreen = _logic.getCrosshairScreenPoint();
      _gestureStartPivotImage = _logic.screenToImage(pivotScreen);
    } else {
      _gestureStartPivotImage = null;
    }
    _accumulatedRotation = 0.0;
    if (_state.viewportSize != null && _state.imageSize != null) {
      final pivotScreen = _logic.getCrosshairScreenPoint();
      final startVector = _gestureStartFocalPoint - pivotScreen;
      _lastAngle = math.atan2(startVector.dy, startVector.dx);
    } else {
      _lastAngle = 0.0;
    }
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_state.viewportSize == null || _state.imageSize == null) return;
    final pointerCount = details.pointerCount;
    if (pointerCount == 1) {
      if (_state.rotateMode) {
        final currentFocalPoint = details.focalPoint;
        final pivotScreen = _logic.getCrosshairScreenPoint();
        final currentVector = currentFocalPoint - pivotScreen;
        final currentAngle = math.atan2(currentVector.dy, currentVector.dx);
        double deltaAngle = currentAngle - _lastAngle;
        if (deltaAngle > math.pi) deltaAngle -= 2 * math.pi;
        if (deltaAngle < -math.pi) deltaAngle += 2 * math.pi;
        _accumulatedRotation += deltaAngle;
        _lastAngle = currentAngle;
        const sensitivity = 0.8;
        final newRotation =
            _gestureStartRotation + _accumulatedRotation * sensitivity;
        _applyTransformWithPivot(
          pivotImage: _gestureStartPivotImage,
          pivotScreen: pivotScreen,
          baseTransform: MapTransformState(
            scale: _state.transformState.scale,
            rotationRadians: _gestureStartRotation,
            translation: _gestureStartTranslation,
          ),
          newScale: _state.transformState.scale,
          newRotation: newRotation,
        );
        _logic.resetRotateModeTimer();
      } else {
        final delta = details.focalPoint - _gestureStartFocalPoint;
        final newTranslation = _gestureStartTranslation + delta;
        _logic.updateTransform(
          MapTransformState(
            scale: _state.transformState.scale,
            rotationRadians: _state.transformState.rotationRadians,
            translation: newTranslation,
          ),
        );
      }
      return;
    }
    if (pointerCount == 2) {
      final scaleChange = (details.scale - 1.0).abs();
      final rotationChange = details.rotation.abs();
      final pivotScreen = _logic.getCrosshairScreenPoint();
      if (scaleChange > rotationChange) {
        final newScale = (_gestureStartScale * details.scale).clamp(
          AppConstants.minMapScale,
          AppConstants.maxMapScale,
        );
        _applyTransformWithPivot(
          pivotImage: _gestureStartPivotImage,
          pivotScreen: pivotScreen,
          baseTransform: MapTransformState(
            scale: _gestureStartScale,
            rotationRadians: _state.transformState.rotationRadians,
            translation: _gestureStartTranslation,
          ),
          newScale: newScale,
          newRotation: _state.transformState.rotationRadians,
        );
      } else {
        final currentRotation = _gestureStartRotation + details.rotation;
        _applyTransformWithPivot(
          pivotImage: _gestureStartPivotImage,
          pivotScreen: pivotScreen,
          baseTransform: MapTransformState(
            scale: _state.transformState.scale,
            rotationRadians: _gestureStartRotation,
            translation: _gestureStartTranslation,
          ),
          newScale: _state.transformState.scale,
          newRotation: currentRotation,
        );
      }
      return;
    }
    if (pointerCount >= 3) {
      final currentFocalPoint = details.focalPoint;
      final pivotScreen = _logic.getCrosshairScreenPoint();
      final startVector = _gestureStartFocalPoint - pivotScreen;
      final currentVector = currentFocalPoint - pivotScreen;
      final startAngle = math.atan2(startVector.dy, startVector.dx);
      final currentAngle = math.atan2(currentVector.dy, currentVector.dx);
      double deltaAngle = currentAngle - startAngle;
      if (deltaAngle > math.pi) deltaAngle -= 2 * math.pi;
      if (deltaAngle < -math.pi) deltaAngle += 2 * math.pi;
      const sensitivity = 0.8;
      final newRotation = _gestureStartRotation + deltaAngle * sensitivity;
      _applyTransformWithPivot(
        pivotImage: _gestureStartPivotImage,
        pivotScreen: pivotScreen,
        baseTransform: MapTransformState(
          scale: _state.transformState.scale,
          rotationRadians: _gestureStartRotation,
          translation: _gestureStartTranslation,
        ),
        newScale: _state.transformState.scale,
        newRotation: newRotation,
      );
      return;
    }
  }

  Future<void> _showTrackMenu(BuildContext context) async {
    final hasTrack = _state.loadedTrackGpsPoints.isNotEmpty;
    if (!hasTrack) {
      await _logic.pickLoadedTrack();
      return;
    }
    await showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Загруженный трек'),
        children: [
          SimpleDialogOption(
            onPressed: () {
              Navigator.pop(ctx);
              _logic.pickLoadedTrack();
            },
            child: const Text('Заменить'),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.pop(ctx);
              _logic.clearLoadedTrack();
            },
            child: const Text('Удалить', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  Future<void> _showMapActionsDialog(BuildContext context) async {
    showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Действия с картой'),
        children: [
          SimpleDialogOption(
            onPressed: () async {
              Navigator.pop(ctx);
              await _logic.closeMap();
              if (!context.mounted) return;
              await _logic.pickImage(context);
              _updateStatusText();
            },
            child: const Text('Выбрать фото карты'),
          ),
          SimpleDialogOption(
            onPressed: () async {
              Navigator.pop(ctx);
              await _logic.closeMap();
              if (!context.mounted) return;
              await _logic.pickLocusXml(context);
              _updateStatusText();
            },
            child: const Text('Выбрать карту (XML)'),
          ),
          SimpleDialogOption(
            onPressed: () async {
              Navigator.pop(ctx); // закрываем меню действий
              final confirm = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text('Удалить карту?'),
                  content: const Text('Привязки, цели и путь будут удалены.'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Отмена'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text(
                        'Удалить',
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                  ],
                ),
              );
              if (confirm == true) {
                // ignore: use_build_context_synchronously
                final navigator = Navigator.of(context);
                await _logic.closeMap();
                navigator.pop();
              }
            },
            child: const Text(
              'Удалить карту',
              style: TextStyle(color: Colors.red),
            ),
          ),
          SimpleDialogOption(
            onPressed: () async {
              Navigator.pop(ctx);
              final confirm = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text('Удалить все якоря?'),
                  content: const Text(
                    'Привязка карты будет потеряна, цели сохранятся.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Отмена'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text(
                        'Удалить',
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                  ],
                ),
              );
              if (confirm == true) await _logic.clearAllAnchors();
            },
            child: const Text('Удалить все якоря'),
          ),
        ],
      ),
    );
  }

  Future<double?> _showPhotoSeverDistanceDialog() async {
    const defaultDistance = 250.0;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return null;
    final savedDistance =
        prefs.getDouble(AppConstants.prefPhotoSeverDistance) ?? defaultDistance;

    final controller = TextEditingController(
      text: savedDistance.toStringAsFixed(0),
    );
    final result = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Расстояние до линии'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            hintText: 'Метры',
            labelText: 'Расстояние от 3-й точки до линии север-юг',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () {
              final val = double.tryParse(controller.text);
              if (val != null && val > 0) {
                prefs.setDouble(AppConstants.prefPhotoSeverDistance, val);
              }
              Navigator.pop(ctx, val);
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (!mounted) return null;
    return result;
  }

  Widget _buildModeIndicator() {
    final letter = _logic.calibrationModeLetter;
    return GestureDetector(
      onTap: () async {
        await _logic.showModePicker(context);
      },
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.black54,
          boxShadow: [
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.8),
              blurRadius: 3,
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Text(
          letter,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
            shadows: [Shadow(color: Colors.black, blurRadius: 2)],
          ),
        ),
      ),
    );
  }

  Future<void> _handleTargetLongPress(BuildContext context) async {
    final isTargetActive = _state.canPlaceTarget && !_state.followMode;
    final hasCurrentTarget = _state.activeTarget != null;

    // Случай Б: кнопка ЦЕЛЬ не активна (followMode == true)
    if (!isTargetActive) {
      if (!hasCurrentTarget) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Цветовая дифференциация штанов отсутствует'),
            duration: Duration(seconds: 2),
          ),
        );
        return;
      }

      final methods = await NavigationMethodService.getAvailableMethods();
      if (!context.mounted) return;

      await showDialog(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Пересчитать маршрут'),
          children: [
            ...methods.map(
              (m) => SimpleDialogOption(
                onPressed: () {
                  Navigator.pop(ctx);
                  _logic.recalculateCurrentTargetWithMethod(m.id);
                },
                child: Text(m.title),
              ),
            ),
            SimpleDialogOption(
              onPressed: () {
                Navigator.pop(ctx);
                _logic.stopTargetNavigation();
              },
              child: const Text(
                'Остановить ведение',
                style: TextStyle(color: Colors.red),
              ),
            ),
          ],
        ),
      );
      return;
    }

    // Случай А: кнопка ЦЕЛЬ активна (followMode == false)
    final methods = await NavigationMethodService.getAvailableMethods();
    if (!context.mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Цель'),
        children: [
          ...methods.map(
            (m) => SimpleDialogOption(
              onPressed: () {
                Navigator.pop(ctx);
                _logic.startNewTargetAtCrosshair(methodId: m.id);
              },
              child: Text(m.title),
            ),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.pop(ctx);
              _logic.startTargetFromClipboard();
            },
            child: const Text('Вставить из буфера'),
          ),
          if (hasCurrentTarget)
            SimpleDialogOption(
              onPressed: () {
                Navigator.pop(ctx);
                _logic.stopTargetNavigation();
              },
              child: const Text(
                'Остановить ведение',
                style: TextStyle(color: Colors.red),
              ),
            ),
        ],
      ),
    );
  }
}
