import 'dart:async';
import 'package:flutter/material.dart';
import 'package:gps_info/gps_info.dart';
import 'package:intl/intl.dart';
import '../utils/app_constants.dart';

class FollowBadgeConfig {
  final bool showDistance;
  final bool showDuration;
  final bool showTime;
  final bool showSpeed;
  final int cycleIntervalSec;

  const FollowBadgeConfig({
    this.showDistance = true,
    this.showDuration = false,
    this.showTime = false,
    this.showSpeed = false,
    this.cycleIntervalSec = AppConstants.followBadgeCycleDefaultSec,
  });
}

enum _FollowMetric { distance, duration, time, speed }

/// Показывает расстояние от прицела до текущего положения пользователя в обычном
/// режиме и выбранные параметры движения в режиме сопровождения (followMode).
class MapScaleBadge extends StatefulWidget {
  final int totalCount;
  final int usedCount;
  final double? distanceMeters;

  final bool followMode;
  final FollowBadgeConfig followConfig;
  final ValueNotifier<GpsData> gpsDataNotifier;
  final ValueNotifier<bool> isRecordingTrackNotifier;
  final ValueNotifier<double> recordedTrackDistanceNotifier;
  final ValueNotifier<DateTime?> recordedTrackStartTimeNotifier;

  const MapScaleBadge({
    super.key,
    required this.totalCount,
    required this.usedCount,
    required this.distanceMeters,
    required this.followMode,
    required this.followConfig,
    required this.gpsDataNotifier,
    required this.isRecordingTrackNotifier,
    required this.recordedTrackDistanceNotifier,
    required this.recordedTrackStartTimeNotifier,
  });

  @override
  State<MapScaleBadge> createState() => _MapScaleBadgeState();
}

class _MapScaleBadgeState extends State<MapScaleBadge> {
  Timer? _cycleTimer;
  int _cycleIndex = 0;

  @override
  void initState() {
    super.initState();
    _restartCycleTimer();
  }

  @override
  void didUpdateWidget(covariant MapScaleBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.followMode != widget.followMode ||
        oldWidget.followConfig.cycleIntervalSec !=
            widget.followConfig.cycleIntervalSec ||
        oldWidget.followConfig.showDistance !=
            widget.followConfig.showDistance ||
        oldWidget.followConfig.showDuration !=
            widget.followConfig.showDuration ||
        oldWidget.followConfig.showTime != widget.followConfig.showTime ||
        oldWidget.followConfig.showSpeed != widget.followConfig.showSpeed) {
      _cycleIndex = 0;
      _restartCycleTimer();
    }
  }

  @override
  void dispose() {
    _cycleTimer?.cancel();
    super.dispose();
  }

  void _restartCycleTimer() {
    _cycleTimer?.cancel();
    _cycleTimer = null;
    if (!widget.followMode) return;

    final sec = widget.followConfig.cycleIntervalSec;
    if (sec <= 0) return;

    _cycleTimer = Timer.periodic(Duration(seconds: sec), (_) {
      if (!mounted) return;
      setState(() {
        _cycleIndex++;
      });
    });
  }

  Color _badgeTextColor() {
    if (widget.totalCount >= 3) {
      return Colors.green.shade900;
    } else if (widget.totalCount == 2 && widget.usedCount == 2) {
      return Colors.orange.shade900;
    } else {
      return Colors.red.shade900;
    }
  }

  List<_FollowMetric> _activeMetrics(bool isRecording) {
    final list = <_FollowMetric>[];
    if (widget.followConfig.showDistance && isRecording) {
      list.add(_FollowMetric.distance);
    }
    if (widget.followConfig.showDuration && isRecording) {
      list.add(_FollowMetric.duration);
    }
    if (widget.followConfig.showTime) {
      list.add(_FollowMetric.time);
    }
    if (widget.followConfig.showSpeed) {
      list.add(_FollowMetric.speed);
    }
    if (list.isEmpty) {
      list.add(_FollowMetric.speed);
    }
    return list;
  }

  String _formatFollowMetric(_FollowMetric metric) {
    switch (metric) {
      case _FollowMetric.distance:
        final dist = widget.recordedTrackDistanceNotifier.value;
        final distStr = dist >= 1000
            ? '${(dist / 1000).toStringAsFixed(2)} км'
            : '${dist.round()} м';
        return '🛤 $distStr';

      case _FollowMetric.duration:
        final start = widget.recordedTrackStartTimeNotifier.value;
        if (start == null) return '⏱ 00:00';
        final diff = DateTime.now().difference(start);
        final h = diff.inHours;
        final m = (diff.inMinutes % 60).toString().padLeft(2, '0');
        final s = (diff.inSeconds % 60).toString().padLeft(2, '0');
        return h > 0 ? '⏱ $h:$m:$s' : '⏱ $m:$s';

      case _FollowMetric.time:
        return '🕒 ${DateFormat('HH:mm').format(DateTime.now())}';

      case _FollowMetric.speed:
        final speedMs = widget.gpsDataNotifier.value.speed ?? 0.0;
        final speedKmh = speedMs * 3.6;
        return '🚀 ${speedKmh.toStringAsFixed(1)} км/ч';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.totalCount == 0) return const SizedBox.shrink();

    final textColor = _badgeTextColor();

    if (!widget.followMode) {
      final String valueText = widget.distanceMeters != null
          ? (widget.distanceMeters! >= 1000
                ? '${(widget.distanceMeters! / 1000).toStringAsFixed(1)} км'
                : '${widget.distanceMeters!.round()} м')
          : '---';

      return Tooltip(
        message: 'Расстояние от прицела до текущего положения',
        child: _buildChip('📏 $valueText', textColor),
      );
    }

    return AnimatedBuilder(
      animation: Listenable.merge([
        widget.gpsDataNotifier,
        widget.isRecordingTrackNotifier,
        widget.recordedTrackDistanceNotifier,
        widget.recordedTrackStartTimeNotifier,
      ]),
      builder: (context, _) {
        final isRecording = widget.isRecordingTrackNotifier.value;
        final metrics = _activeMetrics(isRecording);
        final currentMetric = metrics[_cycleIndex % metrics.length];
        return _buildChip(_formatFollowMetric(currentMetric), textColor);
      },
    );
  }

  Widget _buildChip(String text, Color textColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(128),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: textColor,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
