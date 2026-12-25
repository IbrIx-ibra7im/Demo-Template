import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/home_screen.dart';

const _brandBlue = Color(0xFF172B4D);
const _brandTeal = Color(0xFF24C7B4);

class IbrixApp extends StatelessWidget {
  const IbrixApp({super.key, this.preferences});

  final SharedPreferences? preferences;

  @override
  Widget build(BuildContext context) {
    const strings = AppStrings();
    return MaterialApp(
      title: 'IBRIX',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      themeMode: ThemeMode.light,
      theme: _buildTheme(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const HomeScreen(strings: strings),
    );
  }
}

ThemeData _buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: _brandTeal,
    brightness: Brightness.light,
    primary: _brandBlue,
    secondary: _brandTeal,
    surface: const Color(0xFFF7F9FC),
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
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
  );
}

class AppStrings {
  const AppStrings();

  String get appName => 'IBRIX';
  String get home => 'الرئيسية';
  String get settings => 'الإعدادات';
  String get notifications => 'الإشعارات';
  String get back => 'رجوع';
  String get refresh => 'تحديث';
  String get loading => 'جارٍ تحميل الموقع...';
  String get connectionTitle => 'تعذّر الاتصال بالإنترنت';
  String get connectionMessage =>
      'تحقق من اتصالك بالإنترنت ثم حاول مرة أخرى.';
  String get tryAgain => 'إعادة المحاولة';
  String get share => 'مشاركة التطبيق';
  String get rate => 'تقييم التطبيق';
  String get about => 'حول التطبيق';
  String get privacy => 'سياسة الخصوصية';
  String get menu => 'القائمة';
  String get designer => 'مصمم الموقع';
  String get designerName => 'إبراهيم أسامة إبراهيم';
  String get siteInformation => 'معلومات الموقع';
  String get version => 'الإصدار';
  String get developer => 'المطوّر';
  String get downloadStarted => 'بدأ تنزيل الملف. ستصلك إشعارات التقدم.';
  String get downloadFailed => 'تعذّر بدء التنزيل.';
  String get openLinkFailed => 'تعذّر فتح الرابط.';
  String get aboutDescription =>
      'IBRIX منصة لاستعراض برامج سطح المكتب وتطبيقات أندرويد، والتعرّف على مميزاتها والوصول إلى روابط التحميل.';
  String get privacyDescription =>
      'يعرض التطبيق موقع IBRIX داخل WebView. لا يجمع التطبيق معلومات شخصية ولا يستخدم أدوات تحليل أو تتبع. قد يعالج الموقع البيانات وفق سياسة الخصوصية الخاصة به، كما قد تسجل خدمة الاستضافة معلومات تقنية أساسية لتقديم الموقع.';
}
