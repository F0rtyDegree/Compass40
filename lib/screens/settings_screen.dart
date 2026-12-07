  import 'dart:io';
  import 'package:filesystem_picker/filesystem_picker.dart';
  import 'package:flutter/material.dart';
  import 'package:provider/provider.dart';
  import 'package:shared_preferences/shared_preferences.dart';

  import '../utils/app_constants.dart';
  import 'help_viewer_screen.dart';
  import '../theme_provider.dart';
  import '../controllers/home_state.dart';
  import '../services/brouter_service.dart';
  import '../services/compass_service.dart';
  import '../services/file_logger.dart';
  import '../services/navigation_method_service.dart';

  class SettingsScreen extends StatefulWidget {
    const SettingsScreen({super.key});

    @override
    State<SettingsScreen> createState() => _SettingsScreenState();
  }

  class _SettingsScreenState extends State<SettingsScreen> {
    late Future<void> _settingsFuture;
    bool _useManualDeclination = false;
    final _declinationController = TextEditingController();
    final _gpsIntervalController = TextEditingController();
    final _uiUpdatePeriodController = TextEditingController();
    final _autoSwitchSpeedController = TextEditingController();
    final _gpsAveragingSamplesController = TextEditingController();
    final _rotateModeTimeoutController = TextEditingController();
    final _announcePeriodController = TextEditingController();
    final _offRouteDeviationController = TextEditingController();
    final _offRouteRerouteTimeoutController = TextEditingController();
    final _followBadgeCycleController = TextEditingController();
    final _autoZoomStartYController = TextEditingController();
    final _autoZoomMinDistanceController = TextEditingController();
    bool _autoZoomEnabled = AppConstants.autoZoomEnabledDefault;
    int _loadedTrackColor = AppConstants.loadedTrackColorDefault;
    int _trackLineStyle = AppConstants.trackLineStyleDefault;
    int _trackColor = AppConstants.trackColorDefault;
    int _loadedTrackLineStyle = AppConstants.loadedTrackLineStyleDefault;
    double _mapLineScale = AppConstants.mapLineScaleDefault;
    double _mapButtonOpacity = AppConstants.mapButtonOpacityDefault;
    String _defaultNavMethodId = AppConstants.navMethodDefault;
    List<NavigationMethod> _navigationMethods = NavigationMethod.builtInMethods;
    bool _isBRouterInstalled = false;
    bool _followBadgeShowDistance = true;
    bool _followBadgeShowDuration = false;
    bool _followBadgeShowTime = false;
    bool _followBadgeShowSpeed = false;
    double _compassSmoothness = AppConstants.compassSmoothnessDefault.toDouble();
    CompassMode _compassMode = CompassMode.magnetic;
    bool _announceTargetEnabled = true;
    bool _announceScreenOffEnabled = false;
    bool _fileLoggingEnabled = AppConstants.fileLoggingEnabledDefault;


    @override
    void initState() {
      super.initState();
      _settingsFuture = _loadSettings();
    }

    Future<void> _loadSettings() async {
      final prefs = await SharedPreferences.getInstance();

      _useManualDeclination =
          prefs.getBool(AppConstants.prefUseManualDeclination) ?? false;
      _declinationController.text =
          (prefs.getDouble(AppConstants.prefManualDeclination) ?? '')
              .toString();
      _gpsIntervalController.text =
          (prefs.getInt(AppConstants.prefGpsUpdateInterval) ??
                  AppConstants.gpsUpdateIntervalDefaultSec)
              .toString();
      _uiUpdatePeriodController.text =
          (prefs.getInt(AppConstants.prefUiUpdatePeriod) ??
                  AppConstants.uiUpdatePeriodDefaultMs)
              .toString();
      _autoSwitchSpeedController.text =
          (prefs.getDouble(AppConstants.prefAutoSwitchSpeedKmh) ??
                  AppConstants.autoSwitchSpeedDefaultKmh)
              .toString();
      _gpsAveragingSamplesController.text =
          (prefs.getInt(AppConstants.prefGpsAveragingSamples) ??
                  AppConstants.gpsAveragingSamplesDefault)
              .toString();
      _rotateModeTimeoutController.text =
          (prefs.getInt(AppConstants.prefRotateModeTimeoutMs) ??
                  AppConstants.rotateModeTimeoutDefaultMs)
              .toString();
      _announcePeriodController.text =
          (prefs.getInt(AppConstants.prefAnnouncePeriod) ?? 0).toString();
      _loadedTrackColor =
          prefs.getInt(AppConstants.prefLoadedTrackColor) ??
              AppConstants.loadedTrackColorDefault;
      _trackLineStyle =
          prefs.getInt(AppConstants.prefTrackLineStyle) ??
              AppConstants.trackLineStyleDefault;
      _trackColor =
          prefs.getInt(AppConstants.prefTrackColor) ??
              AppConstants.trackColorDefault;
      _loadedTrackLineStyle =
          prefs.getInt(AppConstants.prefLoadedTrackLineStyle) ??
              AppConstants.loadedTrackLineStyleDefault;
      _mapLineScale =
          (prefs.getDouble(AppConstants.prefMapLineScale) ??
                  AppConstants.mapLineScaleDefault)
              .clamp(0.5, 2.5);
      _mapButtonOpacity =
          (prefs.getDouble(AppConstants.prefMapButtonOpacity) ??
                  AppConstants.mapButtonOpacityDefault)
              .clamp(0.1, 1.0);

      _isBRouterInstalled = await BRouterService.isInstalled();
      _navigationMethods = await NavigationMethodService.getAllMethods();
      _defaultNavMethodId = await NavigationMethodService.getDefaultMethodId(
        isBrouterInstalled: _isBRouterInstalled,
      );

      _offRouteDeviationController.text =
          (prefs.getDouble(AppConstants.prefOffRouteDeviationMeters) ??
                  AppConstants.offRouteDeviationDefaultMeters)
              .round()
              .toString();
      _offRouteRerouteTimeoutController.text =
          (prefs.getInt(AppConstants.prefOffRouteRerouteTimeoutSec) ??
                  AppConstants.offRouteRerouteTimeoutDefaultSec)
              .toString();

      _followBadgeShowDistance =
          prefs.getBool(AppConstants.prefFollowBadgeShowDistance) ?? true;
      _followBadgeShowDuration =
          prefs.getBool(AppConstants.prefFollowBadgeShowDuration) ?? false;
      _followBadgeShowTime =
          prefs.getBool(AppConstants.prefFollowBadgeShowTime) ?? false;
      _followBadgeShowSpeed =
          prefs.getBool(AppConstants.prefFollowBadgeShowSpeed) ?? false;
      _followBadgeCycleController.text =
          (prefs.getInt(AppConstants.prefFollowBadgeCycleSec) ??
                  AppConstants.followBadgeCycleDefaultSec)
              .toString();

      _autoZoomEnabled = prefs.getBool(AppConstants.prefAutoZoomEnabled) ??
          AppConstants.autoZoomEnabledDefault;
      _autoZoomStartYController.text =
          (prefs.getInt(AppConstants.prefAutoZoomStartY) ??
                  AppConstants.autoZoomStartYDefault)
              .toString();
      _autoZoomMinDistanceController.text =
          (prefs.getDouble(AppConstants.prefAutoZoomMinDistanceMeters) ??
                  AppConstants.autoZoomMinDistanceDefaultMeters)
              .round()
              .toString();

      _compassSmoothness =
          (prefs.getInt(AppConstants.prefCompassSmoothness) ??
                  AppConstants.compassSmoothnessDefault)
              .clamp(0, 100)
              .toDouble();

      final modeIndex = prefs.getInt(AppConstants.prefCompassMode) ?? 0;
      _compassMode = (modeIndex >= 0 && modeIndex < CompassMode.values.length)
          ? CompassMode.values[modeIndex]
          : CompassMode.magnetic;

      _announceTargetEnabled =
          prefs.getBool(AppConstants.prefAnnounceTargetEnabled) ?? true;
      _announceScreenOffEnabled =
          prefs.getBool(AppConstants.prefAnnounceScreenOffEnabled) ?? false;
      _fileLoggingEnabled =
          prefs.getBool(AppConstants.prefFileLoggingEnabled) ??
              AppConstants.fileLoggingEnabledDefault;
    }

    Future<void> _saveSettings() async {
      final prefs = await SharedPreferences.getInstance();

      await prefs.setBool(
          AppConstants.prefUseManualDeclination, _useManualDeclination);

      final declination = double.tryParse(_declinationController.text);
      if (declination != null) {
        await prefs.setDouble(AppConstants.prefManualDeclination, declination);
      } else {
        await prefs.remove(AppConstants.prefManualDeclination);
      }

      final interval = int.tryParse(_gpsIntervalController.text);
      await prefs.setInt(
          AppConstants.prefGpsUpdateInterval,
          interval ?? AppConstants.gpsUpdateIntervalDefaultSec);

      final uiPeriod = int.tryParse(_uiUpdatePeriodController.text);
      await prefs.setInt(AppConstants.prefUiUpdatePeriod,
          uiPeriod ?? AppConstants.uiUpdatePeriodDefaultMs);
      await prefs.setInt(
          AppConstants.prefCompassSmoothness, _compassSmoothness.round());
      await prefs.setInt(AppConstants.prefCompassMode, _compassMode.index);

      final autoSpeed = double.tryParse(_autoSwitchSpeedController.text);
      await prefs.setDouble(AppConstants.prefAutoSwitchSpeedKmh,
          autoSpeed ?? AppConstants.autoSwitchSpeedDefaultKmh);

      final gpsSamples = int.tryParse(_gpsAveragingSamplesController.text);
      await prefs.setInt(AppConstants.prefGpsAveragingSamples,
          gpsSamples ?? AppConstants.gpsAveragingSamplesDefault);

      final rotateTimeout = int.tryParse(_rotateModeTimeoutController.text);
      await prefs.setInt(AppConstants.prefRotateModeTimeoutMs,
          rotateTimeout ?? AppConstants.rotateModeTimeoutDefaultMs);

      final announcePeriod = int.tryParse(_announcePeriodController.text) ?? 0;
      await prefs.setInt(
          AppConstants.prefAnnouncePeriod, announcePeriod < 0 ? 0 : announcePeriod);

      await prefs.setInt(AppConstants.prefLoadedTrackColor, _loadedTrackColor);
      await prefs.setInt(AppConstants.prefTrackLineStyle, _trackLineStyle);
      await prefs.setInt(AppConstants.prefTrackColor, _trackColor);
      await prefs.setInt(AppConstants.prefLoadedTrackLineStyle, _loadedTrackLineStyle);
      await prefs.setDouble(AppConstants.prefMapLineScale, _mapLineScale);
      await prefs.setDouble(
          AppConstants.prefMapButtonOpacity, _mapButtonOpacity);
      await NavigationMethodService.setDefaultMethodId(_defaultNavMethodId);

      final offRouteDeviation =
          double.tryParse(_offRouteDeviationController.text);
      await prefs.setDouble(
        AppConstants.prefOffRouteDeviationMeters,
        (offRouteDeviation != null && offRouteDeviation > 0)
            ? offRouteDeviation
            : AppConstants.offRouteDeviationDefaultMeters,
      );

      final offRouteTimeout =
          int.tryParse(_offRouteRerouteTimeoutController.text) ??
              AppConstants.offRouteRerouteTimeoutDefaultSec;
      await prefs.setInt(
        AppConstants.prefOffRouteRerouteTimeoutSec,
        offRouteTimeout < 0 ? 0 : offRouteTimeout,
      );

      await prefs.setBool(
        AppConstants.prefFollowBadgeShowDistance,
        _followBadgeShowDistance,
      );
      await prefs.setBool(
        AppConstants.prefFollowBadgeShowDuration,
        _followBadgeShowDuration,
      );
      await prefs.setBool(
        AppConstants.prefFollowBadgeShowTime,
        _followBadgeShowTime,
      );
      await prefs.setBool(
        AppConstants.prefFollowBadgeShowSpeed,
        _followBadgeShowSpeed,
      );
      final cycleSec = int.tryParse(_followBadgeCycleController.text) ??
          AppConstants.followBadgeCycleDefaultSec;
      await prefs.setInt(
        AppConstants.prefFollowBadgeCycleSec,
        cycleSec < 1 ? 1 : cycleSec,
      );

      await prefs.setBool(AppConstants.prefAutoZoomEnabled, _autoZoomEnabled);
      final rawStartY = int.tryParse(_autoZoomStartYController.text) ??
          AppConstants.autoZoomStartYDefault;
      await prefs.setInt(
        AppConstants.prefAutoZoomStartY,
        rawStartY < 0 ? 0 : rawStartY,
      );
      final minDist = double.tryParse(_autoZoomMinDistanceController.text);
      await prefs.setDouble(
        AppConstants.prefAutoZoomMinDistanceMeters,
        (minDist != null && minDist >= 0)
            ? minDist
            : AppConstants.autoZoomMinDistanceDefaultMeters,
      );

      await prefs.setBool(
          AppConstants.prefAnnounceTargetEnabled, _announceTargetEnabled);
      await prefs.setBool(
          AppConstants.prefAnnounceScreenOffEnabled, _announceScreenOffEnabled);
      await prefs.setBool(
          AppConstants.prefFileLoggingEnabled, _fileLoggingEnabled);
      FileLogger.enabled = _fileLoggingEnabled;
    }

    Future<void> _pickTrackColor(BuildContext context) async {
      const palette = [
        0xFF00BCD4, 0xFF2196F3, 0xFF4CAF50, 0xFF8BC34A, 0xFFFFEB3B,
        0xFFFF9800, 0xFFF44336, 0xFFE91E63, 0xFF9C27B0, 0xFFFFFFFF,
      ];
      final selected = await showDialog<int>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Цвет активного трека'),
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                children: palette.map((argb) {
                  final isCurrent = argb == _trackColor;
                  return GestureDetector(
                    onTap: () => Navigator.pop(ctx, argb),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Color(argb),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isCurrent ? Colors.blue : Colors.grey,
                          width: isCurrent ? 3 : 1,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      );
      if (selected != null) {
        setState(() {
          _trackColor = selected;
        });
      }
    }

    Future<void> _pickLoadedTrackColor(BuildContext context) async {
      const palette = [
        0xFF00BCD4, // cyan
        0xFF2196F3, // blue
        0xFF4CAF50, // green
        0xFF8BC34A, // light green
        0xFFFFEB3B, // yellow
        0xFFFF9800, // orange
        0xFFF44336, // red
        0xFFE91E63, // pink
        0xFF9C27B0, // purple
        0xFFFFFFFF, // white
      ];
      final selected = await showDialog<int>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Цвет трека'),
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                children: palette.map((argb) {
                  final isCurrent = argb == _loadedTrackColor;
                  return GestureDetector(
                    onTap: () => Navigator.pop(ctx, argb),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Color(argb),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isCurrent ? Colors.blue : Colors.grey,
                          width: isCurrent ? 3 : 1,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      );
      if (selected != null) {
        setState(() {
          _loadedTrackColor = selected;
        });
      }
    }
    Future<void> _pickCustomBrfProfile(BuildContext context) async {
      Directory? foundDir;
      for (final path in AppConstants.brouterProfilesDirs) {
        final dir = Directory(path);
        if (await dir.exists()) {
          foundDir = dir;
          break;
        }
      }
      final rootDir = foundDir ?? Directory('/storage/emulated/0');
      if (!await rootDir.exists()) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Нет доступа к папке профилей BRouter')),
        );
        return;
      }

      if (!context.mounted) return;
      final String? pickedPath = await FilesystemPicker.open(
        title: 'Выберите профиль .brf',
        context: context,
        rootDirectory: rootDir,
        fsType: FilesystemType.file,
        allowedExtensions: ['.brf'],
        fileTileSelectMode: FileTileSelectMode.wholeTile,
      );

      if (pickedPath == null) return;

      final addedMethod =
          await NavigationMethodService.addCustomProfile(pickedPath);
      final updatedMethods = await NavigationMethodService.getAllMethods();

      if (!mounted) return;
      setState(() {
        _navigationMethods = updatedMethods;
        _defaultNavMethodId = addedMethod.id;
      });
    }

    Future<void> _removeCustomBrfProfile(NavigationMethod method) async {
      final path = method.customFilePath;
      if (path == null) return;

      await NavigationMethodService.removeCustomProfile(path);
      final updatedMethods = await NavigationMethodService.getAllMethods();
      final updatedDefault = await NavigationMethodService.getDefaultMethodId(
        isBrouterInstalled: _isBRouterInstalled,
      );

      if (!mounted) return;
      setState(() {
        _navigationMethods = updatedMethods;
        _defaultNavMethodId = updatedDefault;
      });
    }

    void _openSettingsHelpSection(String section) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => HelpViewerScreen(
            helpFilePath: 'assets/help/settings_help.md',
            targetSection: section,
          ),
        ),
      );
    }

    Widget _buildHelpIcon(String section) {
      return InkWell(
        onTap: () => _openSettingsHelpSection(section),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(4.0),
          child: Icon(
            Icons.info_outline,
            size: 18,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      );
    }

    Widget _buildTextFieldRow(
      String label,
      TextEditingController controller,
      String hint, {
      bool isInt = true,
      String? suffix,
      String? helpSection,
    }) {
      return Row(
        children: [
          Text(label, style: Theme.of(context).textTheme.titleMedium),
          if (helpSection != null) ...[
            const SizedBox(width: 4),
            _buildHelpIcon(helpSection),
          ],
          const SizedBox(width: 16),
          Expanded(
            child: TextField(
              controller: controller,
              textAlign: TextAlign.end,
              keyboardType: TextInputType.numberWithOptions(
                decimal: !isInt,
                signed: true,
              ),
              decoration: InputDecoration(
                isDense: true,
                hintText: hint,
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                suffixText: suffix,
              ),
              onChanged: (_) {},
            ),
          ),
        ],
      );
    }

    @override
    void dispose() {
      _declinationController.dispose();
      _gpsIntervalController.dispose();
      _uiUpdatePeriodController.dispose();
      _autoSwitchSpeedController.dispose();
      _gpsAveragingSamplesController.dispose();
      _rotateModeTimeoutController.dispose();
      _announcePeriodController.dispose();
      _offRouteDeviationController.dispose();
      _offRouteRerouteTimeoutController.dispose();
      _followBadgeCycleController.dispose();
      _autoZoomStartYController.dispose();
      _autoZoomMinDistanceController.dispose();
      super.dispose();
    }

    @override
    Widget build(BuildContext context) {
      final themeProvider = Provider.of<ThemeProvider>(context);

      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) async {
          if (didPop) return;
          await _saveSettings();
          if (context.mounted) {
            Navigator.of(context).pop();
          }
        },
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Настройки'),
            actions: [
              IconButton(
                icon: const Icon(Icons.help_outline),
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const HelpViewerScreen(
                        helpFilePath: 'assets/help/settings_help.md',
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          body: FutureBuilder(
            future: _settingsFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SizedBox.shrink();
              }
              if (snapshot.hasError) {
                return const Center(child: Text('Ошибка загрузки настроек'));
              }

              return SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // === Интерфейс ===
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8.0),
                        child: Row(
                          children: [
                            Text('Интерфейс',
                                style: Theme.of(context).textTheme.titleLarge),
                            const SizedBox(width: 6),
                            _buildHelpIcon('Интерфейс'),
                          ],
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Тема',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(width: 4),
                              _buildHelpIcon('Тема:'),
                            ],
                          ),
                          SegmentedButton<ThemeMode>(
                            segments: const [
                              ButtonSegment(
                                value: ThemeMode.light,
                                label: Text('Светлая'),
                                icon: Icon(Icons.light_mode),
                              ),
                              ButtonSegment(
                                value: ThemeMode.dark,
                                label: Text('Темная'),
                                icon: Icon(Icons.dark_mode),
                              ),
                            ],
                            selected: {
                              themeProvider.themeMode == ThemeMode.system
                                  ? ThemeMode.light
                                  : themeProvider.themeMode,
                            },
                            onSelectionChanged: (s) =>
                                themeProvider.setThemeMode(s.first),
                            showSelectedIcon: false,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _buildTextFieldRow(
                        'Частота UI:',
                        _uiUpdatePeriodController,
                        '${AppConstants.uiUpdatePeriodDefaultMs}',
                        suffix: 'мс',
                        helpSection: 'Частота UI',
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text.rich(
                            TextSpan(
                              text: 'Интервал GPS ',
                              style: Theme.of(context).textTheme.titleMedium,
                              children: const [
                                TextSpan(
                                  text: '(нужен перезапуск)',
                                  style: TextStyle(fontSize: 10),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          _buildHelpIcon('Интервал GPS'),
                          const SizedBox(width: 16),
                          Expanded(
                            child: TextField(
                              controller: _gpsIntervalController,
                              textAlign: TextAlign.end,
                              keyboardType: const TextInputType.numberWithOptions(
                                decimal: false,
                                signed: false,
                              ),
                              decoration: const InputDecoration(
                                isDense: true,
                                hintText: '${AppConstants.gpsUpdateIntervalDefaultSec}',
                                border: InputBorder.none,
                                contentPadding: EdgeInsets.zero,
                                suffixText: 'сек',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Divider(),

                      // === Компас ===
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4.0),
                        child: Row(
                          children: [
                            Text('Компас',
                                style: Theme.of(context).textTheme.titleLarge),
                            const SizedBox(width: 6),
                            _buildHelpIcon('Компас'),
                          ],
                        ),
                      ),
                      Row(
                        children: [
                          Text('Режим:',
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(width: 4),
                          _buildHelpIcon('Режим:'),
                          const Spacer(),
                          PopupMenuButton<CompassMode>(
                            onSelected: (mode) {
                              setState(() => _compassMode = mode);
                            },
                            itemBuilder: (context) => [
                              const PopupMenuItem(
                                value: CompassMode.magnetic,
                                child: Text('Магнитный'),
                              ),
                              const PopupMenuItem(
                                value: CompassMode.gps,
                                child: Text('GPS'),
                              ),
                              const PopupMenuItem(
                                value: CompassMode.auto,
                                child: Text('Авто'),
                              ),
                            ],
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _compassMode == CompassMode.magnetic
                                      ? 'Магнитный'
                                      : _compassMode == CompassMode.gps
                                          ? 'GPS'
                                          : 'Авто',
                                  style: Theme.of(context).textTheme.bodyLarge,
                                ),
                                const Icon(Icons.arrow_drop_down),
                              ],
                            ),
                          ),
                          if (_compassMode == CompassMode.auto) ...[
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 80,
                              child: TextField(
                                controller: _autoSwitchSpeedController,
                                keyboardType: const TextInputType.numberWithOptions(
                                    decimal: true),
                                textAlign: TextAlign.end,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.zero,
                                  suffixText: 'км/ч',
                                ),
                                onChanged: (_) {},
                              ),
                            ),
                          ],
                        ],
                      ),
                      
                      const SizedBox(height: 10),
                      _buildTextFieldRow(
                        'Сэмплы GPS:',
                        _gpsAveragingSamplesController,
                        '${AppConstants.gpsAveragingSamplesDefault}',
                        isInt: true,
                        suffix: 'шт',
                        helpSection: 'Сэмплы GPS',
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text(
                            'Магнитное склонение:',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(width: 4),
                          _buildHelpIcon('Магнитное склонение'),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _useManualDeclination
                                ? TextField(
                                    controller: _declinationController,
                                    textAlign: TextAlign.end,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                            decimal: true, signed: true),
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      hintText: '°',
                                      border: InputBorder.none,
                                      contentPadding: EdgeInsets.zero,
                                    ),
                                    onChanged: (_) {},
                                  )
                                : const Text(
                                    'авто',
                                    textAlign: TextAlign.end,
                                    style: TextStyle(color: Colors.grey),
                                  ),
                          ),
                          const SizedBox(width: 8),
                          Switch(
                            value: _useManualDeclination,
                            onChanged: (v) {
                              setState(() => _useManualDeclination = v);
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text('плавная',
                              style: Theme.of(context).textTheme.bodySmall),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Плавность компаса',
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              const SizedBox(width: 4),
                              _buildHelpIcon('Плавность компаса'),
                            ],
                          ),
                          Text('быстрая',
                              style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                      Slider(
                        value: _compassSmoothness,
                        min: 0,
                        max: 100,
                        divisions: 100,
                        label: _compassSmoothness.round().toString(),
                        onChanged: (v) =>
                            setState(() => _compassSmoothness = v),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await CompassService().resetCalibration();
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Калибровка компаса сброшена'),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          },
                          icon: const Icon(Icons.refresh),
                          label: const Text('Сбросить калибровку компаса'),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Divider(),

                      // === Карта ===
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4.0),
                        child: Row(
                          children: [
                            Text('Карта',
                                style: Theme.of(context).textTheme.titleLarge),
                            const SizedBox(width: 6),
                            _buildHelpIcon('Карта'),
                          ],
                        ),
                      ),
                      _buildTextFieldRow(
                        'Сброс режима вращения:',
                        _rotateModeTimeoutController,
                        '${AppConstants.rotateModeTimeoutDefaultMs}',
                        suffix: 'мс',
                        helpSection: 'Сброс режима вращения',
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text(
                            'Ведение на цель (по умолчанию):',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(width: 4),
                          _buildHelpIcon('Ведение на цель'),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ..._navigationMethods.map((method) {
                        final isEnabled =
                            method.isAzimuth || _isBRouterInstalled;
                        final isSelected = _defaultNavMethodId == method.id;

                        return InkWell(
                          onTap: isEnabled
                              ? () {
                                  setState(() {
                                    _defaultNavMethodId = method.id;
                                  });
                                }
                              : null,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4.0),
                            child: Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? Icons.radio_button_checked
                                      : Icons.radio_button_unchecked,
                                  size: 20,
                                  color: !isEnabled
                                      ? Colors.grey
                                      : (isSelected
                                          ? Theme.of(context)
                                              .colorScheme
                                              .primary
                                          : null),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    method.title,
                                    style: TextStyle(
                                      fontSize: 16,
                                      color: isEnabled ? null : Colors.grey,
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                    ),
                                  ),
                                ),
                                if (method.isCustom)
                                  IconButton(
                                    icon: const Icon(Icons.close, size: 20),
                                    color:
                                        isEnabled ? Colors.red : Colors.grey,
                                    tooltip: 'Удалить профиль',
                                    constraints: const BoxConstraints(),
                                    padding: const EdgeInsets.all(4),
                                    onPressed: isEnabled
                                        ? () =>
                                            _removeCustomBrfProfile(method)
                                        : null,
                                  ),
                              ],
                            ),
                          ),
                        );
                      }),
                      InkWell(
                        onTap: _isBRouterInstalled
                            ? () => _pickCustomBrfProfile(context)
                            : null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6.0),
                          child: Row(
                            children: [
                              Icon(
                                Icons.folder_open,
                                size: 20,
                                color: _isBRouterInstalled ? null : Colors.grey,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                'Еще(load)',
                                style: TextStyle(
                                  fontSize: 16,
                                  color:
                                      _isBRouterInstalled ? null : Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      _buildTextFieldRow(
                        'Порог схода с маршрута:',
                        _offRouteDeviationController,
                        '${AppConstants.offRouteDeviationDefaultMeters.round()}',
                        suffix: 'м',
                        helpSection: 'Порог схода с маршрута',
                      ),
                      const SizedBox(height: 10),
                      _buildTextFieldRow(
                        'Автопересчёт маршрута:',
                        _offRouteRerouteTimeoutController,
                        '${AppConstants.offRouteRerouteTimeoutDefaultSec}',
                        suffix: 'сек',
                        helpSection: 'Автопересчёт маршрута',
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Text(
                            'Плашка в сопровождении:',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(width: 4),
                          _buildHelpIcon('Плашка в сопровождении'),
                        ],
                      ),
                      Row(
                        children: [
                          Checkbox(
                            value: _followBadgeShowDistance,
                            onChanged: (v) => setState(
                              () => _followBadgeShowDistance = v ?? false,
                            ),
                          ),
                          const Text('Дистанция пройденного'),
                        ],
                      ),
                      Row(
                        children: [
                          Checkbox(
                            value: _followBadgeShowDuration,
                            onChanged: (v) => setState(
                              () => _followBadgeShowDuration = v ?? false,
                            ),
                          ),
                          const Text('Время в пути'),
                        ],
                      ),
                      Row(
                        children: [
                          Checkbox(
                            value: _followBadgeShowTime,
                            onChanged: (v) => setState(
                              () => _followBadgeShowTime = v ?? false,
                            ),
                          ),
                          const Text('Текущее время'),
                        ],
                      ),
                      Row(
                        children: [
                          Checkbox(
                            value: _followBadgeShowSpeed,
                            onChanged: (v) => setState(
                              () => _followBadgeShowSpeed = v ?? false,
                            ),
                          ),
                          const Text('Текущая скорость'),
                        ],
                      ),
                      _buildTextFieldRow(
                        'Интервал смены:',
                        _followBadgeCycleController,
                        '${AppConstants.followBadgeCycleDefaultSec}',
                        suffix: 'сек',
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Checkbox(
                            value: _autoZoomEnabled,
                            onChanged: (v) => setState(
                              () => _autoZoomEnabled = v ?? false,
                            ),
                          ),
                          const Text('Автомасштаб к цели'),
                          const SizedBox(width: 4),
                          _buildHelpIcon('Автомасштаб к цели'),
                        ],
                      ),
                      _buildTextFieldRow(
                        'Радиус А:',
                        _autoZoomStartYController,
                        '${AppConstants.autoZoomStartYDefault}',
                        suffix: 'px',
                        helpSection: 'Радиус А',
                      ),
                      const SizedBox(height: 10),
                      _buildTextFieldRow(
                        'Радиус Ф:',
                        _autoZoomMinDistanceController,
                        '${AppConstants.autoZoomMinDistanceDefaultMeters.round()}',
                        suffix: 'м',
                        helpSection: 'Радиус Ф',
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text('Активный трек',
                              style: Theme.of(context).textTheme.titleSmall),
                          const SizedBox(width: 4),
                          _buildHelpIcon('Активный трек'),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Тип линии:',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          DropdownButton<int>(
                            value: _trackLineStyle,
                            items: const [
                              DropdownMenuItem(value: 0, child: Text('Сплошная')),
                              DropdownMenuItem(value: 1, child: Text('Пунктир')),
                              DropdownMenuItem(value: 2, child: Text('Точки')),
                              DropdownMenuItem(value: 3, child: Text('Стрелки')),
                            ],
                            onChanged: (v) {
                              if (v == null) return;
                              setState(() => _trackLineStyle = v);
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Цвет:',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          GestureDetector(
                            onTap: () => _pickTrackColor(context),
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Color(_trackColor),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: Colors.grey),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Text('Загруженный трек',
                              style: Theme.of(context).textTheme.titleSmall),
                          const SizedBox(width: 4),
                          _buildHelpIcon('Загруженный трек'),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Тип линии:',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          DropdownButton<int>(
                            value: _loadedTrackLineStyle,
                            items: const [
                              DropdownMenuItem(value: 0, child: Text('Сплошная')),
                              DropdownMenuItem(value: 1, child: Text('Пунктир')),
                              DropdownMenuItem(value: 2, child: Text('Точки')),
                              DropdownMenuItem(value: 3, child: Text('Стрелки')),
                            ],
                            onChanged: (v) {
                              if (v == null) return;
                              setState(() => _loadedTrackLineStyle = v);
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Цвет:',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          GestureDetector(
                            onTap: () => _pickLoadedTrackColor(context),
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Color(_loadedTrackColor),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: Colors.grey),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Толщина линий:',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(width: 4),
                              _buildHelpIcon('Толщина линий'),
                            ],
                          ),
                          Text(
                            '${_mapLineScale.toStringAsFixed(1)}x',
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ],
                      ),
                      Slider(
                        value: _mapLineScale,
                        min: 0.5,
                        max: 2.5,
                        divisions: 20,
                        label: '${_mapLineScale.toStringAsFixed(1)}x',
                        onChanged: (v) => setState(() => _mapLineScale = v),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Непрозрачность кнопок:',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(width: 4),
                              _buildHelpIcon('Непрозрачность кнопок'),
                            ],
                          ),
                          Text(
                            '${(_mapButtonOpacity * 100).round()}%',
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ],
                      ),
                      Slider(
                        value: _mapButtonOpacity,
                        min: 0.1,
                        max: 1.0,
                        divisions: 18,
                        label: '${(_mapButtonOpacity * 100).round()}%',
                        onChanged: (v) => setState(() => _mapButtonOpacity = v),
                      ),
                      const SizedBox(height: 8),
                      const Divider(),

                      // === Озвучка ===
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4.0),
                        child: Row(
                          children: [
                            Text('Озвучка',
                                style: Theme.of(context).textTheme.titleLarge),
                            const SizedBox(width: 6),
                            _buildHelpIcon('Озвучка'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      _buildTextFieldRow(
                        'Период:',
                        _announcePeriodController,
                        '0',
                        suffix: 'сек',
                        helpSection: 'Период',
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Голосовые подсказки. Работают при выключенном экране и активном GPS-компасе. '
                        '0 — автоозвучка выключена.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Checkbox(
                            value: _announceTargetEnabled,
                            onChanged: (v) => setState(() => _announceTargetEnabled = v ?? false),
                          ),
                          const Text('Дистанция до цели'),
                        ],
                      ),
                      Row(
                        children: [
                          Checkbox(
                            value: _announceScreenOffEnabled,
                            onChanged: (v) => setState(() => _announceScreenOffEnabled = v ?? false),
                          ),
                          const Text('Дистанция с момента выкл. экрана'),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Divider(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Запись лога в файл',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(width: 4),
                              _buildHelpIcon('Запись лога в файл'),
                            ],
                          ),
                          Switch(
                            value: _fileLoggingEnabled,
                            onChanged: (v) => setState(
                              () => _fileLoggingEnabled = v,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
    }
  }
