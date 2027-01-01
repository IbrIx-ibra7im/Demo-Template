import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ibrix/app.dart';
import 'package:ibrix/config/app_config.dart';
import 'package:ibrix/models/bag_document.dart';
import 'package:ibrix/screens/account_screen.dart';
import 'package:ibrix/screens/bag_screen.dart';
import 'package:ibrix/screens/settings_screen.dart';
import 'package:ibrix/services/notification_service.dart';
import 'package:ibrix/services/update_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Arabic labels are available', () {
    const strings = AppStrings();
    expect(strings.connectionTitle, 'تعذّر الاتصال بالإنترنت');
    expect(strings.notifications, 'الإشعارات');
    expect(strings.bag, 'الحقيبة');
    expect(strings.myAccount, 'حسابي');
    expect(strings.settings, 'الإعدادات');
    expect(strings.appName, 'IBRIX');
  });

  test('version comparison handles semantic parts and build suffixes', () {
    expect(UpdateService.cleanVersion('v1.2.3+12'), '1.2.3');
    expect(UpdateService.isNewerVersion('1.10.0', '1.9.9'), isTrue);
    expect(UpdateService.isNewerVersion('1.2.3+9', 'v1.2.3+8'), isTrue);
    expect(UpdateService.isNewerVersion('1.2.3', '1.2.3'), isFalse);
    expect(UpdateService.isNewerVersion('1.0.1', '1.0.0.0'), isTrue);
    expect(UpdateService.isNewerVersion('1.0.0', '1.0.0.0'), isFalse);
    expect(UpdateService.isNewerVersion('1.2.0', '1.1'), isTrue);
  });

  test('stable GitHub releases are ordered by semantic version', () {
    final ordered = UpdateService.orderStableReleases([
      {'tag_name': 'v1.0.0', 'draft': false, 'prerelease': false},
      {'tag_name': 'v1.0.1', 'draft': false, 'prerelease': false},
      {'tag_name': 'v2.0.0-rc.1', 'draft': false, 'prerelease': true},
    ]);

    expect(ordered.first['tag_name'], 'v1.0.1');
    expect(ordered, hasLength(2));
  });

  test('download progress formats sizes and clamps the progress fraction', () {
    const progress = DownloadProgress(
      receivedBytes: 1536,
      totalBytes: 1024,
      bytesPerSecond: 1024,
      remaining: Duration(seconds: 3),
    );

    expect(progress.fraction, 1);
    expect(progress.receivedSize, '1.5 ك.ب');
    expect(progress.speed, '1.0 ك.ب/ث');
    expect(progress.remainingTime, '3 ث');
  });

  test('GitHub notifications are parsed, deduplicated, and sorted newest first', () {
    final items = NotificationService.parseNotifications({
      'notifications': [
        {
          'id': 'old',
          'title': 'إشعار قديم',
          'body': 'نص قديم',
          'type': 'info',
          'url': 'http://insecure.example.com',
          'createdAt': '2026-12-20T10:00:00Z',
        },
        {
          'id': 'new',
          'title': 'إشعار جديد',
          'body': 'نص جديد',
          'type': 'update',
          'url': 'https://ibrix-ibra7im.github.io/',
          'createdAt': '2026-12-25T10:00:00Z',
          'minVersion': '1.0.0',
          'maxVersion': '1.5.0',
        },
        {
          'id': 'new',
          'title': 'مكرر',
          'body': 'يجب تجاهله',
        },
        {
          'id': 'invalid-missing-body',
          'title': 'ناقص',
        },
      ],
    });

    expect(items, hasLength(2));
    expect(items.first.id, 'new');
    expect(items.first.type, AppNotificationType.update);
    expect(items.first.url?.toString(), 'https://ibrix-ibra7im.github.io/');
    expect(items.first.matchesVersion('1.0.0'), isTrue);
    expect(items.first.matchesVersion('2.0.0'), isFalse);
    expect(items.last.url, isNull);
  });

  test('AppConfig parses GitHub repository URLs with or without .git', () {
    final withGit = AppConfig.parseGitHubRepository(
      'https://github.com/IbrIx-ibra7im/Demo-Template.git',
    );
    final withoutGit = AppConfig.parseGitHubRepository(
      'https://github.com/OtherOwner/OtherRepo/',
    );
    expect(withGit.owner, 'IbrIx-ibra7im');
    expect(withGit.repository, 'Demo-Template');
    expect(withoutGit.owner, 'OtherOwner');
    expect(withoutGit.repository, 'OtherRepo');
    expect(
      () => AppConfig.parseGitHubRepository('https://example.com/a/b'),
      throwsFormatException,
    );
  });

  test('formatUpdateError hides technical exception prefixes', () {
    expect(
      formatUpdateError(
        const FormatException('لا يوجد إصدار مستقر منشور لنظام Android.'),
      ),
      'لا يوجد إصدار مستقر منشور لنظام Android.',
    );
    expect(
      formatUpdateError(StateError('فشل مؤقت')).contains('StateError'),
      isFalse,
    );
  });

  testWidgets(
      'AccountScreen shows settings and entering Settings activates background notifications',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel(AppConfig.notificationsMethodChannel),
      (call) async {
        calls.add(call);
        return switch (call.method) {
          'areNotificationsEnabled' => false,
          'requestPermission' => true,
          'syncBackgroundConfig' => true,
          'isBackgroundScheduled' => true,
          'getBackgroundShownIds' => <String>[],
          'getLastBackgroundCheck' => null,
          _ => null,
        };
      },
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel(AppConfig.notificationsMethodChannel),
        null,
      );
    });

    const strings = AppStrings();

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: AccountScreen(strings: strings),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('حسابي'), findsOneWidget);
    expect(find.text('الإعدادات'), findsOneWidget);
    expect(find.text('الإشعارات'), findsNothing);
    expect(find.text('الانتقال إلى الموقع'), findsNothing);
    expect(find.text('التواصل والمشاركة'), findsNothing);
    expect(find.text('معلومات'), findsNothing);
    expect(find.text('واتساب'), findsNothing);
    expect(find.textContaining('الإصدار'), findsNothing);

    await tester.tap(find.text('الإعدادات'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('الإشعارات في خلفية الهاتف'), findsOneWidget);
    expect(find.text('إظهار الإشعار في الشاشة الرئيسية'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('التواصل والمشاركة'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('التواصل والمشاركة'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('واتساب'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('واتساب'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('معلومات'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('معلومات'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('الإصدار'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('الإصدار'), findsOneWidget);
    expect(calls.any((c) => c.method == 'requestPermission'), isTrue);
    final syncCall =
        calls.lastWhere((c) => c.method == 'syncBackgroundConfig');
    final syncArgs = Map<String, dynamic>.from(syncCall.arguments as Map);
    expect(syncArgs['backgroundEnabled'], isTrue);
    expect(syncArgs['showOnHomeScreen'], isTrue);
  });

  testWidgets('BagScreen renders all tools and translator controls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: BagScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('بحث في المستندات...'), findsOneWidget);
    expect(find.text('مسح ضوئي'), findsOneWidget);
    expect(find.text('مسح متعدد'), findsOneWidget);
    expect(find.text('بطاقة ID'), findsOneWidget);
    expect(find.text('توقيع وطمس'), findsOneWidget);
    expect(find.text('أدوات PDF'), findsOneWidget);
    expect(find.text('استيراد صور'), findsOneWidget);
    expect(find.text('استيراد ملفات'), findsOneWidget);
    expect(find.text('استخراج النص'), findsOneWidget);
    expect(find.text('المترجم الفوري (إنجليزي ⇄ عربي)'), findsOneWidget);
    expect(find.text('تصوير وترجمة'), findsOneWidget);
    expect(find.text('ترجمة صورة'), findsOneWidget);
    expect(find.text('ترجمة نص'), findsOneWidget);
    expect(find.text('الأخيرة'), findsOneWidget);
    expect(find.text('عرض الكل'), findsOneWidget);
  });

  test('BagDocument serializes and matches search queries', () {
    final doc = BagDocument(
      id: '1',
      title: 'عقد إيجار شقة',
      type: BagDocumentType.pdf,
      filePath: '/tmp/contract.pdf',
      createdAt: DateTime(2027, 1, 1),
      pageCount: 3,
      sizeBytes: 2048,
      textContent: 'اتفاقية إيجار',
      mimeExtension: 'pdf',
    );
    final restored = BagDocument.fromJson(doc.toJson());
    expect(restored, isNotNull);
    expect(restored!.title, 'عقد إيجار شقة');
    expect(restored.formattedSize, '2.0 ك.ب');
    expect(restored.isPdf, isTrue);
    expect(restored.matchesQuery('إيجار'), isTrue);
    expect(restored.matchesQuery('pdf'), isTrue);
    expect(restored.matchesQuery('غير موجود'), isFalse);
  });
}
