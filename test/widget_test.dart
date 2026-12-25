import 'package:flutter_test/flutter_test.dart';
import 'package:ibrix/app.dart';
import 'package:ibrix/config/app_config.dart';
import 'package:ibrix/services/notification_service.dart';
import 'package:ibrix/services/update_service.dart';

void main() {
  test('Arabic labels are available', () {
    const strings = AppStrings();
    expect(strings.connectionTitle, 'تعذّر الاتصال بالإنترنت');
    expect(strings.notifications, 'الإشعارات');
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
}
