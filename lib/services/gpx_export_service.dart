import 'dart:io';

class GpxExportService {
  static Future<void> exportGpx({
    required List<(int number, String time, double lat, double lon)> waypoints,
    required List<(String time, double lat, double lon)> trackPoints,
    required String outputPath,
  }) async {
    final buffer = StringBuffer();

    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln('<gpx version="1.1" creator="Compass40">');

    // --- 1. Waypoints: КП из независимого CSV-файла ---
    for (final (number, time, latVal, lonVal) in waypoints) {
      final lat = latVal.toStringAsFixed(6);
      final lon = lonVal.toStringAsFixed(6);
      final name = 'КП$number';
      buffer.writeln('  <wpt lat="$lat" lon="$lon">');
      buffer.writeln('    <time>$time</time>');
      buffer.writeln('    <name>$name</name>');
      buffer.writeln('  </wpt>');
    }

    // --- 3. Трек (из CSV) ---
    if (trackPoints.isNotEmpty) {
      final fileName = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .replaceAll('.', '-');
      buffer.writeln('  <trk>');
      buffer.writeln('    <name>$fileName</name>');
      buffer.writeln('    <trkseg>');
      for (final (time, lat, lon) in trackPoints) {
        final latStr = lat.toStringAsFixed(6);
        final lonStr = lon.toStringAsFixed(6);
        buffer.writeln(
          '<trkpt lat="$latStr" lon="$lonStr"><time>$time</time></trkpt>',
        );
      }
      buffer.writeln('    </trkseg>');
      buffer.writeln('  </trk>');
    }

    buffer.writeln('</gpx>');

    final file = File(outputPath);
    await file.writeAsString(buffer.toString());
  }
}
