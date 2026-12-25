/// ملف الإعدادات المركزي لتطبيق IBRIX.
///
/// لتغيير مستودع GitHub أو الموقع أو ملفات التحديث والإشعارات،
/// عدّل القيم في هذا الملف فقط دون الحاجة لتعديل أي ملف آخر في التطبيق.
class AppConfig {
  const AppConfig._();

  // ===========================================================================
  // 1) إعدادات مستودع GitHub — عدّل رابط المستودع هنا فقط
  // ===========================================================================

  /// رابط المستودع الكامل (يدعم صيغة .git أو بدونها)
  static const String repositoryUrl =
      'https://github.com/IbrIx-ibra7im/Demo-Template.git';

  /// الفرع الذي يُقرأ منه ملف الإشعارات
  static const String githubBranch = 'main';

  /// اسم ملف بيان التحديث المرفق داخل GitHub Releases
  static const String updateManifestName = 'update.json';

  /// اسم ملف الإشعارات داخل المستودع
  static const String notificationsFileName = 'notifications.json';

  // ===========================================================================
  // 2) إعدادات الموقع والهوية
  // ===========================================================================

  /// رابط الموقع المعروض داخل التطبيق والمشاركة والتقييم
  static const String websiteUrl = 'https://ibrix-ibra7im.github.io/';

  /// اسم المعرّف (User-Agent) المستخدم في طلبات الشبكة
  static const String userAgent = 'IBRIX-App-Updater';

  // ===========================================================================
  // 3) إعدادات المهلة والتحديث الدوري والكاش
  // ===========================================================================

  static const Duration requestTimeout = Duration(seconds: 15);
  static const Duration cacheDuration = Duration(minutes: 30);
  static const Duration downloadConnectTimeout = Duration(seconds: 30);
  static const Duration downloadReceiveTimeout = Duration(seconds: 30);
  static const Duration notificationsCheckInterval = Duration(minutes: 15);

  // ===========================================================================
  // 4) روابط مشتقّة تلقائياً (لا حاجة لتعديلها)
  // ===========================================================================

  static final ({String owner, String repository}) _parsedRepository =
      parseGitHubRepository(repositoryUrl);

  /// اسم صاحب المستودع على GitHub
  static String get githubOwner => _parsedRepository.owner;

  /// اسم المستودع على GitHub (بدون .git)
  static String get githubRepository => _parsedRepository.repository;

  /// المعرّف المختصر للمستودع بصيغة owner/repo
  static String get repositorySlug => '$githubOwner/$githubRepository';

  /// النطاق الرئيسي للموقع
  static String get websiteHost => Uri.parse(websiteUrl).host;

  /// صفحة الإصدارات على GitHub
  static String get releasesUrl =>
      'https://github.com/$githubOwner/$githubRepository/releases';

  /// API أحدث إصدار
  static String get latestReleaseApiUrl =>
      'https://api.github.com/repos/$githubOwner/$githubRepository/releases/latest';

  /// API قائمة الإصدارات
  static String get releasesApiUrl =>
      'https://api.github.com/repos/$githubOwner/$githubRepository/releases?per_page=100';

  /// بادئة روابط تحميل مرفقات الإصدارات الموثوقة
  static String get releaseDownloadPrefix =>
      '/$githubOwner/$githubRepository/releases/download/';

  /// بادئة روابط API مرفقات الإصدارات الموثوقة
  static String get releaseAssetApiPrefix =>
      '/repos/$githubOwner/$githubRepository/releases/assets/';

  /// رابط ملف الإشعارات المباشر من GitHub
  static String get notificationsUrl =>
      'https://raw.githubusercontent.com/$githubOwner/$githubRepository/$githubBranch/$notificationsFileName';

  /// الرابط الاحتياطي لجلب الإشعارات عبر GitHub Contents API
  static String get notificationsFallbackApiUrl =>
      'https://api.github.com/repos/$githubOwner/$githubRepository/contents/$notificationsFileName?ref=$githubBranch';

  /// يستخرج owner و repository من رابط GitHub (مع أو بدون .git).
  static ({String owner, String repository}) parseGitHubRepository(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.scheme != 'https' || uri.host != 'github.com') {
      throw FormatException('رابط مستودع GitHub غير صالح: $url');
    }
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (segments.length < 2) {
      throw FormatException('يجب أن يحتوي الرابط على اسم المالك والمستودع: $url');
    }
    final owner = segments[0];
    final repo = segments[1].endsWith('.git')
        ? segments[1].substring(0, segments[1].length - 4)
        : segments[1];
    if (owner.isEmpty || repo.isEmpty) {
      throw FormatException('تعذّر استخراج بيانات المستودع من الرابط: $url');
    }
    return (owner: owner, repository: repo);
  }
}
