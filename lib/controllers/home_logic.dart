// ignore_for_file: avoid_print

import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:gps_info/gps_info.dart';
import '../services/log_service.dart';
import '../services/sensor_service.dart';
import '../services/gps_manager.dart';
import '../services/gps_compass_service.dart';
import '../services/track_recorder.dart';
import '../services/gpx_export_service.dart';
import '../utils/geo_utils.dart';
import 'home_state.dart';
import '../services/file_logger.dart';
import '../services/background_tracker.dart';
import '../services/compass_service.dart';
import '../services/screen_state_service.dart';
import '../services/tts_service.dart';
import '../utils/announce_utils.dart';
import '../utils/app_constants.dart';
import 'announcer_controller.dart';
import 'map_screen_controller.dart';
import '../services/navigation_method_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HomeLogic {
  final HomeState state;
  final void Function(VoidCallback fn) setState;
  final LogService logService;
  final SensorService sensorService;
  final GpsManager _gpsManager = GpsManager();
  final CompassService _compassService = CompassService();

  StreamSubscription<GpsData>? _gpsSubscription;
  StreamSubscription? _headingSubscription;

  final TrackRecorder _trackRecorder = TrackRecorder();
  bool _wasTrackRecovered = false;
  bool get wasTrackRecovered => _wasTrackRecovered;
  bool _disposed = false;

  Timer? _announceTimer;
  int _announcePeriod = 0;
  GpsData? _screenOffStartPoint;

  // Статистика текущего трека
  DateTime? _trackStartTime;
  double _trackLength = 0.0;
  double? _lastTrackLat;
  double? _lastTrackLon;
  int _trackPointCount = 0;

  HomeLogic({
    required this.state,
    required this.setState,
    required this.logService,
    required this.sensorService,
  });

  Future<void> init() async {
    await FileLogger.init();
    FileLogger.writeLog('Compass40 start');

    await _loadAllSettings();
    await loadLogEntries();
    await _checkAndRecoverTrack();
    await _initServicesAndPermissions();

    ScreenStateService().start();
    ScreenStateService().isScreenOn.addListener(_onScreenStateChanged);
    await TtsService().init();
    AnnouncerController().register(_handleAnnounceIntent);
    await _applyCompassMode(state.compassMode);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;

    FileLogger.writeLog('Compass40 stop');

    _gpsSubscription?.cancel();
    _gpsSubscription = null;
    _headingSubscription?.cancel();

    _announceTimer?.cancel();
    _announceTimer = null;
    AnnouncerController().unregister();
    ScreenStateService().isScreenOn.removeListener(_onScreenStateChanged);
    _gpsManager.stop();
    _compassService.stop();
    ScreenStateService().stop();
    state.uiUpdateTimer?.cancel();
    GpsCompassService.instance.bearingNotifier.removeListener(
      _onGpsBearingChanged,
    );
    GpsCompassService.instance.isActiveNotifier.removeListener(
      _onGpsActiveChanged,
    );
    state.disposeNotifiers();
  }

  Future<void> _loadAllSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _announcePeriod = prefs.getInt(AppConstants.prefAnnouncePeriod) ?? 0;
    _restartAnnounceTimer();

    final settings = await sensorService.loadSettings();
    setState(() {
      state.announceTargetEnabled =
          prefs.getBool(AppConstants.prefAnnounceTargetEnabled) ?? true;
      state.announceScreenOffEnabled =
          prefs.getBool(AppConstants.prefAnnounceScreenOffEnabled) ?? false;
      state.useManualDeclination = settings.useManualDeclination;
      state.magneticDeclination = settings.magneticDeclination;
      state.magneticDeclinationNotifier.value = settings.magneticDeclination;
      state.uiUpdatePeriod = settings.uiUpdatePeriod;
      state.compassMode = settings.compassMode;
      state.autoSwitchSpeedKmh = settings.autoSwitchSpeedKmh;
    });
    _compassService.updateSettings(settings);
    startUiUpdateTimer();
    _onGpsActiveChanged();
  }

  Future<void> reloadSettings() async {
    await FileLogger.reloadSetting();
    await _loadAllSettings();
    await _applyCompassMode(state.compassMode);
    final settings = await sensorService.loadSettings();
    GpsCompassService.instance.updateSettings(settings);
    _compassService.updateSettings(settings);
    // Перечитываем журнал: он мог быть очищен при удалении карты.
    await loadLogEntries();
  }

