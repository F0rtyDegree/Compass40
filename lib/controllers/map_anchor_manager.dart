// ignore_for_file: avoid_print

import 'dart:io';
import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:xml/xml.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gps_info/gps_info.dart';
import '../models/map_anchor.dart';
import '../models/map_project.dart';
import '../services/map_calibration_service.dart';
import '../services/map_storage_service.dart';
import '../services/locus_xml_auto_saver.dart';
import 'map_screen_state.dart';
import '../utils/geo_utils.dart';

/// Управляет точками привязки (якорями) на карте: добавление, удаление,
/// выбор режима калибровки, работа с GPX-файлами.
class MapAnchorManager {
  final MapCalibrationService calibrationService;
  final MapStorageService storageService;
  final MapScreenState state;
  final void Function(VoidCallback fn) setState;
  final void Function(String message) showSnackBar;
  final Function(double lat, double lon, double? distance, DateTime createdAt)?
  onAnchorAdded;
  final VoidCallback? onStartPhotoSever;
  final Future<void> Function()? onSetWaypoint;

  List<Map<String, String>>? cachedGpxPoints;

  final void Function({bool enableFollow}) onAnchorsChanged;
  final Future<void> Function({bool restartNavigation}) onRecalculateTargets;
  final Offset Function(Offset screenPoint) screenToImage;
  final void Function(Offset imagePoint)? onCenterOnImagePoint;

  MapAnchorManager({
    required this.calibrationService,
    required this.storageService,
    required this.state,
    required this.setState,
    required this.showSnackBar,
    required this.onAnchorsChanged,
    required this.onRecalculateTargets,
    required this.screenToImage,
    this.onCenterOnImagePoint,
    this.onAnchorAdded,
    this.onStartPhotoSever,
    this.onSetWaypoint,
  });

  /// Сохраняет список точек из GPX в проект для быстрого доступа.
  Future<void> _saveGpxCacheToProject(List<Map<String, String>> points) async {
    final project = state.project;
    if (project == null) return;
    final updated = project.copyWith(cachedGpxPoints: points);
    await storageService.saveProject(updated);
    setState(() {
      state.project = updated;
    });
  }

  /// Добавляет якорь по текущим GPS-координатам с интерполяцией.
  /// [creationTime] – системное время нажатия кнопки «ЯЗдесь» (с микросекундами),
  /// используется как время создания якоря.
  Future<void> addAnchorFromGps(
    GpsData gpsData,
    Offset imagePoint,
    DateTime creationTime,
  ) async {
    if (gpsData.latitude == null || gpsData.longitude == null) {
      showSnackBar('Нет сигнала GPS');
      return;
    }
    await _addAnchor(
      imagePoint: imagePoint,
      latitude: gpsData.latitude!,
      longitude: gpsData.longitude!,
      creationTime: creationTime,
    );
  }

  /// Добавляет якорь из координат, извлечённых из буфера обмена.
  /// Время создания устанавливается в ноль (1970-01-01).
  Future<void> addAnchorFromClipboard() async {
    ClipboardData? clipboardData;
    try {
      clipboardData = await Clipboard.getData(Clipboard.kTextPlain);
    } catch (_) {
      showSnackBar('Ошибка чтения буфера обмена');
      return;
    }

    if (clipboardData?.text == null) {
      showSnackBar('Буфер обмена пуст');
      return;
    }

    final geo = parseCoordinates(clipboardData!.text!);
    if (geo == null) {
      showSnackBar('Неверный формат. Ожидается: широта,долгота');
      return;
    }
    final lat = geo.latitude;
    final lon = geo.longitude;
    if (state.crosshairImagePoint == null) {
      showSnackBar('Прицел не определён');
      return;
    }

    await _addAnchor(
      imagePoint: state.crosshairImagePoint!,
      latitude: lat,
      longitude: lon,
      creationTime: null,
    );
  }

