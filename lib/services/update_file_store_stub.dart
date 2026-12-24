import 'package:dio/dio.dart';

typedef FileProgressCallback =
    void Function(int receivedBytes, int totalBytes, double bytesPerSecond);

class UpdateFileStore {
  Future<void> verifyFile({
    required String path,
    required int? expectedSize,
    required String expectedSha256,
    required bool verifyApk,
  }) => throw UnsupportedError('File updates are unavailable on this platform.');

  Future<String> download({
    required Uri url,
    required String fileName,
    required int? expectedSize,
    required String expectedSha256,
    required bool verifyApk,
    required CancelToken cancelToken,
    required FileProgressCallback onProgress,
    required void Function() onVerifying,
  }) =>
      throw UnsupportedError('File updates are unavailable on this platform.');

  Future<void> cancel(CancelToken token) async {
    if (!token.isCancelled) token.cancel('cancelled');
  }

  Future<void> validateAndroidApk(String path, int? versionCode) async =>
      throw UnsupportedError('Android APK installation is unavailable.');

  Future<bool> canRequestAndroidInstall() async => false;

  Future<void> openAndroidInstallSettings() async =>
      throw UnsupportedError('Android install permissions are unavailable.');

  Future<bool> installAndroidApk(String path) async =>
      throw UnsupportedError('Android APK installation is unavailable.');

  Future<void> installWindowsFile(String path) async =>
      throw UnsupportedError('Windows installation is unavailable.');
}