Future<void> setCompassMode(CompassMode mode) async {
  setState(() {
    state.compassMode = mode;
  });
  await sensorService.saveCompassMode(mode);
  await _applyCompassMode(mode);
}

  Future<void> setAutoSwitchSpeed(double speedKmh) async {
    setState(() {
      state.autoSwitchSpeedKmh = speedKmh;
    });
    await sensorService.saveAutoSwitchSpeed(speedKmh);
  }

  Future<void> _initServicesAndPermissions() async {
    if (await sensorService.requestLocationPermission()) {
      startBackgroundService();
      await _subscribeToGpsDataStream();
    }
  }

  void _updateTrackTooltip() {
    if (_trackStartTime == null) return;
    final duration = DateTime.now().difference(_trackStartTime!);
    final h = duration.inHours;
    final m = duration.inMinutes % 60;
    final s = duration.inSeconds % 60;
    final timeStr = h > 0 ? '$hч $mм $sс' : '$mм $sс';
    final distStr = _trackLength >= 1000
        ? '${(_trackLength / 1000).toStringAsFixed(2)} км'
        : '${_trackLength.round()} м';

    state.trackTooltipNotifier.value =
        'Точек: $_trackPointCount\nДлина: $distStr\nВремя: $timeStr';
  }

  Future<void> _subscribeToGpsDataStream() async {
    final settings = await sensorService.loadSettings();
    _gpsManager.start(settings.gpsInterval);
    _gpsSubscription = _gpsManager.gpsStream.listen(
      (gpsData) {
        state.gpsDataNotifier.value = gpsData;
        // Если идёт запись, обновляем статистику.
        if (state.isRecordingTrack &&
            gpsData.latitude != null &&
            gpsData.longitude != null) {
          if (_lastTrackLat != null && _lastTrackLon != null) {
            _trackLength += calculateDistance(
              _lastTrackLat!,
              _lastTrackLon!,
              gpsData.latitude!,
              gpsData.longitude!,
            );
          }
          _lastTrackLat = gpsData.latitude;
          _lastTrackLon = gpsData.longitude;
          _trackPointCount++;

          state.recordedTrackDistanceNotifier.value = _trackLength;
          state.trackPointTickNotifier.value++;
          _updateTrackTooltip();
        }
        if (!state.useManualDeclination) {
          final decl = gpsData.magneticDeclination ?? 0.0;
          setState(() {
            state.magneticDeclination = decl;
            state.magneticDeclinationNotifier.value = decl;
          });
        }
      },
      onError: (error) {
        FileLogger.writeLog('ERROR [HomeLogic.gpsStream]: $error');
      },
      onDone: () {
        FileLogger.writeLog('WARN [HomeLogic.gpsStream]: stream closed');
      },
    );
  }

  void startUiUpdateTimer() {
    state.uiUpdateTimer?.cancel();
    state.uiUpdateTimer = Timer.periodic(
      Duration(milliseconds: state.uiUpdatePeriod),
      (timer) {
        _calculateWaypointData();
        _calculateTargetData();
      },
    );
  }

  void _calculateWaypointData() {
    if (state.waypoint == null ||
        state.waypoint!.latitude == null ||
        state.waypoint!.longitude == null) {
      return;
    }

    final nowData = state.gpsDataNotifier.value;
    if (nowData.latitude == null || nowData.longitude == null) {
      return;
    }

    final navData = calculateNavigationData(
      fromLat: state.waypoint!.latitude!,
      fromLon: state.waypoint!.longitude!,
      toLat: nowData.latitude!,
      toLon: nowData.longitude!,
      magneticDeclination: state.magneticDeclination,
    );
    state.distanceToWaypoint.value = navData.distanceMeters;
    state.bearingToWaypoint.value = navData.magneticBearing;
  }

  void _calculateTargetData() {
    if (state.target == null) return;

    final nowData = state.gpsDataNotifier.value;
    if (nowData.latitude == null || nowData.longitude == null) {
      return;
    }

    final navData = calculateNavigationData(
      fromLat: nowData.latitude!,
      fromLon: nowData.longitude!,
      toLat: state.target!['latitude']!,
      toLon: state.target!['longitude']!,
      magneticDeclination: state.magneticDeclination,
    );
    state.distanceToTarget.value = navData.distanceMeters;
    state.bearingToTarget.value = navData.magneticBearing;
  }

  Future<void> loadLogEntries() async {
    final items = await logService.loadLogEntries();
    setState(() => state.logItems = items);
  }

  Future<void> setWaypoint() async {
    final gps = state.gpsDataNotifier.value;
    if (gps.latitude == null || gps.longitude == null) return;

    final wpNumber = await _trackRecorder.addWaypoint(
      gps.latitude!,
      gps.longitude!,
      DateTime.now(),
    );

    final result = await logService.setWaypoint(
      currentLogItems: state.logItems,
      currentGpsData: gps,
      magneticDeclination: state.magneticDeclination,
      forcedNumber: wpNumber,
    );
    if (result == null) return;
    setState(() {
      state.logItems = result.logItems;
      state.waypoint = result.waypoint;
    });
    await MapScreenController().onWaypointAdded();
  }

  Future<void> clearWaypoint() async {
    final result = await logService.clearWaypoint(
      currentLogItems: state.logItems,
      currentGpsData: state.gpsDataNotifier.value,
      magneticDeclination: state.magneticDeclination,
    );
    setState(() {
      state.logItems = result.logItems;
      state.waypoint = result.waypoint;
      state.distanceToWaypoint.value = null;
      state.bearingToWaypoint.value = null;
    });
  }

  void clearTarget() {
    setState(() {
      state.target = null;
      state.distanceToTarget.value = null;
      state.bearingToTarget.value = null;
    });
    unawaited(NavigationMethodService.clearActiveTarget());
    MapScreenController().cancelActiveTarget();
  }

  void cancelExternalNavigation() {
    clearTarget();
  }

  void _onScreenStateChanged() {
    if (ScreenStateService().isScreenOn.value) {
      _screenOffStartPoint = null;
    } else {
      final gps = state.gpsDataNotifier.value;
      if (gps.latitude != null && gps.longitude != null) {
        _screenOffStartPoint = gps;
      }
    }
  }

  /// Обработчик интента ACTION_VOICE_HINT.
  Future<void> _handleAnnounceIntent({int? period}) async {
    if (period != null) {
      _announcePeriod += period;
      if (_announcePeriod < 0) _announcePeriod = 0;
      _restartAnnounceTimer();
      await _saveAnnouncePeriod();
      await _announcePeriodStatus();
      return;
    }
    // Ручной вызов сбрасывает таймер автоозвучки:
    // следующий автоматический тик — через T секунд от текущего момента.
    _restartAnnounceTimer();
    await _announceOnce(manual: true);
  }

  Future<void> _saveAnnouncePeriod() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(AppConstants.prefAnnouncePeriod, _announcePeriod);
  }

  void _restartAnnounceTimer() {
    _announceTimer?.cancel();
    _announceTimer = null;
    if (_announcePeriod <= 0) return;
    _announceTimer = Timer.periodic(
      Duration(seconds: _announcePeriod),
      (_) => _announceOnce(),
    );
  }

  /// Озвучивает текущее состояние автоозвучки.
  /// Работает всегда, независимо от экрана и GPS. Ограничения задаются в Tasker.
  Future<void> _announcePeriodStatus() async {
    final text = _announcePeriod > 0
        ? 'Автоозвучка $_announcePeriod секунд'
        : 'Автоозвучка выключена';
    await TtsService().speak(text);
  }

  /// Разовая озвучка состояния цели.
  /// Дистанция и азимут считаются в момент озвучки из свежих данных GPS,
  /// а не берутся из notifier'ов (они не обновляются при выключенном экране).
  /// [manual] = true — вызов по интенту без параметра.
  Future<void> _announceOnce({bool manual = false}) async {
    if (ScreenStateService().isScreenOn.value) return;

    final gps = state.gpsDataNotifier.value;
    if (gps.latitude == null || gps.longitude == null) return;

    // Общая проверка скорости для всех типов озвучки.
    final speedKmh = (gps.speed ?? 0) * 3.6;
    if (speedKmh < state.autoSwitchSpeedKmh) {
      if (manual) await TtsService().speak('Начните движение');
      return;
    }

    final target = state.target;

    // Если есть цель и включена озвучка цели — озвучиваем её.
    if (state.announceTargetEnabled && target != null) {
      final heading = GpsCompassService.instance.bearingNotifier.value;
      if (heading == null) return;

      final nav = calculateNavigationData(
        fromLat: gps.latitude!,
        fromLon: gps.longitude!,
        toLat: target['latitude']!,
        toLon: target['longitude']!,
        magneticDeclination: state.magneticDeclination,
      );

      final phrase = buildAnnouncePhrase(
        distanceMeters: nav.distanceMeters,
        bearingToTarget: nav.magneticBearing,
        currentHeading: heading,
      );
      await TtsService().speak(phrase);
      return;
    }

    // Если цели нет (или озвучка цели выключена), но включена дистанция скрин-офф.
    if (state.announceScreenOffEnabled && _screenOffStartPoint != null) {
      final dist = calculateDistance(
        _screenOffStartPoint!.latitude!,
        _screenOffStartPoint!.longitude!,
        gps.latitude!,
        gps.longitude!,
      );
      final roundedDist = (dist / 10).round() * 10;
      await TtsService().speak('$roundedDist');
      return;
    }

    // Если ничего не подошло, но это ручной вызов — сообщаем об отсутствии цели.
    if (manual && target == null) {
      await TtsService().speak('Нет цели');
    }
  }

  Future<void> addTargetCreationLogEntry({
    required double baseLatitude,
    required double baseLongitude,
    required double azimuth,
    required double distance,
    required double targetLatitude,
    required double targetLongitude,
  }) async {
    final items = await logService.addTargetCreationLogEntry(
      currentLogItems: state.logItems,
      baseLatitude: baseLatitude,
      baseLongitude: baseLongitude,
      azimuth: azimuth,
      distance: distance,
      targetLatitude: targetLatitude,
      targetLongitude: targetLongitude,
    );
    setState(() => state.logItems = items);
  }

  void setTarget(Map<String, double>? target) {
    setState(() => state.target = target);
  }

  Future<void> setTargetFromHome(Map<String, double> coords) async {
    setTarget(coords);
    final lat = coords['latitude'];
    final lon = coords['longitude'];
    if (lat != null && lon != null) {
      final defaultMethodId = await NavigationMethodService.getDefaultMethodId();
      await NavigationMethodService.saveActiveTarget(
        PersistedTargetData(
          latitude: lat,
          longitude: lon,
          methodId: defaultMethodId,
        ),
      );
    }
  }

  Future<void> startNavigationFromExternal(
    double latitude,
    double longitude,
  ) async {
    final currentGps = state.gpsDataNotifier.value;
    if (currentGps.latitude == null || currentGps.longitude == null) {
      return;
    }

    final nav = calculateNavigationData(
      fromLat: currentGps.latitude!,
      fromLon: currentGps.longitude!,
      toLat: latitude,
      toLon: longitude,
      magneticDeclination: state.magneticDeclination,
    );

    setTarget({'latitude': latitude, 'longitude': longitude});

    await addTargetCreationLogEntry(
      baseLatitude: currentGps.latitude!,
      baseLongitude: currentGps.longitude!,
      azimuth: nav.magneticBearing,
      distance: nav.distanceMeters,
      targetLatitude: latitude,
      targetLongitude: longitude,
    );
  }

  Future<void> _checkAndRecoverTrack() async {
    final wasRecording = await TrackRecorder.recoverIfNeeded();
    if (wasRecording) {
      await _trackRecorder.initializeForRecovery();

      // Восстанавливаем статистику
      final points = await _trackRecorder.getTrackPoints();
      if (points.isNotEmpty) {
        _trackPointCount = points.length;
        _trackLength = 0.0;
        for (int i = 1; i < points.length; i++) {
          _trackLength += calculateDistance(
            points[i - 1].$2,
            points[i - 1].$3,
            points[i].$2,
            points[i].$3,
          );
        }
        _lastTrackLat = points.last.$2;
        _lastTrackLon = points.last.$3;
        _trackStartTime = DateTime.parse(points.first.$1).toLocal();
        state.recordedTrackDistanceNotifier.value = _trackLength;
        state.recordedTrackStartTimeNotifier.value = _trackStartTime;
        _updateTrackTooltip();
      } else {
        _trackStartTime = DateTime.now();
        state.recordedTrackDistanceNotifier.value = 0.0;
        state.recordedTrackStartTimeNotifier.value = _trackStartTime;
      }

      setState(() {
        state.isRecordingTrack = true;
        state.isRecordingTrackNotifier.value = true;
      });
      _wasTrackRecovered = true;
    }
  }

  Future<void> toggleTrackRecording() async {
    if (state.isRecordingTrack) {
      await _trackRecorder.stop();
      _trackStartTime = null;
      _trackLength = 0.0;
      _lastTrackLat = null;
      _lastTrackLon = null;
      _trackPointCount = 0;
      setState(() {
        state.isRecordingTrack = false;
        state.isRecordingTrackNotifier.value = false;
        state.recordedTrackDistanceNotifier.value = 0.0;
        state.recordedTrackStartTimeNotifier.value = null;
        state.trackTooltipNotifier.value = 'Начать запись';
      });
      updateNotification(content: 'Запись трэка остановлена');
      MapScreenController().onRecordingStopped();
    } else {
      await _trackRecorder.start();
      _trackStartTime = DateTime.now();
      _trackLength = 0.0;
      _lastTrackLat = null;
      _lastTrackLon = null;
      _trackPointCount = 0;
      setState(() {
        state.isRecordingTrack = true;
        state.isRecordingTrackNotifier.value = true;
        state.recordedTrackDistanceNotifier.value = 0.0;
        state.recordedTrackStartTimeNotifier.value = _trackStartTime;
        state.trackTooltipNotifier.value = 'Запись трека...';
      });
      updateNotification(content: 'Идёт запись трэка...');
      MapScreenController().onRecordingStarted();
    }
  }

  Future<void> finalizeTrackAndExport() async {
    await _trackRecorder.stop();
    final trackPoints = await _trackRecorder.getTrackPoints();
    final waypoints = await _trackRecorder.getWaypoints();
    if (trackPoints.isEmpty && waypoints.isEmpty) {
      await _trackRecorder.clear();
      return;
    }

    final dir = Directory(
      '${AppConstants.externalDownloadDir}/${AppConstants.compassFolderName}',
    );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final now = DateTime.now();
    final fileName =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}-${now.minute.toString().padLeft(2, '0')}-${now.second.toString().padLeft(2, '0')}.gpx';
    final filePath = '${dir.path}/$fileName';

    await GpxExportService.exportGpx(
      waypoints: waypoints,
      trackPoints: trackPoints,
      outputPath: filePath,
    );

    await _trackRecorder.clear();
  }

  String getAccuracyText(double accuracy) {
    switch (accuracy.toInt()) {
      case 0:
        return 'нет данных';
      case 1:
        return 'Калибровка: нет';
      case 2:
        return 'Калибровка: средняя';
      case 3:
        return 'Калибровка: ОК';
      default:
        return 'Инициализация...';
    }
  }

  Color getAccuracyStatusColor(double accuracy) {
    switch (accuracy.toInt()) {
      case 0:
      case 1:
        return Colors.redAccent; // Красный флаг для сбитого компаса [health]
      case 2:
        return Colors.orangeAccent; // Оранжевый для средних помех
      case 3:
        return Colors.green; // Зеленый — всё идеально
      default:
        return Colors.grey;
    }
  }

  String getCardinalDirection(double heading) {
    if (heading >= 337.5 || heading < 22.5) return 'Север';
    if (heading >= 22.5 && heading < 67.5) return 'С-Восток';
    if (heading >= 67.5 && heading < 112.5) return 'Восток';
    if (heading >= 112.5 && heading < 157.5) return 'Ю-Восток';
    if (heading >= 157.5 && heading < 202.5) return 'Юг';
    if (heading >= 202.5 && heading < 247.5) return 'Ю-Запад';
    if (heading >= 247.5 && heading < 292.5) return 'Запад';
    if (heading >= 292.5 && heading < 337.5) return 'С-Запад';
    return '--';
  }

  String getCompassModeLabel() {
    switch (state.compassMode) {
      case CompassMode.magnetic:
        return 'Маг';
      case CompassMode.gps:
        return 'GPS';
      case CompassMode.auto:
        return 'Авто';
    }
  }

  bool _useGpsCompass() {
    return switch (state.compassMode) {
      CompassMode.magnetic => false,
      CompassMode.gps => true,
      CompassMode.auto => GpsCompassService.instance.isActiveNotifier.value,
    };
  }

  void _onGpsBearingChanged() {
    _updateHeadingFromGps(source: 'BEARING');
  }

  void _onGpsActiveChanged() {
    _updateHeadingFromGps(source: 'ACTIVE');
  }

  void _updateHeadingFromGps({required String source}) {
    final useGps = _useGpsCompass();
    final bearing = GpsCompassService.instance.bearingNotifier.value;

    state.isGpsCompassActiveNotifier.value = useGps;

    if (!useGps) {
      state.headingValidNotifier.value = true;
      return;
    }

    if (bearing != null) {
      state.headingNotifier.value = bearing;
      state.headingValidNotifier.value = true;
    } else {
      state.headingValidNotifier.value = false;
    }
  }

  void _onCompassData(CompassData data) {
    final useGps = _useGpsCompass();
    if (!useGps) {
      state.headingNotifier.value = data.heading;
    }
    state.accuracyNotifier.value = data.accuracy;
    state.calibrationProgressNotifier.value = data.calibrationProgress;
    state.calibrationStaleNotifier.value = data.calibrationStale;
  }

  Future<void> _applyCompassMode(CompassMode mode) async {
    final settings = await sensorService.loadSettings();

    switch (mode) {
      case CompassMode.magnetic:
        GpsCompassService.instance.stop();
        GpsCompassService.instance.bearingNotifier.removeListener(
          _onGpsBearingChanged,
        );
        GpsCompassService.instance.isActiveNotifier.removeListener(
          _onGpsActiveChanged,
        );
        if (_headingSubscription == null) {
          await _compassService.start();
          _headingSubscription = _compassService.dataStream.listen(
            _onCompassData,
          );
        }
        break;

      case CompassMode.gps:
        await _headingSubscription?.cancel();
        _headingSubscription = null;
        _compassService.stop();
        GpsCompassService.instance.start(settings);
        GpsCompassService.instance.bearingNotifier.removeListener(
          _onGpsBearingChanged,
        );
        GpsCompassService.instance.bearingNotifier.addListener(
          _onGpsBearingChanged,
        );
        GpsCompassService.instance.isActiveNotifier.removeListener(
          _onGpsActiveChanged,
        );
        GpsCompassService.instance.isActiveNotifier.addListener(
          _onGpsActiveChanged,
        );
        break;

      case CompassMode.auto:
        if (_headingSubscription == null) {
          await _compassService.start();
          _headingSubscription = _compassService.dataStream.listen(
            _onCompassData,
          );
        }
        GpsCompassService.instance.start(settings);
        GpsCompassService.instance.bearingNotifier.removeListener(
          _onGpsBearingChanged,
        );
        GpsCompassService.instance.bearingNotifier.addListener(
          _onGpsBearingChanged,
        );
        GpsCompassService.instance.isActiveNotifier.removeListener(
          _onGpsActiveChanged,
        );
        GpsCompassService.instance.isActiveNotifier.addListener(
          _onGpsActiveChanged,
        );
        break;
    }
    _onGpsActiveChanged();
  }
}
