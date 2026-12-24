import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/home_screen.dart';

const _brandBlue = Color(0xFF172B4D);
const _brandTeal = Color(0xFF24C7B4);

class IbrixApp extends StatefulWidget {
  const IbrixApp({super.key, required this.preferences});

  final SharedPreferences preferences;

  @override
  State<IbrixApp> createState() => _IbrixAppState();
}

class _IbrixAppState extends State<IbrixApp> {
  late bool _isDark;
  late bool _isArabic;

  @override
  void initState() {
    super.initState();
    _isDark = widget.preferences.getBool('darkMode') ?? false;
    _isArabic = widget.preferences.getBool('arabic') ?? true;
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(_isArabic);
    return MaterialApp(
      title: 'IBRIX',
      debugShowCheckedModeBanner: false,
      themeMode: _isDark ? ThemeMode.dark : ThemeMode.light,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      home: HomeScreen(
        strings: strings,
        isDark: _isDark,
        isArabic: _isArabic,
        onDarkModeChanged: (value) {
          setState(() => _isDark = value);
          widget.preferences.setBool('darkMode', value);
        },
        onLanguageChanged: (value) {
          setState(() => _isArabic = value);
          widget.preferences.setBool('arabic', value);
        },
      ),
    );
  }
}

ThemeData _buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: _brandTeal,
    brightness: brightness,
    primary: dark ? const Color(0xFF55D9C9) : _brandBlue,
    secondary: _brandTeal,
    surface: dark ? const Color(0xFF111827) : const Color(0xFFF7F9FC),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: dark ? const Color(0xFF1C2738) : Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
  );
}

class AppStrings {
  const AppStrings(this.isArabic);

  final bool isArabic;

  String get appName => 'IBRIX';
  String get home => isArabic ? 'الرئيسية' : 'Home';
  String get settings => isArabic ? 'الإعدادات' : 'Settings';
  String get back => isArabic ? 'رجوع' : 'Back';
  String get refresh => isArabic ? 'تحديث' : 'Refresh';
  String get loading =>
      isArabic ? 'جارٍ تحميل الموقع...' : 'Loading website...';
  String get connectionTitle =>
      isArabic ? 'تعذّر الاتصال بالإنترنت' : 'You’re offline';
  String get connectionMessage => isArabic
      ? 'تحقق من اتصالك بالإنترنت ثم حاول مرة أخرى.'
      : 'Check your internet connection and try again.';
  String get tryAgain => isArabic ? 'إعادة المحاولة' : 'Try again';
  String get darkMode => isArabic ? 'الوضع الداكن' : 'Dark mode';
  String get language => isArabic ? 'اللغة' : 'Language';
  String get arabic => 'العربية';
  String get english => 'English';
  String get share => isArabic ? 'مشاركة التطبيق' : 'Share app';
  String get rate => isArabic ? 'تقييم التطبيق' : 'Rate app';
  String get about => isArabic ? 'حول التطبيق' : 'About';
  String get privacy => isArabic ? 'سياسة الخصوصية' : 'Privacy policy';
  String get menu => isArabic ? 'القائمة' : 'Menu';
  String get designer => isArabic ? 'مصمم الموقع' : 'Website designer';
  String get designerName =>
      isArabic ? 'إبراهيم أسامة إبراهيم' : 'Ibrahim Osama Ibrahim';
  String get siteInformation =>
      isArabic ? 'معلومات الموقع' : 'Website information';
  String get website => isArabic ? 'زيارة الموقع' : 'Visit website';
  String get version => isArabic ? 'الإصدار' : 'Version';
  String get developer => isArabic ? 'المطوّر' : 'Developer';
  String get downloadStarted =>
      isArabic ? 'بدأ تنزيل الملف. ستصلك إشعارات التقدم.' : 'Download started.';
  String get downloadFailed =>
      isArabic ? 'تعذّر بدء التنزيل.' : 'Could not start the download.';
  String get openLinkFailed =>
      isArabic ? 'تعذّر فتح الرابط.' : 'Could not open this link.';
  String get aboutDescription => isArabic
      ? 'IBRIX منصة لاستعراض برامج سطح المكتب وتطبيقات أندرويد، والتعرّف على مميزاتها والوصول إلى روابط التحميل.'
      : 'IBRIX is a hub for discovering desktop software and Android apps, learning about their features, and finding download links.';
  String get privacyDescription => isArabic
      ? 'يعرض التطبيق موقع IBRIX داخل WebView. لا يجمع التطبيق معلومات شخصية ولا يستخدم أدوات تحليل أو تتبع. قد يعالج الموقع البيانات وفق سياسة الخصوصية الخاصة به، كما قد تسجل خدمة الاستضافة معلومات تقنية أساسية لتقديم الموقع.'
      : 'This app displays the IBRIX website in a WebView. The app does not collect personal information or use analytics or tracking. The website may process data under its own privacy policy, and its hosting provider may record basic technical information to serve the site.';
}
