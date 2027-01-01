import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config/app_config.dart';
import 'screens/home_screen.dart';

class IbrixApp extends StatelessWidget {
  const IbrixApp({super.key, this.preferences});

  final SharedPreferences? preferences;

  @override
  Widget build(BuildContext context) {
    const strings = AppStrings();
    return MaterialApp(
      title: AppConfig.appName,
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
  const primary = AppConfig.primaryColor;
  const secondary = AppConfig.secondaryColor;
  const surface = AppConfig.surfaceColor;
  const border = AppConfig.borderColor;
  const font = AppConfig.fontFamily;

  final scheme = ColorScheme.fromSeed(
    seedColor: secondary,
    brightness: Brightness.light,
    primary: primary,
    secondary: secondary,
    surface: surface,
  );
  final baseText = ThemeData(
    brightness: Brightness.light,
    fontFamily: font,
  ).textTheme;
  final textTheme = baseText
      .copyWith(
        headlineSmall: baseText.headlineSmall?.copyWith(
          fontWeight: FontWeight.w800,
          color: primary,
          height: 1.35,
        ),
        titleLarge: baseText.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          fontSize: 20,
          color: primary,
          height: 1.35,
        ),
        titleMedium: baseText.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 16,
          color: primary,
          height: 1.35,
        ),
        titleSmall: baseText.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          fontSize: 14,
          color: primary,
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
      .apply(fontFamily: font);

  return ThemeData(
    useMaterial3: true,
    fontFamily: font,
    colorScheme: scheme,
    textTheme: textTheme,
    scaffoldBackgroundColor: surface,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: primary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 1,
      shadowColor: Color(0x140F172A),
      centerTitle: false,
      toolbarHeight: 64,
      shape: Border(bottom: BorderSide(color: border, width: 1)),
      titleTextStyle: TextStyle(
        fontFamily: font,
        fontSize: 19,
        fontWeight: FontWeight.w800,
        color: primary,
      ),
      iconTheme: IconThemeData(color: primary, size: 22),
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
        side: const BorderSide(color: border, width: 1),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        textStyle: const TextStyle(
          fontFamily: font,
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
          fontFamily: font,
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: primary,
      contentTextStyle: const TextStyle(
        fontFamily: font,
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
      checkmarkColor: AppConfig.secondaryDarkColor,
      side: const BorderSide(color: border),
      labelStyle: const TextStyle(
        fontFamily: font,
        fontWeight: FontWeight.w700,
        fontSize: 13,
        color: primary,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dividerTheme: const DividerThemeData(
      color: border,
      thickness: 1,
      space: 1,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: const Color(0xFFCCFBF1),
      height: 68,
      elevation: 0,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontFamily: font,
          fontSize: 12.5,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          color: selected ? AppConfig.secondaryDarkColor : const Color(0xFF64748B),
        );
      }),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 24,
          color: selected ? AppConfig.secondaryDarkColor : const Color(0xFF64748B),
        );
      }),
    ),
  );
}

class AppStrings {
  const AppStrings();

  String get appName => AppConfig.appName;
  String get appTagline => AppConfig.appTagline;
  String get home => 'الرئيسية';
  String get bag => 'الحقيبة';
  String get myAccount => 'حسابي';
  String get settings => 'الإعدادات';
  String get notifications => 'الإشعارات';
  String get back => 'رجوع';
  String get refresh => 'تحديث';
  String get loading => AppConfig.loadingMessage;
  String get connectionTitle => 'تعذّر الاتصال بالإنترنت';
  String get connectionMessage =>
      'تحقق من اتصالك بالإنترنت ثم حاول مرة أخرى.';
  String get tryAgain => 'إعادة المحاولة';
  String get share => 'مشاركة التطبيق';
  String get rate => 'تقييم التطبيق';
  String get about => 'حول التطبيق';
  String get privacy => 'سياسة الخصوصية';
  String get menu => 'القائمة';
  String get designer => AppConfig.designerRole;
  String get designerName => AppConfig.designerName;
  String get siteInformation => 'معلومات الموقع';
  String get version => 'الإصدار';
  String get developer => 'المطوّر';
  String get downloadStarted => 'بدأ تنزيل الملف. ستصلك إشعارات التقدم.';
  String get downloadFailed => 'تعذّر بدء التنزيل.';
  String get openLinkFailed => 'تعذّر فتح الرابط.';
  String get aboutDescription => AppConfig.aboutDescription;
  String get privacyDescription => AppConfig.privacyDescription;
}
