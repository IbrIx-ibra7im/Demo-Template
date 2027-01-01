import 'package:flutter/material.dart';

/// ============================================================================
/// لوحة التحكم المركزية لتطبيق Template (White-Label AppConfig)
/// ============================================================================
///
/// عدّل القيم في هذا الملف فقط لتحويل التطبيق إلى أي تطبيق آخر بالكامل
/// (الاسم، الوصف، الموقع، المستودع، الألوان، الخط، بيانات المطوّر، والميزات)
/// دون الحاجة لتعديل أي شاشة أو خدمة داخل `lib/`.
///
/// ملاحظة لتغيير الهوية على مستوى نظام Android نفسه (عند إصدار تطبيق مستقل):
/// 1) `applicationId` و `namespace` في `android/app/build.gradle.kts`
/// 2) اسم التطبيق `android:label` في `android/app/src/main/AndroidManifest.xml`
/// 3) أيقونة التطبيق في `android/app/src/main/res/drawable/ic_launcher.xml`
///    و `android/app/src/main/res/mipmap-*`
class AppConfig {
  const AppConfig._();

  // ===========================================================================
  // 1) هوية التطبيق والنصوص الأساسية
  // ===========================================================================

  /// اسم التطبيق الظاهر في الواجهة والمشاركة والرسائل
  static const String appName = 'IBRIX';

  /// الحرف الظاهر داخل شعار التطبيق المربّع (BrandMark)
  static String get appBadgeLetter =>
      appName.trim().isEmpty ? 'A' : appName.trim()[0].toUpperCase();

  /// عبارة تعريفية قصيرة أسفل الشعار في شاشة الإعدادات
  static const String appTagline = 'تجربتك للبرامج والتطبيقات';

  /// وصف صفحة «حول التطبيق»
  static const String aboutDescription =
      'منصة لاستعراض برامج سطح المكتب وتطبيقات أندرويد، والتعرّف على مميزاتها والوصول إلى روابط التحميل.';

  /// نص صفحة «سياسة الخصوصية»
  static const String privacyDescription =
      'يعرض هذا التطبيق الموقع داخل WebView. لا يجمع التطبيق معلومات شخصية ولا يستخدم أدوات تحليل أو تتبع. قد يعالج الموقع البيانات وفق سياسة الخصوصية الخاصة به، كما قد تسجل خدمة الاستضافة معلومات تقنية أساسية لتقديم الموقع.';

  /// نص رسالة «مشاركة التطبيق»
  static String get shareMessage => 'تصفّح التطبيق والموقع من هنا: $websiteUrl';

  /// النص الظاهر أثناء شريط تحميل البيانات عند فتح التطبيق
  static const String loadingMessage = 'جارٍ تحميل البيانات...';

  // ===========================================================================
  // 2) الموقع الإلكتروني ومستودع GitHub (عدّل هنا لتغيير الربط بالكامل)
  // ===========================================================================

  /// رابط الموقع الرئيسي الذي يُعرض داخل WebView ويُستخدم في المشاركة
  static const String websiteUrl = 'https://ibrix-ibra7im.github.io';

  /// رابط زر «تقييم التطبيق» (ضع رابط المتجر عند توفره، أو اتركه مطابقاً للموقع)
  static const String rateUrl = websiteUrl;

  /// رقم واتساب للتواصل المباشر (بصيغة دولية بدون +)
  static const String whatsappNumber = '249906840981';

  /// رابط واتساب المباشر
  static String get whatsappUrl =>
      'https://wa.me/${whatsappNumber.replaceAll(RegExp(r'[^0-9]'), '')}';

  /// مسار أيقونة التطبيق المعروضة بجانب الاسم أسفل الصورة في القائمة
  static const String brandIconAsset = 'assets/images/ibrix_icon.jpg';

  /// رابط مستودع GitHub الكامل (يدعم صيغة .git أو بدونها)
  static const String repositoryUrl =
      'https://github.com/IbrIx-ibra7im/Demo-Template.git';

  /// الفرع الذي يُقرأ منه ملف الإشعارات
  static const String githubBranch = 'main';

