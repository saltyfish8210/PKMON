import '../../data/model/study_models.dart';

typedef LocationSample = LocationSampleDto;

class LocationError {
  const LocationError({
    required this.code,
    required this.message,
    this.fatal = true,
  });

  /// PERMISSION_DENIED | SERVICE_DISABLED | UNKNOWN | NOT_IMPLEMENTED |
  /// RECOVERING | RECOVERY_FAILED | MOCKED
  final String code;

  final String message;

  /// true：上层应停止采样；false：仅提示（例如断流恢复中的 RECOVERING）。
  final bool fatal;
}
