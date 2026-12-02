import 'dart:async';

import 'package:flutter/material.dart';
import 'package:gps_info/gps_info.dart';
import '../utils/app_constants.dart';
import '../log_entry.dart';

// Режимы компаса
enum CompassMode { auto, magnetic, gps }

/// Состояние главного экрана.
///
/// ВНИМАНИЕ: обычные поля и ValueNotifier смешаны исторически.
/// Часть значений обновляется через setState (waypoint, target, logItems),
/// часть — через ValueNotifier (gpsDataNotifier, headingNotifier и т.д.).
/// Это не ошибка, а следствие эволюции кода: сначала всё было на setState,
/// затем для часто меняющихся значений добавили ValueNotifier.
/// Не рефакторить без явной необходимости — затрагивает все контроллеры
/// и экраны, риск сломать работающее выше пользы.
class HomeState {
  final ValueNotifier<GpsData> gpsDataNotifier = ValueNotifier(GpsData());
  final ValueNotifier<double> headingNotifier = ValueNotifier(0);
  final ValueNotifier<double> accuracyNotifier = ValueNotifier(0);
  final ValueNotifier<int> calibrationProgressNotifier = ValueNotifier(0);
  final ValueNotifier<bool> headingValidNotifier = ValueNotifier(true);
  final ValueNotifier<bool> isGpsCompassActiveNotifier = ValueNotifier(false);
  final ValueNotifier<bool> calibrationStaleNotifier = ValueNotifier(false);

  // Режим компаса
  CompassMode compassMode = CompassMode.auto;

  // Скорость автопереключения км/ч
  double autoSwitchSpeedKmh = AppConstants.autoSwitchSpeedDefaultKmh;

  double magneticDeclination = 0.0;
  final ValueNotifier<double> magneticDeclinationNotifier =
      ValueNotifier(0.0);
  bool useManualDeclination = false;

  // Настройки озвучки
  bool announceTargetEnabled = true;
  bool announceScreenOffEnabled = false;

  GpsData? waypoint;
  final ValueNotifier<double?> distanceToWaypoint = ValueNotifier(null);
  final ValueNotifier<double?> bearingToWaypoint = ValueNotifier(null);

  Map<String, double>? target;
  final ValueNotifier<double?> distanceToTarget = ValueNotifier(null);
  final ValueNotifier<double?> bearingToTarget = ValueNotifier(null);

  List<LogItem> logItems = [];
  Timer? uiUpdateTimer;

  int uiUpdatePeriod = 250;

  // Запись трека
  bool isRecordingTrack = false;
  final ValueNotifier<bool> isRecordingTrackNotifier = ValueNotifier(false);

  /// Счётчик записанных точек. Увеличивается с каждым GPS-пакетом
  /// во время записи. Используется для мигания кнопки.
  final ValueNotifier<int> trackPointTickNotifier = ValueNotifier(0);

  /// Текст подсказки для кнопки записи трека.
  final ValueNotifier<String> trackTooltipNotifier = ValueNotifier('Начать запись');

  /// Пройденная дистанция текущего записываемого трека (в метрах).
  final ValueNotifier<double> recordedTrackDistanceNotifier = ValueNotifier(0.0);

  /// Время старта текущего записываемого трека (null, если запись не идёт).
  final ValueNotifier<DateTime?> recordedTrackStartTimeNotifier =
      ValueNotifier(null);

  void disposeNotifiers() {
    gpsDataNotifier.dispose();
    headingNotifier.dispose();
    magneticDeclinationNotifier.dispose();
    accuracyNotifier.dispose();
    calibrationProgressNotifier.dispose();
    distanceToWaypoint.dispose();
    bearingToWaypoint.dispose();
    distanceToTarget.dispose();
    bearingToTarget.dispose();
    headingValidNotifier.dispose();
    isGpsCompassActiveNotifier.dispose();
    calibrationStaleNotifier.dispose();
    isRecordingTrackNotifier.dispose();
    trackPointTickNotifier.dispose();
    trackTooltipNotifier.dispose();
    recordedTrackDistanceNotifier.dispose();
    recordedTrackStartTimeNotifier.dispose();
  }
}