  /// اسم ملف بيان التحديث المرفق داخل GitHub Releases
  static const String updateManifestName = 'update.json';

  /// اسم ملف الإشعارات داخل المستودع
  static const String notificationsFileName = 'notifications.json';

  /// معرّف (User-Agent) المستخدم في طلبات الشبكة
  static const String userAgent = 'IBRIX-App-Updater';

  // ===========================================================================
  // 3) بيانات المصمّم / المطوّر
  // ===========================================================================

  /// اسم المصمّم أو المطوّر الظاهر في القائمة الجانبية وصفحات المعلومات
  static const String designerName = 'إبراهيم أسامة إبراهيم';

  /// المسمّى الظاهر أسفل الاسم
  static const String designerRole = 'مصمم الموقع';

  /// مسار الشعار / الصورة الظاهرة في أعلى القائمة الجانبية
  static const String designerAvatarAsset = 'assets/images/ibrix_logo.png';

  // ===========================================================================
  // 4) الألوان والخطوط (الهوية البصرية للتطبيق بالكامل)
  // ===========================================================================

  /// اسم عائلة الخط المسجّلة في `pubspec.yaml`
  static const String fontFamily = 'Tajawal';

  /// اللون الأساسي (العناوين، الأزرار الرئيسية، ترويسة القائمة)
  static const Color primaryColor = Color(0xFF172B4D);

  /// اللون الثانوي (المؤشرات، شريط التحميل، الشارات النشطة)
  static const Color secondaryColor = Color(0xFF14B8A6);

  /// درجة داكنة من اللون الثانوي (الأيقونات والروابط الثانوية)
  static const Color secondaryDarkColor = Color(0xFF0F766E);

  /// لون المنتصف في التدرجات اللونية
  static const Color headerGradientMidColor = Color(0xFF137A96);

  /// لون خلفية الشاشات
  static const Color surfaceColor = Color(0xFFF6F8FB);

  /// لون الحدود والفواصل الناعمة
  static const Color borderColor = Color(0xFFE4E9F1);

  /// لون شارة الإشعارات غير المقروءة
  static const Color unreadBadgeColor = Color(0xFFEF4444);

  /// ألوان الشعار (BrandMark)
  static const Color brandGradientStart = Color(0xFF2DD4BF);
  static const Color brandGradientEnd = Color(0xFF159BBA);
  static const Color brandShadowColor = Color(0xFF24C7B4);

  // ===========================================================================
  // 5) تفعيل / تعطيل الميزات (Feature Flags)
  // ===========================================================================

  /// تفعيل نظام التحديثات من GitHub Releases
  static const bool enableUpdates = true;

  /// جعل جميع التحديثات المتاحة إجبارية وتُعرض مباشرة في الشاشة الرئيسية
  static const bool forceAllUpdates = true;

  /// تفعيل نظام الإشعارات من ملف notifications.json على GitHub
  static const bool enableNotifications = true;

  /// تفعيل اعتراض وتنزيل الملفات (.apk, .pdf, .zip...) من داخل WebView
  static const bool enableExternalDownloads = true;

  // ===========================================================================
  // 6) إعدادات المهلة والكاش وقنوات النظام
  // ===========================================================================

  static const Duration requestTimeout = Duration(seconds: 15);
  static const Duration cacheDuration = Duration(minutes: 30);
  static const Duration downloadConnectTimeout = Duration(seconds: 30);
  static const Duration downloadReceiveTimeout = Duration(seconds: 30);
  static const Duration notificationsCheckInterval = Duration(minutes: 15);

  /// قنوات الربط مع Android (MainActivity.kt) — لا تعدّلها إلا مع تعديل Kotlin
  static const String downloadsMethodChannel = 'ibrix/downloads';
  static const String updateMethodChannel = 'com.ibrix.app/update';
  static const String notificationsMethodChannel =
      'com.ibrix.app/notifications';
  static const String ttsMethodChannel = 'com.ibrix.app/tts';

  // ===========================================================================
  // 7) روابط مشتقّة تلقائياً (لا حاجة لتعديلها)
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
      throw FormatException(
        'يجب أن يحتوي الرابط على اسم المالك والمستودع: $url',
      );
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
