import 'dart:math' as math;
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/map_transform_state.dart';
import '../utils/app_constants.dart';
import '../utils/geo_utils.dart';
import 'map_screen_state.dart';

class MapFollowController {
  final MapScreenState state;
  final void Function(VoidCallback fn) setState;
  final void Function(String message) showSnackBar;

  final Offset Function(Offset screenPoint) screenToImage;
  final Offset Function(Offset imagePoint) imageToScreen;
  final void Function(MapTransformState newTransform) updateTransform;

  bool keepFollowDuringScale = false;
  int rotateModeTimeoutMs = 1000;
  bool isAutoRotating = false;

  bool autoZoomEnabled = AppConstants.autoZoomEnabledDefault;
  int autoZoomStartY = AppConstants.autoZoomStartYDefault;
  double autoZoomMinDistanceMeters =
      AppConstants.autoZoomMinDistanceDefaultMeters;
  bool _autoZoomPausedByManual = false;

  void pauseAutoZoomUntilRestart() {
    if (state.followMode) {
      _autoZoomPausedByManual = true;
    }
  }

  void resumeAutoZoom() {
    _autoZoomPausedByManual = false;
  }

  MapFollowController({
    required this.state,
    required this.setState,
    required this.showSnackBar,
    required this.screenToImage,
    required this.imageToScreen,
    required this.updateTransform,
  });

  Future<void> loadRotateModeTimeout() async {
    final prefs = await SharedPreferences.getInstance();
    rotateModeTimeoutMs =
        prefs.getInt(AppConstants.prefRotateModeTimeoutMs) ??
            AppConstants.rotateModeTimeoutDefaultMs;
  }

  Future<void> loadAutoZoomSettings() async {
    final prefs = await SharedPreferences.getInstance();
    autoZoomEnabled = prefs.getBool(AppConstants.prefAutoZoomEnabled) ??
        AppConstants.autoZoomEnabledDefault;
    final rawStartY = prefs.getInt(AppConstants.prefAutoZoomStartY) ??
        AppConstants.autoZoomStartYDefault;
    autoZoomStartY = rawStartY < 0 ? 0 : rawStartY;
    autoZoomMinDistanceMeters =
        prefs.getDouble(AppConstants.prefAutoZoomMinDistanceMeters) ??
            AppConstants.autoZoomMinDistanceDefaultMeters;
  }

  void applyAutoZoomToTarget({
    required double userLat,
    required double userLon,
  }) {
    if (!state.followMode || !autoZoomEnabled || _autoZoomPausedByManual) return;
    if (state.viewportSize == null || state.imageSize == null) return;

    Offset? targetImagePoint;
    double? targetLat;
    double? targetLon;

    if (state.routeImagePoints.length >= 2 && state.routeGpsPoints.length >= 2) {
      targetImagePoint = state.routeImagePoints.last;
      final lastRouteGps = state.routeGpsPoints.last;
      targetLat = lastRouteGps.dy;
      targetLon = lastRouteGps.dx;
    } else if (state.activeTarget != null &&
        state.activeTarget!.latitude != null &&
        state.activeTarget!.longitude != null) {
      targetImagePoint = Offset(
        state.activeTarget!.imageX,
        state.activeTarget!.imageY,
      );
      targetLat = state.activeTarget!.latitude;
      targetLon = state.activeTarget!.longitude;
    }

    if (targetImagePoint == null || targetLat == null || targetLon == null) {
      return;
    }

    final vp = state.viewportSize!;
    final crosshairScreen = state.crosshairScreenPoint;
    final targetScreen = imageToScreen(targetImagePoint);

    final distanceMeters = calculateDistance(
      userLat,
      userLon,
      targetLat,
      targetLon,
    );
    if (distanceMeters < autoZoomMinDistanceMeters) return;

    // Автомасштаб срабатывает когда целевая точка находится
    // в пределах видимой высоты экрана.
    final isVisibleOnScreen =
        targetScreen.dy >= 0 && targetScreen.dy <= vp.height;
    if (!isVisibleOnScreen) return;

    final maxStartY = vp.height * 0.5;
    if (autoZoomStartY > maxStartY) {
      autoZoomStartY = maxStartY.round();
      SharedPreferences.getInstance().then((prefs) {
        prefs.setInt(AppConstants.prefAutoZoomStartY, autoZoomStartY);
      });
    }

    final currentScreenDist = (targetScreen - crosshairScreen).distance;
    final desiredScreenDist = crosshairScreen.dy - autoZoomStartY;
    if (currentScreenDist <= 1.0 ||
        desiredScreenDist <= 1.0 ||
        currentScreenDist >= desiredScreenDist) {
      return;
    }

    final currentScale = state.transformState.scale;
    final factor = desiredScreenDist / currentScreenDist;
    final newScale = (currentScale * factor).clamp(
      AppConstants.minMapScale,
      AppConstants.maxMapScale,
    );
    if ((newScale - currentScale).abs() < 1e-5) return;

    centerMapOnUser(overrideScale: newScale);
  }

