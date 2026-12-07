import 'package:flutter/widgets.dart';
import 'package:compass40/controllers/map_screen_logic.dart';
import 'dart:async';

class MapScreenController {
  static final MapScreenController _instance = MapScreenController._();
  factory MapScreenController() => _instance;
  MapScreenController._();

  MapScreenLogic? _logic;

  void register(MapScreenLogic logic) {
    _logic = logic;
  }

  void unregister() {
    _logic = null;
  }

  void zoomIn() {
    _logic?.zoomIn();
  }

  void zoomOut() {
    _logic?.zoomOut();
  }

  void toggleFollowMode() {
    _logic?.toggleFollowMode();
  }

  void nextCalibrationMode() {
    unawaited(_logic?.nextCalibrationMode() ?? Future.value());
  }

  void cancelActiveTarget() {
    _logic?.cancelActiveTarget();
  }

  void onRecordingStarted() {
    _logic?.onRecordingStarted();
  }

  void onRecordingStopped() {
    _logic?.onRecordingStopped();
  }

  Future<void> onWaypointAdded() async {
    await _logic?.trackManager.loadWaypointsFromCsv();
  }

  void panBy(Offset delta) {
    _logic?.panBy(delta);
  }

  void protectAutoAnchor() {
    _logic?.protectAutoAnchor();
  }
}
