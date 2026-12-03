// ignore_for_file: avoid_print

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'app/my_app.dart';
import 'theme_provider.dart';
import 'services/background_tracker.dart';
import 'services/file_logger.dart';

import 'package:flutter/services.dart';
import 'package:compass40/controllers/announcer_controller.dart';
import 'package:compass40/controllers/map_screen_controller.dart';
import '../utils/app_constants.dart';


final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
final FlutterLocalNotificationsPlugin _notificationsPlugin =
    FlutterLocalNotificationsPlugin();

double? _parseDouble(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim());
  return null;
}

int? _parseInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

Future<void> _handleIntent(MethodCall call) async {
  switch (call.method) {
    case 'by.fortydegree.compass40.ACTION_ZOOM_IN':
      MapScreenController().zoomIn();
      break;
    case 'by.fortydegree.compass40.ACTION_ZOOM_OUT':
      MapScreenController().zoomOut();
      break;
    case 'by.fortydegree.compass40.ACTION_TOGGLE_FOLLOW':
      MapScreenController().toggleFollowMode();
      break;
    case 'by.fortydegree.compass40.ACTION_NEXT_CALIBRATION_MODE':
      MapScreenController().nextCalibrationMode();
      break;
    case 'by.fortydegree.compass40.ACTION_PAN':
      final args = call.arguments;
      if (args is Map) {
        final dx = _parseDouble(args['dx']);
        final dy = _parseDouble(args['dy']);
        if (dx == null && dy == null) break;
        MapScreenController().panBy(Offset(dx ?? 0.0, dy ?? 0.0));
      }
      break;
    case 'by.fortydegree.compass40.ACTION_FREEZE_ANCHOR':
      MapScreenController().protectAutoAnchor();
      break;
    case 'by.fortydegree.compass40.ACTION_VOICE_HINT':
      final args = call.arguments;
      int? period;
      if (args is Map) {
        period = _parseInt(args['period']);
      }
      AnnouncerController().announce(period: period);
      break;
  }
}

// Создаём канал уведомлений через flutter_local_notifications.
// Обновление содержимого идёт отдельно, через MethodChannel
// 'by.fortydegree.compass40/notification' в background_tracker.dart.
// Обработчик канала — на нативной стороне. Пути не пересекаются,
// но используют один и тот же канал по id. Если уведомления
// перестанут обновляться — проверить согласованность на нативной стороне.
Future<void> _createNotificationChannel() async {
  const AndroidNotificationChannel channel = AndroidNotificationChannel(
    AppConstants.notificationChannelId,
    'Compass40 трекер',
    description: 'Уведомление о записи трека в фоне',
    importance: Importance.low,
  );

  await _notificationsPlugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()
      ?.createNotificationChannel(channel);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    FileLogger.writeLog(
      'ERROR [FlutterError]: ${details.exceptionAsString()}\n${details.stack}',
    );
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    FileLogger.writeLog('ERROR [PlatformDispatcher]: $error\n$stack');
    return false;
  };
  print('🎥 Compass40 START');

  // Создаём канал уведомлений ДО запуска сервиса
  await _createNotificationChannel();

  // Инициализация фонового сервиса. Запуск — только после получения
  // разрешений на геолокацию (требование Android 14+).
  initializeBackgroundService();

  // Пауза 300 мс — эмпирическая. Ждём, пока Android создаст сервис
  // и канал уведомлений. Без неё первое уведомление может потеряться.
  // Магическое число, но в текущих условиях работает. Переделывать
  // на событие готовности сервиса не нужно, пока нет проблем.
  await Future.delayed(const Duration(milliseconds: 300));
  updateNotification(title: 'Режим - Компас', content: 'Поехали !!!');

  // Регистрируем обработчик интентов
  const MethodChannel intentChannel = MethodChannel(
    'by.fortydegree.compass40/intent',
  );
  intentChannel.setMethodCallHandler(_handleIntent);

  // Storage permission. На Android 13+ WRITE_EXTERNAL_STORAGE игнорируется,
  // а manageExternalStorage требует ручного разрешения через настройки.
  // Осознанно оставлено как есть: приложение работает у одного пользователя
  // (разработчика), разрешение уже выдано. Для других устройств логика
  // может ложно срабатывать — переделать при появлении реальных пользователей.
  var status = await Permission.storage.status;
  if (!status.isGranted) {
    status = await Permission.storage.request();
  }

  var manageStatus = await Permission.manageExternalStorage.status;
  if (!manageStatus.isGranted) {
    manageStatus = await Permission.manageExternalStorage.request();
  }

  if (status.isGranted || manageStatus.isGranted) {
    print("Storage Permission Granted");
    runApp(
      ChangeNotifierProvider(
        create: (context) => ThemeProvider(),
        child: const MyApp(),
      ),
    );
  } else {
    print("Storage Permission Denied");
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text('Storage permission is required to run this app.'),
          ),
        ),
      ),
    );
  }
}
