// ignore_for_file: avoid_print

import 'package:flutter_tts/flutter_tts.dart';
import 'file_logger.dart';

/// Обёртка над flutter_tts. Инициализация и произнесение фраз.
class TtsService {
  static final TtsService _instance = TtsService._();
  factory TtsService() => _instance;
  TtsService._();

  final FlutterTts _tts = FlutterTts();
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;
    try {
      await _tts.setLanguage('ru-RU');
      await _tts.setSpeechRate(0.5);
      await _tts.setVolume(1.0);
      await _tts.setPitch(1.0);
      _initialized = true;
    } catch (e) {
      FileLogger.writeLog('ERROR [TtsService.init]: $e');
    }
  }

  Future<void> speak(String text) async {
    try {
      if (!_initialized) await init();
      await _tts.stop();
      await _tts.speak(text);
    } catch (e) {
      FileLogger.writeLog('ERROR [TtsService.speak]: $e');
    }
  }

  Future<void> stop() async {
    if (!_initialized) return;
    await _tts.stop();
  }
}