  /// Показывает диалог выбора источника для добавления якоря.
  void showHereOptions(BuildContext context) {
    final hasCache = cachedGpxPoints != null;
    showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Добавить точку'),
        children: [
          SimpleDialogOption(
            onPressed: () {
              Navigator.pop(ctx);
              addAnchorFromClipboard();
            },
            child: const Text('Вставить из буфера'),
          ),
          if (hasCache)
            ...cachedGpxPoints!.map((p) {
              return SimpleDialogOption(
                onPressed: () {
                  Navigator.pop(ctx);
                  final lat = double.tryParse(p['lat']!);
                  final lon = double.tryParse(p['lon']!);
                  if (lat != null && lon != null) {
                    _addAnchor(
                      imagePoint: state.crosshairImagePoint ?? Offset.zero,
                      latitude: lat,
                      longitude: lon,
                      creationTime: null,
                    );
                  } else {
                    showSnackBar('Неверные координаты');
                  }
                },
                child: Text(p['name']!),
              );
            }),
          SimpleDialogOption(
            onPressed: () {
              Navigator.pop(ctx);
              pickGpxFile(context);
            },
            child: Text(hasCache ? 'Загрузить другой GPX' : 'Выбрать из GPX'),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.pop(ctx);
              onStartPhotoSever?.call();
            },
            child: const Text('ФотоСевер'),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.pop(ctx);
              onSetWaypoint?.call();
            },
            child: const Text('Отметить КП'),
          ),
          if ((state.project?.anchors.isNotEmpty ?? false))
            SimpleDialogOption(
              onPressed: () {
                Navigator.pop(ctx);
                showAnchorsListDialog(context);
              },
              child: Text(
                'Список якорей (${state.project!.anchors.length})',
              ),
            ),
        ],
      ),
    );
  }

  /// Показывает список всех якорей (от новых к старым) с невязкой, статусом,
  /// переходом к якорю на карте и быстрым удалением по крестику.
  void showAnchorsListDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final anchors = state.project?.anchors ?? [];
          final activeIds = calibrationService.activeAnchorIds ?? {};

          return AlertDialog(
            title: Text('Якоря (${anchors.length})'),
            content: SizedBox(
              width: double.maxFinite,
              child: anchors.isEmpty
                  ? const Text('Список якорей пуст')
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: anchors.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, revIdx) {
                        final idx = anchors.length - 1 - revIdx;
                        final anchor = anchors[idx];
                        final indexFromEnd = revIdx + 1;
                        final isActive = activeIds.contains(anchor.id);
                        final err =
                            calibrationService.getAnchorErrorMeters(anchor);
                        final isHighError = err != null && err > 20.0;

                        final timeStr =
                            anchor.createdAt.millisecondsSinceEpoch == 0
                                ? 'импорт'
                                : '${anchor.createdAt.hour.toString().padLeft(2, '0')}:'
                                    '${anchor.createdAt.minute.toString().padLeft(2, '0')}:'
                                    '${anchor.createdAt.second.toString().padLeft(2, '0')}';

                        final errText = err != null
                            ? 'ошибка: ${err.round()} м'
                            : 'ошибка: ---';

                        return InkWell(
                          onTap: () {
                            Navigator.pop(dialogCtx);
                            onCenterOnImagePoint?.call(
                              Offset(anchor.imageX, anchor.imageY),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6.0),
                            child: Row(
                              children: [
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: isActive
                                        ? Colors.green
                                        : Colors.purple,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '#$indexFromEnd ($timeStr) — $errText',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                          color: isHighError
                                              ? Colors.redAccent
                                              : null,
                                        ),
                                      ),
                                      Text(
                                        '${anchor.latitude.toStringAsFixed(6)}, ${anchor.longitude.toStringAsFixed(6)}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.close,
                                    color: Colors.red,
                                    size: 20,
                                  ),
                                  tooltip: 'Удалить якорь',
                                  onPressed: () async {
                                    await deleteAnchorAndUpdate(anchor.id);
                                    if (dialogCtx.mounted) {
                                      setDialogState(() {});
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Закрыть'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> pickGpxFile(BuildContext context) async {
    try {
      final result = await FilePicker.pickFiles(type: FileType.any);
      if (result == null || result.files.isEmpty) return;

      final file = File(result.files.single.path!);
      final content = await file.readAsString();
      final points = _parseGpxPoints(content);

      if (points.isEmpty) {
        showSnackBar('Файл не содержит точек');
        return;
      }

      if (!context.mounted) return;
      await _saveGpxCacheToProject(points);
      if (!context.mounted) return;
      _showGpxPointsList(context, points);
      cachedGpxPoints = points;
    } catch (e) {
      showSnackBar('Ошибка чтения GPX: $e');
    }
  }

  List<Map<String, String>> _parseGpxPoints(String xmlString) {
    final points = <Map<String, String>>[];
    try {
      final document = XmlDocument.parse(xmlString);
      final wpts = document.findAllElements('wpt');
      for (final wpt in wpts) {
        final lat = wpt.getAttribute('lat');
        final lon = wpt.getAttribute('lon');
        final name =
            wpt.findElements('name').firstOrNull?.innerText ?? 'Без имени';
        if (lat != null && lon != null) {
          points.add({'name': name, 'lat': lat, 'lon': lon});
        }
      }
    } catch (_) {}
    return points;
  }

  void _showGpxPointsList(
    BuildContext context,
    List<Map<String, String>> points,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Точки из GPX'),
        children: points.map((p) {
          return SimpleDialogOption(
            onPressed: () {
              Navigator.pop(ctx);
              final lat = double.tryParse(p['lat']!);
              final lon = double.tryParse(p['lon']!);
              if (lat != null && lon != null) {
                _addAnchor(
                  imagePoint: state.crosshairImagePoint ?? Offset.zero,
                  latitude: lat,
                  longitude: lon,
                  creationTime: null,
                );
              } else {
                showSnackBar('Неверные координаты');
              }
            },
            child: Text(p['name']!),
          );
        }).toList(),
      ),
    );
  }

  /// Внутренний метод добавления якоря.
  /// [creationTime] – системное время нажатия кнопки «ЯЗдесь» (с микросекундами)
  /// для GPS-точек; для импортированных точек передаётся null.
  /// Время создания якоря: если передано – creationTime,
  /// иначе – DateTime.fromMillisecondsSinceEpoch(0).
  Future<void> _addAnchor({
    required Offset imagePoint,
    required double latitude,
    required double longitude,
    DateTime? creationTime,
  }) async {
    final project = state.project;
    if (project == null) return;

    double? distanceFromPrevious;
    if (project.anchors.isNotEmpty) {
      final lastAnchor = project.anchors.last;
      distanceFromPrevious = calibrationService.distanceBetweenAnchorsMeters(
        lastAnchor,
        MapAnchor(
          id: '',
          imageX: imagePoint.dx,
          imageY: imagePoint.dy,
          latitude: latitude,
          longitude: longitude,
          createdAt: DateTime.now(),
        ),
      );
    }
    final creationTimestamp =
        creationTime ?? DateTime.fromMillisecondsSinceEpoch(0);

    final anchor = MapAnchor(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      /* формируем уникальный id из текущего времени */
      imageX: imagePoint.dx,
      imageY: imagePoint.dy,
      latitude: latitude,
      longitude: longitude,
      createdAt: creationTimestamp,
    );

    if (calibrationService.currentMode == CalibrationMode.photoSever) {
      calibrationService.setPinnedAnchorIds([anchor.id]);
    }

    final updatedAnchors = [...project.anchors, anchor];
    MapProject updatedProject = project.copyWith(
      anchors: updatedAnchors,
      manualMode: calibrationService.isManualMode,
      calibrationMode: calibrationService.currentMode.name,
      pinnedAnchorIds: calibrationService.pinnedAnchorIdsList,
    );

    await storageService.saveProject(updatedProject);

    setState(() {
      state.project = updatedProject;
    });

    calibrationService.updateAnchors(state.project!.anchors);
    onAnchorsChanged();
    await onRecalculateTargets(restartNavigation: true);
    await LocusXmlAutoSaver.save(state.project!);

    onAnchorAdded?.call(
      latitude,
      longitude,
      distanceFromPrevious,
      creationTimestamp,
    );

    //    final anchorNum = updatedAnchors.length;
    //    showSnackBar('Привязка #$anchorNum добавлена. Всего: $anchorNum');
  }

  void handleTapOnMap(Offset screenPosition) {
    final mode = calibrationService.currentMode;
    if (!calibrationService.isManualMode &&
        mode != CalibrationMode.photoSever) {
      return;
    }

    final anchor = _findClosestAnchor(screenPosition);
    if (anchor != null) {
      calibrationService.toggleAnchorPinned(anchor.id);
      _saveCalibrationState();
    }
  }

  void handleLongPressOnMap(BuildContext context, Offset screenPosition) {
    final anchor = _findClosestAnchor(screenPosition);
    if (anchor != null) {
      _confirmDeleteAnchor(context, anchor);
    }
  }

  void _confirmDeleteAnchor(BuildContext context, MapAnchor anchor) {
    showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Якорь'),
        children: [
          SimpleDialogOption(
            onPressed: () {
              Navigator.pop(ctx);
              _replaceAnchorCoordinatesFromClipboard(anchor.id);
            },
            child: const Text('Координаты из буфера'),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.pop(ctx);
              startAnchorCoordPick(anchor.id);
            },
            child: const Text('Координаты под прицелом'),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.pop(ctx);
              deleteAnchorAndUpdate(anchor.id);
            },
            child: const Text(
              'Удалить якорь',
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }

  /// Заменяет координаты якоря из буфера обмена.
  /// Пиксель якоря на карте не меняется. Пересчёт привязки, целей, трека.
  Future<void> _replaceAnchorCoordinatesFromClipboard(String anchorId) async {
    ClipboardData? clipboardData;
    try {
      clipboardData = await Clipboard.getData(Clipboard.kTextPlain);
    } catch (_) {
      showSnackBar('Ошибка чтения буфера обмена');
      return;
    }
    if (clipboardData?.text == null) {
      showSnackBar('Буфер обмена пуст');
      return;
    }
    final geo = parseCoordinates(clipboardData!.text!);
    if (geo == null) {
      showSnackBar('Неверный формат. Ожидается: широта,долгота');
      return;
    }
    await _updateAnchorCoordinates(anchorId, geo.latitude, geo.longitude);
  }

  /// Включает режим выбора координат под прицелом для указанного якоря.
  /// Пользователь двигает карту, наводит прицел, тапает по нему.
  void startAnchorCoordPick(String anchorId) {
    setState(() {
      state.pendingAnchorCoordId = anchorId;
    });
  }

  /// Применяет координаты под прицелом к ожидающему якорю.
  /// Вызывается тапом по области прицела.
  Future<void> applyAnchorCoordFromCrosshair() async {
    final anchorId = state.pendingAnchorCoordId;
    if (anchorId == null) return;
    final crosshair = state.crosshairImagePoint;
    if (crosshair == null) {
      showSnackBar('Прицел не определён');
      return;
    }
    final geo = calibrationService.imagePointToGeoFromCurrent(crosshair);
    if (geo == null) {
      showSnackBar('Привязка не готова');
      return;
    }
    setState(() {
      state.pendingAnchorCoordId = null;
    });
    await _updateAnchorCoordinates(anchorId, geo.latitude, geo.longitude);
  }

  /// Отменяет режим выбора координат.
  void cancelAnchorCoordPick() {
    setState(() {
      state.pendingAnchorCoordId = null;
    });
  }

  /// Общая логика обновления координат якоря.
  /// Сохраняет проект, перестраивает привязку, пересчитывает цели и трек.
  Future<void> _updateAnchorCoordinates(
    String anchorId,
    double lat,
    double lon,
  ) async {
    final project = state.project;
    if (project == null) return;

    final updatedAnchors = project.anchors.map((a) {
      if (a.id == anchorId) {
        return MapAnchor(
          id: a.id,
          imageX: a.imageX,
          imageY: a.imageY,
          latitude: lat,
          longitude: lon,
          createdAt: a.createdAt,
        );
      }
      return a;
    }).toList();

    final updatedProject = project.copyWith(
      anchors: updatedAnchors,
      manualMode: calibrationService.isManualMode,
      calibrationMode: calibrationService.currentMode.name,
      pinnedAnchorIds: calibrationService.pinnedAnchorIdsList,
    );
    await storageService.saveProject(updatedProject);

    setState(() {
      state.project = updatedProject;
    });

    calibrationService.updateAnchors(updatedAnchors);
    onAnchorsChanged();
    await onRecalculateTargets(restartNavigation: true);

    showSnackBar('Координаты якоря обновлены');
    await LocusXmlAutoSaver.save(state.project!);
  }

  /// Атомарная замена авто-якоря. Удаляет старый (если есть) и ставит новый.
  /// Выполняет один пересчет привязки. В журнал не пишет.
  /// Цели не пересчитывает (они уточнятся вручную при подходе).
  Future<void> replaceAutoAnchor(
    String? oldId,
    GpsData gpsData,
    Offset imagePoint, {
    bool isTemporary = false,
  }) async {
    final project = state.project;
    if (project == null) return;

    // Удаляем старый, если был
    final updatedAnchors = project.anchors.where((a) => a.id != oldId).toList();

    // Создаем новый
    final anchor = MapAnchor(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      imageX: imagePoint.dx,
      imageY: imagePoint.dy,
      latitude: gpsData.latitude!,
      longitude: gpsData.longitude!,
      createdAt: DateTime.now(),
    );

    updatedAnchors.add(anchor);

    final updatedProject = project.copyWith(
      anchors: updatedAnchors,
      manualMode: calibrationService.isManualMode,
      calibrationMode: calibrationService.currentMode.name,
      pinnedAnchorIds: calibrationService.pinnedAnchorIdsList,
      lastAutoAnchorId: isTemporary ? anchor.id : null,
    );

    await storageService.saveProject(updatedProject);

    setState(() {
      state.project = updatedProject;
    });

    calibrationService.updateAnchors(updatedProject.anchors);
    onAnchorsChanged();
    await onRecalculateTargets();
    await LocusXmlAutoSaver.save(state.project!);
  }

  Future<void> deleteAnchorAndUpdate(String anchorId) async {
    final project = state.project;
    if (project == null) return;

    final updatedAnchors = project.anchors
        .where((a) => a.id != anchorId)
        .toList();
    final updatedProject = project.copyWith(
      anchors: updatedAnchors,
      manualMode: calibrationService.isManualMode,
      calibrationMode: calibrationService.currentMode.name,
      pinnedAnchorIds: calibrationService.pinnedAnchorIdsList,
      lastAutoAnchorId: project.lastAutoAnchorId == anchorId ? null : project.lastAutoAnchorId,
    );
    await storageService.saveProject(updatedProject);

    setState(() {
      state.project = updatedProject;
      if (state.lastAutoAnchorId == anchorId) {
        state.lastAutoAnchorId = null;
      }
    });

    calibrationService.removeAnchor(anchorId);
        onAnchorsChanged();
    await LocusXmlAutoSaver.save(state.project!);
    await onRecalculateTargets();
  }

  Future<void> showModePicker(BuildContext context) async {
    final project = state.project;
    final anchors = project?.anchors ?? [];
    final anchorCount = anchors.length;
    final hasPhotoSever = project != null && project.photoSeverLinePixels > 0;

    final canAffine = anchorCount >= 2;
    final canFarthest = anchorCount >= 2;
    final canNearest = anchorCount >= 2;
    final canManual = anchorCount >= 3;
    final canPhotoSever = hasPhotoSever && anchorCount >= 1;

    void showHintAndClose(String hint, BuildContext dialogCtx) {
      Navigator.pop(dialogCtx);
      showSnackBar(hint);
    }

    await showDialog(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Режим привязки'),
        children: [
          SimpleDialogOption(
            onPressed: () {
              if (!canPhotoSever) {
                showHintAndClose('Нужно ФотоСевер & 1 якорь', ctx);
                return;
              }
              calibrationService.setCalibrationMode(CalibrationMode.photoSever);
              calibrationService.updatePhotoSeverData(
                lineMeters: project.photoSeverLineMeters,
                linePixels: project.photoSeverLinePixels,
                northAngle: project.photoSeverNorthAngle,
              );
              Navigator.pop(ctx);
              _saveCalibrationState();
              setState(() {});
            },
            child: Text(
              'ФотоСевер (P)',
              style: TextStyle(color: canPhotoSever ? null : Colors.grey),
            ),
          ),
          SimpleDialogOption(
            onPressed: () {
              Navigator.pop(ctx); // Закрываем диалог сразу
              if (!canManual) {
                showSnackBar('Нужно минимум 3 якоря');
                return;
              }

              // Логика тумблера: если не все включены — включаем все,
              // если все включены — выключаем все.
              calibrationService.toggleAllAnchors(anchors);
              _saveCalibrationState();
              setState(() {});
            },
            child: Text(
              'Ручной (M)',
              style: TextStyle(color: canManual ? null : Colors.grey),
            ),
          ),
          SimpleDialogOption(
            onPressed: () {
              if (!canAffine) {
                showHintAndClose('Нужно минимум 2 якоря', ctx);
                return;
              }
              Navigator.pop(ctx);
              calibrationService.setCalibrationMode(CalibrationMode.affine);
              _saveCalibrationState();
              setState(() {});
            },
            child: Text(
              'Affine (A)',
              style: TextStyle(color: canAffine ? null : Colors.grey),
            ),
          ),
          SimpleDialogOption(
            onPressed: () {
              if (!canFarthest) {
                showHintAndClose('Нужно минимум 2 якоря', ctx);
                return;
              }
              Navigator.pop(ctx);
              calibrationService.setCalibrationMode(
                CalibrationMode.pairFarthest,
              );
              _saveCalibrationState();
              setState(() {});
            },
            child: Text(
              'Farthest (F)',
              style: TextStyle(color: canFarthest ? null : Colors.grey),
            ),
          ),
          SimpleDialogOption(
            onPressed: () {
              if (!canNearest) {
                showHintAndClose('Нужно минимум 2 якоря', ctx);
                return;
              }
              Navigator.pop(ctx);
              calibrationService.setCalibrationMode(
                CalibrationMode.pairNearest,
              );
              _saveCalibrationState();
              setState(() {});
            },
            child: Text(
              'Nearest (N)',
              style: TextStyle(color: canNearest ? null : Colors.grey),
            ),
          ),
        ],
      ),
    );
  }

  void _saveCalibrationState() {
    final project = state.project;
    if (project != null) {
      final updated = project.copyWith(
        manualMode: calibrationService.isManualMode,
        calibrationMode: calibrationService.currentMode.name,
        pinnedAnchorIds: calibrationService.pinnedAnchorIdsList,
      );
      storageService.saveProject(updated);
      setState(() {
        state.project = updated;
      });
      onAnchorsChanged();
    }
  }

  MapAnchor? _findClosestAnchor(Offset screenPosition) {
    final project = state.project;
    final imageSize = state.imageSize;
    final scale = state.transformState.scale;
    if (project == null || imageSize == null || scale <= 0) return null;

    const double tapRadiusScreen = 24.0;
    final double tapRadiusImage = tapRadiusScreen / scale;
    final Offset imagePoint = screenToImage(screenPosition);

    MapAnchor? closest;
    double closestDist = double.infinity;
    for (final anchor in project.anchors) {
      final double dx = anchor.imageX - imagePoint.dx;
      final double dy = anchor.imageY - imagePoint.dy;
      final double dist = math.sqrt(dx * dx + dy * dy);
      if (dist < tapRadiusImage && dist < closestDist) {
        closestDist = dist;
        closest = anchor;
      }
    }
    return closest;
  }
}
