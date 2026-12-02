import 'package:flutter/material.dart';

import '../screens/about_screen.dart';
import '../screens/log_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/target_screen.dart';
import '../utils/geo_utils.dart';
import 'home_logic.dart';
import 'home_state.dart';

class HomeNavigationActions {
  final BuildContext context;
  final HomeState state;
  final HomeLogic logic;

  HomeNavigationActions({
    required this.context,
    required this.state,
    required this.logic,
  });

  void openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const SettingsScreen()),
    ).then((_) => logic.reloadSettings());
  }

  void openAbout() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AboutScreen()),
    );
  }

  Future<void> handleVerticalDragEnd(DragEndDetails details) async {
    final velocity = details.primaryVelocity;
    if (velocity == null) return;
    if (velocity < 0) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (c) => LogScreen(logItems: state.logItems)),
      ).then((_) => logic.loadLogEntries());
    } else if (details.primaryVelocity! > 0) {
      // Сохраняем текущие GPS-координаты в локальную переменную перед переходом
      final startGpsData = state.gpsDataNotifier.value;

      final result = await Navigator.push<Map<String, dynamic>>(
        context,
        MaterialPageRoute(builder: (context) => const TargetScreen()),
      );

      if (result == null) return;

      final useClipboardAsBase = result['useClipboardAsBase'] as bool? ?? false;

      double startLat, startLon;
      if (useClipboardAsBase) {
        startLat = result['base_latitude'] as double;
        startLon = result['base_longitude'] as double;
      } else {
        if (startGpsData.latitude == null || startGpsData.longitude == null) {
          return;
        }
        startLat = startGpsData.latitude!;
        startLon = startGpsData.longitude!;
      }
      final magneticAzimuth = result['azimuth'] as double;
      final trueBearing =
          (magneticAzimuth + state.magneticDeclination + 360) % 360;

      final coords = calculateTargetCoordinates(
        startLat: startLat,
        startLon: startLon,
        distanceMeters: result['distance'] as double,
        trueBearingDegrees: trueBearing,
      );

      await logic.setTargetFromHome(coords);

      await logic.addTargetCreationLogEntry(
        baseLatitude: startLat,
        baseLongitude: startLon,
        azimuth: magneticAzimuth,
        distance: result['distance'] as double,
        targetLatitude: coords['latitude']!,
        targetLongitude: coords['longitude']!,
      );
    }
  }
}
