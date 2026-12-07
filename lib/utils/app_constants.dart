class AppConstants {
  // У программы единственный пользователь — сам разработчик.
  // В текущих условиях жёсткие пути Android работают и менять их
  // на path_provider не нужно. Когда появятся проблемы на других
  // устройствах — вернуться к этому вопросу.
  static const String externalDownloadDir = '/storage/emulated/0/Download';
  static const String externalDownloadFallback = '/sdcard/Download';
  static const String compassFolderName = 'Compass40';

  static const String logFileName = 'compass_log.txt';
  static const String trackFileName = 'track_points.csv';
  static const String waypointsFileName = 'track_waypoints.csv';
  static const String mapsFolderName = 'compass40_maps';
  static const String notificationChannelId = 'compass40_tracking_channel';

  /// Ключи SharedPreferences.
  static const String prefUseManualDeclination = 'useManualDeclination';
  static const String prefManualDeclination = 'manualDeclination';
  static const String prefGpsUpdateInterval = 'gpsUpdateInterval';
  static const String prefGpsAveragingSamples = 'gpsAveragingSamples';
  static const String prefAutoSwitchSpeedKmh = 'autoSwitchSpeedKmh';
  static const String prefUiUpdatePeriod = 'uiUpdatePeriod';
  static const String prefCompassSmoothness = 'compassSmoothness';
  static const String prefCompassMode = 'compassMode';
  static const String prefThemeMode = 'themeMode';
  static const String prefRotateModeTimeoutMs = 'rotateModeTimeoutMs';
  static const String prefAnchorCompensationMs = 'anchor_compensation_ms';
  static const String prefPhotoSeverDistance = 'photoSeverDistance';
  static const String prefIsRecordingTrack = 'isRecordingTrack';
  static const String prefAnnouncePeriod = 'announcePeriod';
  static const String prefLoadedTrackColor = 'loadedTrackColor';
  static const String prefAnnounceTargetEnabled = 'announceTargetEnabled';
  static const String prefAnnounceScreenOffEnabled = 'announceScreenOffEnabled';
  static const String prefRoutingMode = 'routingMode';
  static const String prefRoutingProfile = 'routingProfile';
  static const String prefDefaultNavigationMethod = 'defaultNavigationMethod';
  static const String prefCustomBrfProfiles = 'customBrfProfiles';
  static const String prefPersistedActiveTarget = 'persistedActiveTarget';

  static const String prefOffRouteDeviationMeters = 'offRouteDeviationMeters';
  static const String prefOffRouteRerouteTimeoutSec = 'offRouteRerouteTimeoutSec';
  static const double offRouteDeviationDefaultMeters = 40.0;
  static const int offRouteRerouteTimeoutDefaultSec = 15;

  static const String prefFollowBadgeShowDistance = 'followBadgeShowDistance';
  static const String prefFollowBadgeShowDuration = 'followBadgeShowDuration';
  static const String prefFollowBadgeShowTime = 'followBadgeShowTime';
  static const String prefFollowBadgeShowSpeed = 'followBadgeShowSpeed';
  static const String prefFollowBadgeCycleSec = 'followBadgeCycleSec';
  static const int followBadgeCycleDefaultSec = 3;

  static const String prefAutoZoomEnabled = 'autoZoomEnabled';
  static const String prefAutoZoomStartY = 'autoZoomStartY';
  static const String prefAutoZoomMinDistanceMeters = 'autoZoomMinDistanceMeters';
  static const bool autoZoomEnabledDefault = true;
  static const int autoZoomStartYDefault = 150;
  static const double autoZoomMinDistanceDefaultMeters = 50.0;

  static const String prefFileLoggingEnabled = 'fileLoggingEnabled';
  static const bool fileLoggingEnabledDefault = true;

  static const String navMethodAzimuth = 'azimuth';

  static const String navMethodDefault = navMethodAzimuth;
  static const List<String> brouterProfilesDirs = [
    '/storage/emulated/0/Android/media/btools.routingapp/brouter/profiles2',
    '/storage/emulated/0/brouter/profiles2',
    '/storage/emulated/0/Android/data/btools.routingapp/files/brouter/profiles2',
  ];

  static const int loadedTrackColorDefault = 0xFF00BCD4;
  static const int trackColorDefault = 0xFFF44336;
  static const String prefTrackColor = 'trackColor';
  static const String prefTrackLineStyle = 'trackLineStyle';
  static const int trackLineStyleDefault = 0;
  static const String prefLoadedTrackLineStyle = 'loadedTrackLineStyle';
  static const int loadedTrackLineStyleDefault = 3;
  static const String prefMapLineScale = 'mapLineScale';
  static const double mapLineScaleDefault = 1.0;

  static const String prefMapButtonOpacity = 'mapButtonOpacity';
  static const double mapButtonOpacityDefault = 0.3;

  static const String prefLastXmlDirectory = 'lastXmlDirectory';
  static const double trackDashLength = 12.0;
  static const double trackDashGap = 8.0;
  static const double trackDotStep = 15.0;
  static const double trackArrowStepPx = 40.0;
  static const double trackArrowLenPx = 20.0;
  static const double trackArrowHeadLen = 6.0;
  static const double trackArrowHeadAngle = 0.6;
  static const double loadedTrackStepPx = 40.0;
  static const double loadedTrackArrowLenPx = 20.0;
  static const double loadedTrackArrowHeadLen = 6.0;
  static const double loadedTrackArrowHeadAngle = 0.6;
  static const String prefLogItems = 'log_items';
  static const String prefMapProjects = 'map_projects';
  static const String prefCurrentMapProjectId = 'current_map_project_id';
  static const String prefMapTransformPrefix = 'map_transform_';
  static const String prefCompassCalibX = 'compass_calib_x';
  static const String prefCompassCalibY = 'compass_calib_y';
  static const String prefCompassCalibZ = 'compass_calib_z';
  static const String prefCompassCalibRangeX = 'compass_calib_range_x';
  static const String prefCompassCalibRangeY = 'compass_calib_range_y';
  static const String prefCompassCalibRangeZ = 'compass_calib_range_z';
  static const String prefCompassCalibrated = 'compass_calibrated';
  static const String prefCompassCalibMagnitude = 'compass_calib_magnitude';

  static const double minTriangleAngleDegrees = 15.0;
  static const double maxTriangleAngleDegrees = 165.0; // 180 - 15
  static const double minAnchorDistanceMeters = 30.0;
  static const double metersPerDegreeLat = 111320.0;
  static const double earthRadiusMeters = 6371000.0;

  static const int uiUpdatePeriodDefaultMs = 250;
  static const int sensorStabilizationDefaultMs = 500;
  static const int compassSmoothnessDefault = 50;
  static const double autoSwitchSpeedDefaultKmh = 2.5;
  static const int gpsUpdateIntervalDefaultSec = 1;
  static const int gpsAveragingSamplesDefault = 3;
  static const int rotateModeTimeoutDefaultMs = 1000;
  static const double smoothingFactorDefault = 0.5;

  static const double minMapScale = 0.001;
  static const double maxMapScale = 20.0;

  static const double imageFitPaddingFactor = 0.92;
  static const int feedbackDurationMs = 200;
  
  static const double spikeThresholdDegrees = 30.0;
  static const double latestPointWeight = 10.0;
  static const double minTriangleSideMeters = 1.0;
  static const double minTriangleAreaM2 = 1.0;
}
