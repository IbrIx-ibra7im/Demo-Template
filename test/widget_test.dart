import 'package:flutter_test/flutter_test.dart';
import 'package:ibrix/app.dart';
import 'package:ibrix/services/update_service.dart';

void main() {
  test('Arabic and English labels are available', () {
    expect(const AppStrings(true).connectionTitle, 'تعذّر الاتصال بالإنترنت');
    expect(const AppStrings(false).connectionTitle, 'You’re offline');
    expect(const AppStrings(false).appName, 'IBRIX');
  });

  test('version comparison handles semantic parts and build suffixes', () {
    expect(UpdateService.cleanVersion('v1.2.3+12'), '1.2.3');
    expect(UpdateService.isNewerVersion('1.10.0', '1.9.9'), isTrue);
    expect(UpdateService.isNewerVersion('1.2.3+9', 'v1.2.3+8'), isTrue);
    expect(UpdateService.isNewerVersion('1.2.3', '1.2.3'), isFalse);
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
}