  void enableFollowMode({double? userLat, double? userLon}) {
    if (state.workingPair == null && !_isPhotoSeverActive()) {
      showSnackBar(
        'Режим сопровождения доступен только после привязки карты (добавьте минимум 2 точки привязки)',
      );
      return;
    }
    _autoZoomPausedByManual = false;
    setState(() {
      state.followMode = true;
      state.crosshairInCenter = false;
    });
    _recalculateCrosshairImagePoint();
    centerMapOnUser();
    applyHeadingRotation();
    if (userLat != null && userLon != null) {
      applyAutoZoomToTarget(userLat: userLat, userLon: userLon);
    }
  }

  void disableFollowMode() {
    _autoZoomPausedByManual = false;
    setState(() {
      state.followMode = false;
      state.crosshairInCenter = true;
    });
    _recalculateCrosshairImagePoint();
  }

  void toggleFollowMode({double? userLat, double? userLon}) {
    if (!state.followMode && state.workingPair == null && !_isPhotoSeverActive()) {
      showSnackBar('Режим сопровождения доступен только после привязки карты');
      return;
    }
    if (state.followMode) {
      disableFollowMode();
    } else {
      enableFollowMode(userLat: userLat, userLon: userLon);
    }
  }

  void centerMapOnUser({double? overrideScale}) {
    final imagePoint = state.currentUserImagePoint;
    if (imagePoint == null || state.viewportSize == null) return;

    final crosshairScreen = state.crosshairScreenPoint;
    final vp = state.viewportSize!;
    final vpCenter = Offset(vp.width / 2, vp.height / 2);
    final targetTranslation = crosshairScreen - vpCenter;

    final t = state.transformState;
    final effectiveScale = overrideScale ?? t.scale;
    final imageSize = state.imageSize;
    if (imageSize == null) return;

    final local =
        imagePoint - Offset(imageSize.width / 2, imageSize.height / 2);
    final scaled = local * effectiveScale;

    final angle = t.rotationRadians;
    final cos = math.cos(angle);
    final sin = math.sin(angle);
    final rotated = Offset(
      scaled.dx * cos - scaled.dy * sin,
      scaled.dx * sin + scaled.dy * cos,
    );

    final newTranslation = targetTranslation - rotated;

    setState(() {
      state.transformState = t.copyWith(
        scale: effectiveScale,
        translation: newTranslation,
      );
    });
  }

  void enableRotateMode() {
    setState(() {
      state.rotateMode = true;
    });
    _resetRotateModeTimer();
  }

  void disableRotateMode() {
    state.rotateModeTimer?.cancel();
    setState(() {
      state.rotateMode = false;
    });
  }

  void resetRotateModeTimer() {
    _resetRotateModeTimer();
  }

  void _resetRotateModeTimer() {
    state.rotateModeTimer?.cancel();
    if (!state.rotateMode) return;
    if (rotateModeTimeoutMs <= 0) return;
    state.rotateModeTimer = Timer(
      Duration(milliseconds: rotateModeTimeoutMs),
      () {
        if (state.isDisposed) return;
        setState(() {
          state.rotateMode = false;
          state.rotateModeTimer = null;
        });
      },
    );
  }

  void applyHeadingRotation() {
    if (!state.followMode ||
        state.magneticHeading == null ||
        (state.workingPair == null && !_isPhotoSeverActive())) {
      return;
    }

    isAutoRotating = true;

    // Используем магнитный курс, так как карта ориентирована магнитным севером вверх
    final magneticHeadingRad = (state.magneticHeading ?? 0) * (math.pi / 180);
    final targetRotation = -magneticHeadingRad + state.mapRotation;
    // ... остальной код (current, pivotImage и т.д.) без изменений

    final current = state.transformState;
    final pivotImage = screenToImage(state.crosshairScreenPoint);

    final tempTransform = current.copyWith(rotationRadians: targetRotation);
    final oldTransform = state.transformState;
    state.transformState = tempTransform;
    final pivotScreenAfterRotate = imageToScreen(pivotImage);
    state.transformState = oldTransform;

    final delta = state.crosshairScreenPoint - pivotScreenAfterRotate;
    final newTranslation = current.translation + delta;

    updateTransform(
      current.copyWith(
        rotationRadians: targetRotation,
        translation: newTranslation,
      ),
    );

    isAutoRotating = false;
  }
  void _recalculateCrosshairImagePoint() {
    setState(() {
      state.recalculateCrosshairImagePoint(screenToImage);
    });
  }

    bool _isPhotoSeverActive() {
    final project = state.project;
    return project != null && project.photoSeverLinePixels > 0;
  }
}
