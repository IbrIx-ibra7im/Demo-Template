import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/home_screen.dart';

const _brandBlue = Color(0xFF172B4D);
const _brandTeal = Color(0xFF14B8A6);
const _surfaceColor = Color(0xFFF6F8FB);
const _borderColor = Color(0xFFE4E9F1);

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
    surface: _surfaceColor,
  );
  final baseText = ThemeData(
    brightness: Brightness.light,
    fontFamily: 'Tajawal',
  ).textTheme;
  final textTheme = baseText
      .copyWith(
        headlineSmall: baseText.headlineSmall?.copyWith(
          fontWeight: FontWeight.w800,
          color: _brandBlue,
          height: 1.35,
        ),
        titleLarge: baseText.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          fontSize: 20,
          color: _brandBlue,
          height: 1.35,
        ),
        titleMedium: baseText.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 16,
          color: _brandBlue,
          height: 1.35,
        ),
        titleSmall: baseText.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 14,
          color: _brandBlue,
          height: 1.35,
        ),
        bodyLarge: baseText.bodyLarge?.copyWith(
          fontWeight: FontWeight.w500,
          fontSize: 15,
          color: const Color(0xFF1F2937),
          height: 1.55,
        ),
        bodyMedium: baseText.bodyMedium?.copyWith(
          fontWeight: FontWeight.w400,
          fontSize: 14,
          color: const Color(0xFF334155),
          height: 1.5,
        ),
        bodySmall: baseText.bodySmall?.copyWith(
          fontWeight: FontWeight.w500,
          fontSize: 12.5,
          color: const Color(0xFF64748B),
          height: 1.4,
        ),
        labelLarge: baseText.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
        labelMedium: baseText.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      )
      .apply(fontFamily: 'Tajawal');

  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Tajawal',
    colorScheme: scheme,
    textTheme: textTheme,
    scaffoldBackgroundColor: _surfaceColor,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: _brandBlue,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 1,
      shadowColor: const Color(0x140F172A),
      centerTitle: false,
      toolbarHeight: 64,
      shape: const Border(bottom: BorderSide(color: _borderColor, width: 1)),
      titleTextStyle: const TextStyle(
        fontFamily: 'Tajawal',
        fontSize: 19,
        fontWeight: FontWeight.w800,
        color: _brandBlue,
      ),
      iconTheme: const IconThemeData(color: _brandBlue, size: 22),
    ),
    drawerTheme: const DrawerThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      width: 304,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(left: Radius.circular(24)),
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: _borderColor, width: 1),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        textStyle: const TextStyle(
          fontFamily: 'Tajawal',
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        textStyle: const TextStyle(
          fontFamily: 'Tajawal',
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: _brandBlue,
      contentTextStyle: const TextStyle(
        fontFamily: 'Tajawal',
        color: Colors.white,
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
      ),
      actionTextColor: const Color(0xFF5EEAD4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: const Color(0xFFCCFBF1),
      checkmarkColor: const Color(0xFF0F766E),
      side: const BorderSide(color: _borderColor),
      labelStyle: const TextStyle(
        fontFamily: 'Tajawal',
        fontWeight: FontWeight.w700,
        fontSize: 13,
        color: _brandBlue,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dividerTheme: const DividerThemeData(
      color: _borderColor,
      thickness: 1,
      space: 1,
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
  String get loading => 'جارٍ تحميل البيانات...';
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
