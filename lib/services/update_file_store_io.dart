import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../config/app_config.dart';

typedef FileProgressCallback =
    void Function(int receivedBytes, int totalBytes, double bytesPerSecond);

class UpdateFileStore {
  static const _androidChannel = MethodChannel(AppConfig.updateMethodChannel);
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: AppConfig.downloadConnectTimeout,
      receiveTimeout: AppConfig.downloadReceiveTimeout,
    ),
  );

  Future<void> verifyFile({
    required String path,
    required int? expectedSize,
    required String expectedSha256,
    required bool verifyApk,
  }) async {
    final file = File(path);
    final temp = await getTemporaryDirectory();
    final updatesDirectory = Directory(
      '${temp.path}${Platform.pathSeparator}updates',
    );
    if (await FileSystemEntity.isLink(updatesDirectory.path)) {
      throw const FileSystemException(
        'The application update directory must not be a symbolic link.',
      );
    }
    final updatesRoot = await updatesDirectory.resolveSymbolicLinks();
    final resolvedFile = await file.resolveSymbolicLinks();
    final allowedPrefix = '$updatesRoot${Platform.pathSeparator}';
    final canonicalPath = Platform.isWindows
        ? resolvedFile.toLowerCase()
        : resolvedFile;
    final canonicalPrefix = Platform.isWindows
        ? allowedPrefix.toLowerCase()
        : allowedPrefix;
    if (!canonicalPath.startsWith(canonicalPrefix)) {
      throw const FileSystemException(
        'The update file is outside the application update directory.',
      );
    }
    if (!await _isValid(
      file,
      expectedSize: expectedSize,
      expectedSha256: expectedSha256,
      verifyApk: verifyApk,
    )) {
      await _deleteIfExists(file);
      throw const FormatException(
        'The update file changed after download or failed integrity verification.',
      );
    }
  }

  Future<String> download({
    required Uri url,
    required String fileName,
    required int? expectedSize,
    required String expectedSha256,
    required bool verifyApk,
    required CancelToken cancelToken,
    required FileProgressCallback onProgress,
    required void Function() onVerifying,
  }) async {
    final temp = await getTemporaryDirectory();
    final directory = Directory('${temp.path}${Platform.pathSeparator}updates');
    await directory.create(recursive: true);
    final safeName = fileName.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_');
    if (safeName.isEmpty || safeName == '.' || safeName == '..') {
      throw const FormatException('The update filename is invalid.');
    }
    final finalFile = File(
      '${directory.path}${Platform.pathSeparator}$safeName',
    );
    final shaPrefix = expectedSha256.toLowerCase().substring(
      0,
      expectedSha256.length >= 12 ? 12 : expectedSha256.length,
    );
    final partFile = File('${finalFile.path}.$shaPrefix.part');

    for (final candidate in [finalFile, partFile]) {
      if (await candidate.exists() &&
          await _isValid(
            candidate,
            expectedSize: expectedSize,
            expectedSha256: expectedSha256,
            verifyApk: verifyApk,
          )) {
        if (candidate.path == partFile.path) {
          await _deleteIfExists(finalFile);
          await partFile.rename(finalFile.path);
        }
        return finalFile.path;
      }
    }
    if (await finalFile.exists()) await finalFile.delete();

    var resumedBytes = await partFile.exists() ? await partFile.length() : 0;
    var restartedWithoutRange = false;
    while (true) {
      final stopwatch = Stopwatch()..start();
      final response = await _dio.get<ResponseBody>(
        url.toString(),
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          headers: {
            if (resumedBytes > 0) 'Range': 'bytes=$resumedBytes-',
            'User-Agent': AppConfig.userAgent,
          },
          validateStatus: (status) => status != null && status < 500,
        ),
      );
      final status = response.statusCode ?? 0;
      if (status == 416 && resumedBytes > 0) {
        await _closeResponse(response);
        await _deleteIfExists(partFile);
        resumedBytes = 0;
        if (restartedWithoutRange) {
          throw const HttpException(
            'The server rejected a fresh update download.',
          );
        }
        restartedWithoutRange = true;
        continue;
      }
      if (resumedBytes > 0 && status == 200) {
        await _closeResponse(response);
        await _deleteIfExists(partFile);
        resumedBytes = 0;
        if (restartedWithoutRange) {
          throw const HttpException(
            'The server ignored the update range request.',
          );
        }
        restartedWithoutRange = true;
        continue;
      }
      if (status != 200 && status != 206) {
        await _closeResponse(response);
        throw HttpException('Update download failed with HTTP $status.');
      }
      if (resumedBytes > 0 && status != 206) {
        throw const HttpException(
          'The server returned an invalid range response.',
        );
      }

      final body = response.data;
      if (body == null) {
        throw const HttpException('The update response was empty.');
      }
      final contentRange = response.headers.value('content-range');
      final contentLength = int.tryParse(
        response.headers.value('content-length') ?? '',
      );
      final rangeTotal = contentRange == null
          ? null
          : int.tryParse(contentRange.split('/').last);
      final totalBytes =
          rangeTotal ??
          (contentLength == null
              ? (expectedSize ?? 0)
              : contentLength + resumedBytes);
      var receivedBytes = resumedBytes;
      var previousBytes = resumedBytes;
      if (totalBytes > 0) {
        onProgress(receivedBytes, totalBytes, 0);
      }
      IOSink? sink;
      try {
        sink = partFile.openWrite(
          mode: resumedBytes > 0 ? FileMode.append : FileMode.write,
        );
        await for (final chunk in body.stream) {
          if (cancelToken.isCancelled) {
            throw DioException(
              requestOptions: response.requestOptions,
              type: DioExceptionType.cancel,
              message: 'cancelled',
            );
          }
          sink.add(chunk);
          receivedBytes += chunk.length;
          final sessionBytes = receivedBytes - resumedBytes;
          final elapsed = stopwatch.elapsedMicroseconds / 1000000;
          final speed = elapsed > 0 ? sessionBytes / elapsed : 0.0;
          if (previousBytes == resumedBytes ||
              receivedBytes - previousBytes >= 64 * 1024 ||
              (totalBytes > 0 && receivedBytes >= totalBytes)) {
            onProgress(receivedBytes, totalBytes, speed);
            previousBytes = receivedBytes;
          }
        }
        await sink.flush();
      } finally {
        await sink?.close();
      }
      final finalSessionBytes = receivedBytes - resumedBytes;
      onProgress(
        receivedBytes,
        totalBytes,
        finalSessionBytes /
            (stopwatch.elapsedMicroseconds / 1000000).clamp(
              0.001,
              double.infinity,
            ),
      );
      onVerifying();
      if (expectedSize != null && await partFile.length() != expectedSize) {
        await _deleteIfExists(partFile);
        throw const FormatException(
          'The downloaded file size does not match the release.',
        );
      }
      if (!await _isValid(
        partFile,
        expectedSize: expectedSize,
        expectedSha256: expectedSha256,
        verifyApk: verifyApk,
      )) {
        await _deleteIfExists(partFile);
        throw const FormatException(
          'The update SHA-256 or APK signature is invalid.',
        );
      }
      await partFile.rename(finalFile.path);
      return finalFile.path;
    }
  }

  Future<bool> _isValid(
    File file, {
    required int? expectedSize,
    required String expectedSha256,
    required bool verifyApk,
  }) async {
    if (!await file.exists()) return false;
    if (expectedSize != null && await file.length() != expectedSize) {
      return false;
    }
    if (verifyApk && !await _hasApkMagic(file)) return false;
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString().toLowerCase() == expectedSha256.toLowerCase();
  }

  Future<bool> _hasApkMagic(File file) async {
    final handle = await file.open();
    try {
      final bytes = await handle.read(4);
      return bytes.length == 4 &&
          bytes[0] == 0x50 &&
          bytes[1] == 0x4b &&
          bytes[2] == 0x03 &&
          bytes[3] == 0x04;
    } finally {
      await handle.close();
    }
  }

  Future<void> _deleteIfExists(File file) async {
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<void> _closeResponse(Response<ResponseBody> response) async {
    final stream = response.data?.stream;
    if (stream == null) return;
    final subscription = stream.listen((_) {});
    await subscription.cancel();
  }

  Future<void> cancel(CancelToken token) async {
    if (!token.isCancelled) token.cancel('cancelled');
  }

  Future<void> validateAndroidApk(String path, int? versionCode) async {
    if (versionCode == null) {
      throw const FormatException('Missing Android update versionCode.');
    }
    await _androidChannel.invokeMethod<void>('validateApk', {
      'path': path,
      'versionCode': versionCode,
    });
  }

  Future<bool> canRequestAndroidInstall() async =>
      await _androidChannel.invokeMethod<bool>('canRequestInstallPackages') ??
      false;

  Future<void> openAndroidInstallSettings() =>
      _androidChannel.invokeMethod<void>('openInstallPermissionSettings');

  Future<bool> installAndroidApk(String path) async {
    final result = await OpenFilex.open(
      path,
      type: 'application/vnd.android.package-archive',
    );
    if (result.type != ResultType.done) {
      throw FileSystemException(result.message, path);
    }
    return true;
  }

  Future<void> installWindowsFile(String path) async {
    final extension = path.toLowerCase();
    if (extension.endsWith('.exe')) {
      await Process.start(path, [], mode: ProcessStartMode.detached);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      exit(0);
    }
    final result = await OpenFilex.open(path);
    if (result.type != ResultType.done) {
      throw FileSystemException(result.message, path);
    }
  }
}
