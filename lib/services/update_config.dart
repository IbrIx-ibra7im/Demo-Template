import '../config/app_config.dart';

/// طبقة توافق تعيد توجيه كل ثوابت التحديث والإشعارات إلى [AppConfig].
///
/// لتغيير المستودع أو الروابط، عدّل ملف `lib/config/app_config.dart` فقط.
class UpdateConfig {
  const UpdateConfig._();

  static String get githubOwner => AppConfig.githubOwner;
  static String get repository => AppConfig.githubRepository;
  static String get userAgent => AppConfig.userAgent;
  static String get manifestAssetName => AppConfig.updateManifestName;
  static Duration get requestTimeout => AppConfig.requestTimeout;
  static Duration get cacheDuration => AppConfig.cacheDuration;

  static String get releasesUrl => AppConfig.releasesUrl;
  static String get latestReleaseApiUrl => AppConfig.latestReleaseApiUrl;
  static String get releasesApiUrl => AppConfig.releasesApiUrl;
  static String get notificationsBranch => AppConfig.githubBranch;
  static String get notificationsUrl => AppConfig.notificationsUrl;
  static String get notificationsFallbackApiUrl =>
      AppConfig.notificationsFallbackApiUrl;
}
