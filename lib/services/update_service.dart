import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:hive_flutter/hive_flutter.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../widgets/update_dialog.dart';
import 'update_file_store_stub.dart'
    if (dart.library.io) 'update_file_store_io.dart'
    as file_store;

enum UpdateStatus {
  idle,
  checking,
  updateAvailable,
  upToDate,
  downloading,
  paused,
  verifying,
  readyToInstall,
  installing,
  completed,
  error,
  cancelled,
}

AppUpdateInfo? _lastUpdateInfo;

AppUpdateInfo? get lastUpdateInfo => _lastUpdateInfo;

class DownloadProgress {
  const DownloadProgress({
    required this.receivedBytes,
    required this.totalBytes,
    required this.bytesPerSecond,
    this.remaining,
  });

  final int receivedBytes;
  final int totalBytes;
  final double bytesPerSecond;
  final Duration? remaining;

  double get fraction =>
      totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0, 1) : 0;

  String get percentage => '${(fraction * 100).toStringAsFixed(0)}%';
  String get receivedSize => formatSize(receivedBytes);
  String get totalSize => totalBytes > 0 ? formatSize(totalBytes) : '—';
  String get speed => '${formatSize(bytesPerSecond.round())}/ث';
  String get remainingTime {
    final time = remaining;
    if (time == null) return '—';
    if (time.inHours > 0) {
      return '${time.inHours} س ${time.inMinutes.remainder(60)} د';
    }
    if (time.inMinutes > 0) {
      return '${time.inMinutes} د ${time.inSeconds.remainder(60)} ث';
    }
    return '${math.max(time.inSeconds, 0)} ث';
  }

  static String formatSize(int bytes) {
    if (bytes < 1024) return '$bytes بايت';
    final kilobytes = bytes / 1024;
    if (kilobytes < 1024) return '${kilobytes.toStringAsFixed(1)} ك.ب';
    return '${(kilobytes / 1024).toStringAsFixed(1)} م.ب';
  }
}

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.tagName,
    required this.version,
    required this.title,
    required this.releaseNotes,
    required this.releaseNotesList,
    required this.description,
    required this.htmlUrl,
    required this.downloadUrl,
    required this.assetApiUrl,
    required this.assetName,
    required this.fileSizeBytes,
    required this.publishedAt,
    required this.currentVersion,
    required this.versionCode,
    required this.currentVersionCode,
    required this.minimumSupportedVersion,
    required this.forceUpdate,
    required this.expectedSha256,
    required this.hasManifest,
    required this.hasUpdate,
    required this.isMandatory,
  });

  final String tagName;
  final String version;
  final String title;
  final String releaseNotes;
  final List<String> releaseNotesList;
  final String description;
  final Uri htmlUrl;
  final Uri downloadUrl;
  final Uri? assetApiUrl;
  final String assetName;
  final int? fileSizeBytes;
  final DateTime? publishedAt;
  final String currentVersion;
  final int? versionCode;
  final int? currentVersionCode;
  final String? minimumSupportedVersion;
  final bool forceUpdate;
  final String? expectedSha256;
  final bool hasManifest;
  final bool hasUpdate;
  final bool isMandatory;
}

class NoPublishedReleaseException implements Exception {
  const NoPublishedReleaseException();

  @override
  String toString() => 'لا توجد إصدارات منشورة متاحة حالياً.';
}

class UpdateService {
  UpdateService._();

  static final UpdateService instance = UpdateService._();
  static const autoCheckKey = 'app_auto_check_updates_v1';
  static const dismissedVersionKey = 'app_dismissed_update_version_v1';
  static const historyKey = 'app_update_release_history_v1';
  static const lastCheckedKey = 'app_update_last_checked_v1';
  static const cachedReleaseKey = 'app_update_cached_release_v1';

  static final ValueNotifier<bool> autoCheckEnabledNotifier = ValueNotifier(
    true,
  );
  static final ValueNotifier<DateTime?> lastCheckedAtNotifier = ValueNotifier(
    null,
  );

  final http.Client _client = http.Client();
  final ValueNotifier<UpdateStatus> statusNotifier = ValueNotifier(
    UpdateStatus.idle,
  );
  final ValueNotifier<DownloadProgress?> progressNotifier = ValueNotifier(null);
  final UpdateDownloader downloader = UpdateDownloader();
  SharedPreferences? _preferences;
  Box<dynamic>? _settingsBox;
  Future<AppUpdateInfo?>? _activeCheck;
  String? _downloadedFilePath;
  String? _downloadedVersion;
  String? _downloadedSha256;
  String? _lastErrorMessage;
  bool _checkInProgress = false;
  bool _downloadInProgress = false;

  bool get checkInProgress => _checkInProgress;
  bool get downloadInProgress => _downloadInProgress;
  String? get lastErrorMessage => _lastErrorMessage;

  String? downloadedFilePathFor(AppUpdateInfo info) {
    if (_downloadedFilePath == null ||
        _downloadedVersion != info.version ||
        _downloadedSha256 != info.expectedSha256?.toLowerCase()) {
      return null;
    }
    return _downloadedFilePath;
  }

  void clearTransientStatus() {
    if (_downloadInProgress || _checkInProgress) return;
    final status = statusNotifier.value;
    if (status == UpdateStatus.error ||
        status == UpdateStatus.cancelled ||
        status == UpdateStatus.completed) {
      _lastErrorMessage = null;
      statusNotifier.value = _lastUpdateInfo?.hasUpdate == true
          ? UpdateStatus.updateAvailable
          : UpdateStatus.idle;
    }
  }

  bool get _isBusyWithTransfer {
    final status = statusNotifier.value;
    return _downloadInProgress ||
        status == UpdateStatus.downloading ||
        status == UpdateStatus.verifying ||
        status == UpdateStatus.installing;
  }

  static Future<void> initialize() => instance.initializeInstance();

  Future<void> initializeInstance() async {
    if (_preferences != null && _settingsBox != null) return;
    await Hive.initFlutter();
    _settingsBox ??= await Hive.openBox<dynamic>('app_settings_box');
    _preferences ??= await SharedPreferences.getInstance();

    final storedValue = _preferences!.getBool(autoCheckKey);
    final hiveValue = _settingsBox!.get(autoCheckKey);
    final autoCheck = storedValue ?? (hiveValue is bool ? hiveValue : true);
    autoCheckEnabledNotifier.value = autoCheck;
    await _preferences!.setBool(autoCheckKey, autoCheck);
    await _settingsBox!.put(autoCheckKey, autoCheck);

    final checkedAt = DateTime.tryParse(
      _preferences!.getString(lastCheckedKey) ?? '',
    );
    lastCheckedAtNotifier.value = checkedAt;
  }

  Future<void> setAutoCheckEnabled(bool enabled) async {
    await initializeInstance();
    autoCheckEnabledNotifier.value = enabled;
    await _preferences!.setBool(autoCheckKey, enabled);
    await _settingsBox!.put(autoCheckKey, enabled);
  }

  Future<void> dismissUpdate(String version) async {
    await initializeInstance();
    await _preferences!.setString(dismissedVersionKey, version);
  }

  Future<List<Map<String, dynamic>>> getReleaseHistory() async {
    await initializeInstance();
    final items = _preferences!.getStringList(historyKey) ?? const [];
    return items
        .map((item) => jsonDecode(item))
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
  }

  Future<AppUpdateInfo?> checkForUpdate({bool bypassCache = false}) async {
    await initializeInstance();
    final current = _activeCheck;
    if (current != null) return current;
    _checkInProgress = true;
    if (!_isBusyWithTransfer) {
      statusNotifier.value = UpdateStatus.checking;
    }
    final task = _performCheck(bypassCache: bypassCache).whenComplete(() {
      _checkInProgress = false;
      _activeCheck = null;
    });
    _activeCheck = task;
    return task;
  }

  Future<AppUpdateInfo?> _performCheck({required bool bypassCache}) async {
    try {
      final payload = await _loadRelease(bypassCache: bypassCache);
      final info = await _buildUpdateInfo(payload);
      _lastUpdateInfo = info;
      _lastErrorMessage = null;
      final now = DateTime.now();
      lastCheckedAtNotifier.value = now;
      await _preferences!.setString(lastCheckedKey, now.toIso8601String());
      await _rememberRelease(payload.release);
      if (!_isBusyWithTransfer) {
        statusNotifier.value = info.hasUpdate
            ? UpdateStatus.updateAvailable
            : UpdateStatus.upToDate;
      }
      return info;
    } catch (error) {
      _lastErrorMessage = formatUpdateError(error);
      if (!_isBusyWithTransfer) {
        statusNotifier.value = UpdateStatus.error;
      }
      rethrow;
    }
  }

  Future<_ReleasePayload> _loadRelease({required bool bypassCache}) async {
    if (!bypassCache) {
      final cached = _readCache();
      if (cached != null) {
        if (_releaseSupportsCurrentPlatform(cached.release, cached.manifest)) {
          return cached;
        }
        await _preferences!.remove(cachedReleaseKey);
      }
    }

    final candidates = await _stableReleases();
    // Only query /releases/latest when the first page is full (100 releases)
    // or empty, saving an extra GitHub API call on every check.
    if (candidates.isEmpty || candidates.length >= 100) {
      final latestUri = Uri.parse(AppConfig.latestReleaseApiUrl);
      final latestResponse = await _get(latestUri);
      if (latestResponse.statusCode == 200) {
        final latestRelease = _asMap(
          jsonDecode(latestResponse.body),
          'GitHub release',
        );
        if (!_isDraftOrPrerelease(latestRelease)) {
          final tag = _optionalString(latestRelease['tag_name']);
          if (tag != null && _semverPattern.hasMatch(tag)) {
            candidates.removeWhere((release) => release['tag_name'] == tag);
            candidates.add(latestRelease);
          }
        }
      } else if (latestResponse.statusCode != 404 && candidates.isEmpty) {
        throw http.ClientException(
          'GitHub API returned HTTP ${latestResponse.statusCode}.',
          latestUri,
        );
      }
    }

    final orderedCandidates = orderStableReleases(candidates);
    if (orderedCandidates.isEmpty) {
      throw const NoPublishedReleaseException();
    }

    Object? lastError;
    for (final release in orderedCandidates) {
      try {
        final manifest = await _readReleaseManifest(release);
        if (!_releaseSupportsCurrentPlatform(release, manifest)) continue;
        final payload = _ReleasePayload(release: release, manifest: manifest);
        // Validate the payload before caching so broken releases are skipped.
        await _buildUpdateInfo(payload);
        await _writeCache(payload);
        return payload;
      } catch (error) {
        lastError = error;
      }
    }
    if (lastError != null) {
      throw lastError;
    }
    final platformName = switch (_currentPlatform()) {
      _UpdatePlatform.android => 'Android',
      _UpdatePlatform.windows => 'Windows',
      _UpdatePlatform.web => 'Web',
      _UpdatePlatform.other => 'هذا الجهاز',
    };
    throw FormatException(
      'لا يوجد إصدار مستقر منشور يحتوي ملف تنزيل مناسب لنظام $platformName.',
    );
  }

  Future<List<Map<String, dynamic>>> _stableReleases() async {
    final uri = Uri.parse(AppConfig.releasesApiUrl);
    final response = await _get(uri);
    if (response.statusCode != 200) {
      throw http.ClientException(
        'GitHub releases API returned HTTP ${response.statusCode}.',
        uri,
      );
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! List) {
      throw const FormatException('GitHub releases response is not a list.');
    }
    return decoded
        .whereType<Map>()
        .map(Map<String, dynamic>.from)
        .where(
          (release) =>
              !_isDraftOrPrerelease(release) &&
              _optionalString(release['tag_name']) != null &&
              _semverPattern.hasMatch(release['tag_name'].toString()),
        )
        .toList();
  }

  Future<Map<String, dynamic>?> _readReleaseManifest(
    Map<String, dynamic> release,
  ) async {
    final assets = _assets(release);
    Map<String, dynamic>? manifestAsset;
    for (final asset in assets) {
      if (asset['name']?.toString().toLowerCase() ==
          AppConfig.updateManifestName) {
        manifestAsset = asset;
        break;
      }
    }
    if (manifestAsset == null) return null;

    final manifestUri = _githubReleaseAssetUri(
      manifestAsset['browser_download_url'],
      'update.json URL',
    );
    final response = await _get(
      manifestUri,
      accept: 'application/json',
    );
    if (response.statusCode != 200) {
      throw FormatException(
        'تعذّر تحميل update.json (HTTP ${response.statusCode}).',
      );
    }
    if (response.bodyBytes.length > 1024 * 1024) {
      throw const FormatException('حجم update.json أكبر من الحد المسموح.');
    }
    return _asMap(jsonDecode(utf8.decode(response.bodyBytes)), 'update.json');
  }

  bool _releaseSupportsCurrentPlatform(
    Map<String, dynamic> release,
    Map<String, dynamic>? manifest,
  ) {
    final platform = _currentPlatform();
    final manifestKey = switch (platform) {
      _UpdatePlatform.android => 'apkUrl',
      _UpdatePlatform.windows => 'windowsUrl',
      _UpdatePlatform.web => null,
      _UpdatePlatform.other => null,
    };
    if (manifestKey != null && manifest?[manifestKey] != null) {
      try {
        _githubReleaseAssetUri(manifest![manifestKey], manifestKey);
        return true;
      } on FormatException {
        return false;
      }
    }
    // On Android, when update.json is present, require an explicit apkUrl so
    // we do not fall back to an undeclared APK (e.g. app-debug.apk) whose
    // versionCode/signing key will not match the manifest.
    if (platform == _UpdatePlatform.android && manifest != null) {
      return false;
    }
    if (platform == _UpdatePlatform.web && manifest != null) {
      for (final key in ['windowsUrl', 'apkUrl']) {
        if (manifest[key] != null) {
          try {
            _githubReleaseAssetUri(manifest[key], key);
            return true;
          } on FormatException {
            continue;
          }
        }
      }
    }
    return _selectAsset(_assets(release), platform) != null;
  }

  @visibleForTesting
  static List<Map<String, dynamic>> orderStableReleases(
    Iterable<Map<String, dynamic>> releases,
  ) {
    final ordered = releases
        .where(
          (release) =>
              !_isDraftOrPrerelease(release) &&
              _optionalString(release['tag_name']) != null &&
              _semverPattern.hasMatch(release['tag_name'].toString()),
        )
        .toList();
    ordered.sort((left, right) {
      final leftTag = left['tag_name'].toString();
      final rightTag = right['tag_name'].toString();
      if (isNewerVersion(leftTag, rightTag)) return -1;
      if (isNewerVersion(rightTag, leftTag)) return 1;
      return 0;
    });
    return ordered;
  }

  Future<http.Response> _get(
    Uri uri, {
    String accept = 'application/vnd.github+json',
  }) => _client
      .get(
        uri,
        headers: {
          'Accept': accept,
          'User-Agent': AppConfig.userAgent,
        },
      )
      .timeout(AppConfig.requestTimeout);

  Future<AppUpdateInfo> _buildUpdateInfo(_ReleasePayload payload) async {
    final release = payload.release;
    final tagName = _requiredString(release, 'tag_name', 'release tag');
    if (!_semverPattern.hasMatch(tagName)) {
      throw const FormatException('وسم الإصدار لا يطابق صيغة X.Y.Z.');
    }
    final releaseUri = _httpsUri(release['html_url'], 'release URL');
    final assets = _assets(release);
    final manifest = payload.manifest;
    final platform = _currentPlatform();

    String version = tagName;
    int? versionCode;
    String? minimumSupportedVersion;
    var forceUpdate = false;
    var title =
        _optionalString(manifest?['title']) ??
        _optionalString(release['name']) ??
        tagName;
    var description = _optionalString(manifest?['description']) ?? '';
    var notes = <String>[];
    Uri? manifestDownloadUrl;
    String? manifestHash;

    if (manifest != null) {
      version = _requiredString(manifest, 'version', 'version');
      if (!_semverPattern.hasMatch(version) ||
          cleanVersion(version) != cleanVersion(tagName)) {
        throw const FormatException(
          'نسخة update.json لا تطابق tag_name في GitHub Release.',
        );
      }
      minimumSupportedVersion = _requiredString(
        manifest,
        'minimumSupportedVersion',
        'minimumSupportedVersion',
      );
      if (!_semverPattern.hasMatch(minimumSupportedVersion)) {
        throw const FormatException(
          'minimumSupportedVersion لا يطابق صيغة X.Y.Z.',
        );
      }
      final rawCode = manifest['versionCode'];
      if (rawCode is! int || rawCode <= 0) {
        throw const FormatException(
          'versionCode يجب أن يكون رقماً صحيحاً موجباً.',
        );
      }
      versionCode = rawCode;
      if (manifest['forceUpdate'] is! bool) {
        throw const FormatException('forceUpdate يجب أن تكون قيمة منطقية.');
      }
      forceUpdate = manifest['forceUpdate'] as bool;
      final rawNotes = manifest['releaseNotes'];
      if (rawNotes != null) {
        if (rawNotes is! List || rawNotes.any((item) => item is! String)) {
          throw const FormatException('releaseNotes يجب أن تكون قائمة نصوص.');
        }
        notes = rawNotes.cast<String>();
      }
      for (final key in ['sha256', 'windowsSha256']) {
        final value = manifest[key];
        if (value != null &&
            (value is! String || !_sha256Pattern.hasMatch(value))) {
          throw FormatException('$key يجب أن تحتوي بصمة SHA-256 صالحة.');
        }
      }
      for (final key in ['apkUrl', 'windowsUrl']) {
        if (manifest[key] != null) {
          _githubReleaseAssetUri(manifest[key], key);
        }
      }
      final selectedAsset = _selectAsset(assets, platform);
      final selectedName =
          _optionalString(selectedAsset?['name'])?.toLowerCase() ?? '';
      final isWindowsAsset =
          platform == _UpdatePlatform.windows ||
          (platform == _UpdatePlatform.web &&
              ['.exe', '.zip', '.msi'].any(selectedName.endsWith));
      final isApkAsset =
          platform == _UpdatePlatform.android ||
          (platform == _UpdatePlatform.web && selectedName.endsWith('.apk'));
      final platformUrl = isWindowsAsset
          ? manifest['windowsUrl']
          : isApkAsset
          ? manifest['apkUrl']
          : null;
      if (platformUrl != null) {
        manifestDownloadUrl = _githubReleaseAssetUri(
          platformUrl,
          isWindowsAsset ? 'windowsUrl' : 'apkUrl',
        );
      }
      manifestHash = isWindowsAsset
          ? _optionalString(manifest['windowsSha256'])
          : isApkAsset
          ? _optionalString(manifest['sha256'])
          : null;
      title = _optionalString(manifest['title']) ?? title;
      description = _optionalString(manifest['description']) ?? description;
    }

    final selectedAsset = _selectAsset(assets, platform);
    final explicitManifestUrl = manifestDownloadUrl;
    final downloadUri =
        explicitManifestUrl ??
        (platform == _UpdatePlatform.web
            ? _uriFromAsset(selectedAsset)
            : _uriFromAsset(selectedAsset));
    if (downloadUri == null) {
      throw const FormatException('لا يوجد ملف تنزيل صالح لهذا الإصدار.');
    }

    final matchedAsset = assets.where((asset) {
      try {
        return _uriFromAsset(asset) == downloadUri;
      } on FormatException {
        return false;
      }
    }).firstOrNull;
    final assetApiUrl = matchedAsset == null
        ? null
        : _apiAssetUri(matchedAsset['url']);
    final expectedSha256 =
        manifestHash ??
        _assetDigest(matchedAsset) ??
        _hashFromReleaseBody(_optionalString(release['body']) ?? '');
    final packageInfo = await PackageInfo.fromPlatform();
    final currentVersion = packageInfo.version;
    final parsedVersionCode = int.tryParse(packageInfo.buildNumber);
    if (platform == _UpdatePlatform.android && parsedVersionCode == null) {
      throw const FormatException(
        'تعذّر تحديد رقم بناء التطبيق الحالي على Android.',
      );
    }
    final currentVersionCode = parsedVersionCode ?? 0;
    final newerVersion = isNewerVersion(version, currentVersion);
    final hasUpdate = manifest != null && platform == _UpdatePlatform.android
        ? newerVersion && versionCode! > currentVersionCode
        : newerVersion;
    if (hasUpdate &&
        platform == _UpdatePlatform.android &&
        versionCode == null) {
      throw const FormatException(
        'لا يمكن تثبيت تحديث Android لأن versionCode غير موجود.',
      );
    }
    final mandatory =
        forceUpdate ||
        (minimumSupportedVersion != null &&
            isNewerVersion(minimumSupportedVersion, currentVersion));
    if (hasUpdate &&
        (expectedSha256 == null || !_sha256Pattern.hasMatch(expectedSha256))) {
      throw const FormatException(
        'لا يمكن عرض التحديث أو تثبيته لعدم توفر بصمة SHA-256 صالحة.',
      );
    }

    final releaseBody = _optionalString(release['body']) ?? '';
    if (notes.isEmpty) {
      notes = releaseBody
          .split('\n')
          .map((line) => line.replaceFirst(RegExp(r'^\s*[-*•]\s*'), '').trim())
          .where((line) => line.isNotEmpty)
          .toList();
    }
    return AppUpdateInfo(
      tagName: tagName,
      version: version,
      title: title,
      releaseNotes: releaseBody,
      releaseNotesList: List.unmodifiable(notes),
      description: description,
      htmlUrl: releaseUri,
      downloadUrl: downloadUri,
      assetApiUrl: assetApiUrl,
      assetName: matchedAsset == null
          ? downloadUri.pathSegments.last
          : _requiredString(matchedAsset, 'name', 'asset name'),
      fileSizeBytes: _optionalInt(matchedAsset?['size']),
      publishedAt: DateTime.tryParse(
        _optionalString(release['published_at']) ?? '',
      ),
      currentVersion: currentVersion,
      versionCode: versionCode,
      currentVersionCode: parsedVersionCode,
      minimumSupportedVersion: minimumSupportedVersion,
      forceUpdate: forceUpdate,
      expectedSha256: expectedSha256?.toLowerCase(),
      hasManifest: manifest != null,
      hasUpdate: hasUpdate,
      isMandatory: mandatory,
    );
  }

  static final _semverPattern = RegExp(
    r'^v?\d+\.\d+\.\d+$',
    caseSensitive: false,
  );
  static final _sha256Pattern = RegExp(r'^[a-fA-F0-9]{64}$');
  static final _bodyHashPattern = RegExp(
    r'sha256[:\s=]+([a-fA-F0-9]{64})',
    caseSensitive: false,
  );

  static String cleanVersion(String version) => version
      .trim()
      .replaceFirst(RegExp(r'^[vV]'), '')
      .replaceFirst(RegExp(r'\+.*$'), '');

  static bool isNewerVersion(String candidate, String current) {
    final candidateParts = _versionParts(candidate);
    final currentParts = _versionParts(current);
    for (var i = 0; i < 3; i++) {
      if (candidateParts.$1[i] != currentParts.$1[i]) {
        return candidateParts.$1[i] > currentParts.$1[i];
      }
    }
    return candidateParts.$2 > currentParts.$2;
  }

  static (List<int>, int) _versionParts(String value) {
    final buildParts = value
        .trim()
        .replaceFirst(RegExp(r'^[vV]'), '')
        .split('+');
    final base = buildParts.first;
    final rawParts = base.split('.');
    if (rawParts.length < 2 ||
        rawParts.length > 4 ||
        rawParts.any((part) => int.tryParse(part) == null)) {
      throw FormatException('Invalid version: $value');
    }
    final parsed = rawParts.map(int.parse).toList();
    while (parsed.length < 3) {
      parsed.add(0);
    }
    final build = buildParts.length > 1 ? int.tryParse(buildParts[1]) ?? 0 : 0;
    return (parsed.take(3).toList(), build);
  }

  Future<void> _rememberRelease(Map<String, dynamic> release) async {
    final history = await getReleaseHistory();
    final tag = _optionalString(release['tag_name']) ?? '';
    final entry = <String, dynamic>{
      'tagName': tag,
      'title': _optionalString(release['name']) ?? tag,
      'publishedAt': _optionalString(release['published_at']),
      'htmlUrl': _optionalString(release['html_url']),
    };
    final next = [
      entry,
      ...history.where((item) => item['tagName'] != tag),
    ].take(10).map(jsonEncode).toList();
    await _preferences!.setStringList(historyKey, next);
  }

  Future<String> downloadUpdate(AppUpdateInfo info) async {
    if (_downloadInProgress) {
      throw StateError('An update download is already in progress.');
    }
    _downloadInProgress = true;
    progressNotifier.value = null;
    try {
      if (kIsWeb) {
        final opened = await launchUrl(
          info.downloadUrl,
          mode: LaunchMode.externalApplication,
        );
        if (!opened) throw StateError('تعذّر فتح رابط تنزيل التحديث.');
        statusNotifier.value = UpdateStatus.completed;
        return '';
      }
      final path = await downloader.download(
        info,
        onProgress: (progress) => progressNotifier.value = progress,
        onStatus: (status) => statusNotifier.value = status,
      );
      _downloadedFilePath = path;
      _downloadedVersion = info.version;
      _downloadedSha256 = info.expectedSha256?.toLowerCase();
      _lastErrorMessage = null;
      statusNotifier.value = UpdateStatus.readyToInstall;
      return path;
    } on DioException catch (error) {
      if (CancelToken.isCancel(error)) {
        _lastErrorMessage = null;
        statusNotifier.value = UpdateStatus.cancelled;
        throw const DownloadCancelledException();
      }
      _lastErrorMessage = formatUpdateError(error);
      statusNotifier.value = UpdateStatus.error;
      rethrow;
    } catch (error) {
      if (statusNotifier.value != UpdateStatus.cancelled) {
        _lastErrorMessage = formatUpdateError(error);
        statusNotifier.value = UpdateStatus.error;
      }
      rethrow;
    } finally {
      _downloadInProgress = false;
    }
  }

  Future<void> cancelDownload() => downloader.cancel();

  Future<InstallResult> installUpdate(
    AppUpdateInfo info,
    String filePath,
  ) async {
    try {
      if (kIsWeb) {
        final opened = await launchUrl(
          info.downloadUrl,
          mode: LaunchMode.externalApplication,
        );
        if (!opened) throw StateError('تعذّر فتح رابط التحديث.');
        statusNotifier.value = UpdateStatus.completed;
        return InstallResult.started;
      }
      statusNotifier.value = UpdateStatus.verifying;
      await downloader.verifyFile(info, filePath);
      statusNotifier.value = UpdateStatus.installing;
      if (_currentPlatform() == _UpdatePlatform.android) {
        await downloader.validateAndroidApk(filePath, info.versionCode);
        if (!await downloader.canRequestAndroidInstall()) {
          statusNotifier.value = UpdateStatus.readyToInstall;
          return InstallResult.permissionRequired;
        }
        await downloader.installAndroidApk(filePath);
      } else if (_currentPlatform() == _UpdatePlatform.windows) {
        await downloader.installWindowsFile(filePath);
      } else {
        throw UnsupportedError('Updates are not supported on this platform.');
      }
      _lastErrorMessage = null;
      statusNotifier.value = UpdateStatus.completed;
      return InstallResult.started;
    } catch (error) {
      _lastErrorMessage = formatUpdateError(error);
      statusNotifier.value = UpdateStatus.error;
      rethrow;
    }
  }

  Future<void> openInstallPermissionSettings() =>
      downloader.openAndroidInstallSettings();

  _ReleasePayload? _readCache() {
    final raw = _preferences!.getString(cachedReleaseKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = Map<String, dynamic>.from(decoded);
      if (map['selectionVersion'] != 3) return null;
      if (map['repository'] != AppConfig.repositorySlug) return null;
      final cachedAt = DateTime.tryParse(map['cachedAt']?.toString() ?? '');
      final release = map['release'];
      final manifest = map['manifest'];
      final age = cachedAt == null ? null : DateTime.now().difference(cachedAt);
      if (age == null ||
          age.isNegative ||
          age > AppConfig.cacheDuration ||
          release is! Map ||
          (manifest != null && manifest is! Map)) {
        return null;
      }
      return _ReleasePayload(
        release: Map<String, dynamic>.from(release),
        manifest: manifest == null ? null : Map<String, dynamic>.from(manifest),
      );
    } on FormatException {
      return null;
    }
  }

  Future<void> _writeCache(_ReleasePayload payload) => _preferences!.setString(
    cachedReleaseKey,
    jsonEncode({
      'cachedAt': DateTime.now().toIso8601String(),
      'selectionVersion': 3,
      'repository': AppConfig.repositorySlug,
      'release': payload.release,
      'manifest': payload.manifest,
    }),
  );

  static List<Map<String, dynamic>> _assets(Map<String, dynamic> release) {
    final rawAssets = release['assets'];
    if (rawAssets is! List) return [];
    return rawAssets.whereType<Map>().map(Map<String, dynamic>.from).toList();
  }

  static bool _isDraftOrPrerelease(Map<String, dynamic> release) =>
      release['draft'] == true || release['prerelease'] == true;

  static _UpdatePlatform _currentPlatform() {
    if (kIsWeb) return _UpdatePlatform.web;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => _UpdatePlatform.android,
      TargetPlatform.windows => _UpdatePlatform.windows,
      _ => _UpdatePlatform.other,
    };
  }

  static Map<String, dynamic> _asMap(Object? value, String label) {
    if (value is! Map) throw FormatException('$label must be a JSON object.');
    return Map<String, dynamic>.from(value);
  }

  static String _requiredString(
    Map<String, dynamic> map,
    String key,
    String label,
  ) {
    final value = map[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('$label is missing or invalid.');
    }
    return value.trim();
  }

  static String? _optionalString(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  static int? _optionalInt(Object? value) => value is int ? value : null;

  static Uri _httpsUri(Object? value, String label) {
    final uri = value is String ? Uri.tryParse(value) : null;
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      throw FormatException('$label must be an HTTPS URL.');
    }
    return uri;
  }

  static Uri _githubReleaseAssetUri(Object? value, String label) {
    final uri = _httpsUri(value, label);
    final expectedPrefix = AppConfig.releaseDownloadPrefix;
    if (uri.host != 'github.com' ||
        !uri.path.startsWith(expectedPrefix) ||
        uri.pathSegments.length < 5) {
      throw FormatException('$label must be a release download on github.com.');
    }
    return uri;
  }

  static Uri? _uriFromAsset(Map<String, dynamic>? asset) {
    if (asset == null) return null;
    return _githubReleaseAssetUri(asset['browser_download_url'], 'asset URL');
  }

  static Uri? _apiAssetUri(Object? value) {
    if (value == null) return null;
    final uri = _httpsUri(value, 'asset API URL');
    if (uri.host != 'api.github.com' ||
        !uri.path.startsWith(AppConfig.releaseAssetApiPrefix)) {
      throw const FormatException(
        'asset API URL is not a trusted GitHub asset.',
      );
    }
    return uri;
  }

  static Map<String, dynamic>? _selectAsset(
    List<Map<String, dynamic>> assets,
    _UpdatePlatform platform,
  ) {
    final files = assets
        .where(
          (asset) =>
              _optionalString(asset['browser_download_url']) != null &&
              _optionalString(asset['name'])?.toLowerCase() !=
                  AppConfig.updateManifestName,
        )
        .toList();
    bool extension(Map<String, dynamic> asset, String value) =>
        (_optionalString(asset['name']) ?? '').toLowerCase().endsWith(value);
    if (platform == _UpdatePlatform.android) {
      return files.where((asset) => extension(asset, '.apk')).firstOrNull;
    }
    if (platform == _UpdatePlatform.windows) {
      for (final ext in ['.exe', '.zip', '.msi']) {
        final match = files.where((asset) => extension(asset, ext)).firstOrNull;
        if (match != null) return match;
      }
      return null;
    }
    return files.firstOrNull;
  }

  static String? _assetDigest(Map<String, dynamic>? asset) {
    final digest = _optionalString(asset?['digest']);
    if (digest == null || !digest.startsWith('sha256:')) return null;
    final hash = digest.substring('sha256:'.length);
    return _sha256Pattern.hasMatch(hash) ? hash : null;
  }

  static String? _hashFromReleaseBody(String body) =>
      _bodyHashPattern.firstMatch(body)?.group(1);
}

/// Converts technical update exceptions into clean, user-friendly Arabic text.
String formatUpdateError(Object error) {
  if (error is NoPublishedReleaseException) return error.toString();
  if (error is DownloadCancelledException) return error.toString();
  if (error is FormatException) return error.message;
  if (error is TimeoutException) {
    return 'انتهت مهلة الاتصال. تحقق من الإنترنت وحاول مرة أخرى.';
  }
  if (error is http.ClientException) {
    return 'تعذّر الاتصال بخادم التحديثات. حاول مرة أخرى لاحقاً.';
  }
  if (error is DioException) {
    if (CancelToken.isCancel(error)) {
      return 'تم إلغاء التنزيل مع الاحتفاظ بالملف الجزئي.';
    }
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout =>
        'انتهت مهلة تنزيل التحديث. تحقق من الإنترنت وحاول مرة أخرى.',
      DioExceptionType.connectionError =>
        'تعذّر الاتصال بالإنترنت أثناء تنزيل التحديث.',
      _ => 'تعذّر تنزيل ملف التحديث. حاول مرة أخرى.',
    };
  }
  final raw = error.toString();
  return raw.replaceFirst(RegExp(r'^[A-Za-z0-9_]+Exception:\s*'), '').trim();
}

Future<void> checkUpdate(BuildContext context, {bool manual = false}) async {
  final service = UpdateService.instance;
  try {
    final info = await service.checkForUpdate(bypassCache: manual);
    if (!context.mounted) return;
    if (info == null) {
      if (manual) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر العثور على إصدار منشور.')),
        );
      }
      return;
    }
    final dismissed = service._preferences?.getString(
      UpdateService.dismissedVersionKey,
    );
    if (!info.hasUpdate ||
        (!manual && !info.isMandatory && dismissed == info.version)) {
      if (manual && !info.hasUpdate) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('التطبيق محدّث إلى آخر إصدار.')),
        );
      }
      return;
    }
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => UpdateDialog(info: info, service: service),
    );
  } on NoPublishedReleaseException catch (error) {
    if (context.mounted && manual) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  } catch (error) {
    if (context.mounted && manual) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(formatUpdateError(error))));
    }
  }
}

enum _UpdatePlatform { android, windows, other, web }

class _ReleasePayload {
  const _ReleasePayload({required this.release, required this.manifest});

  final Map<String, dynamic> release;
  final Map<String, dynamic>? manifest;
}

enum InstallResult { started, permissionRequired }

class DownloadCancelledException implements Exception {
  const DownloadCancelledException();

  @override
  String toString() => 'تم إلغاء التنزيل مع الاحتفاظ بالملف الجزئي.';
}

class UpdateDownloader {
  final file_store.UpdateFileStore _store = file_store.UpdateFileStore();
  CancelToken? _activeToken;

  Future<String> download(
    AppUpdateInfo info, {
    required ValueChanged<DownloadProgress> onProgress,
    required ValueChanged<UpdateStatus> onStatus,
  }) async {
    if (_activeToken != null) {
      throw StateError('An update download is already in progress.');
    }
    final expectedSha256 = info.expectedSha256;
    if (expectedSha256 == null || expectedSha256.isEmpty) {
      throw const FormatException(
        'لا يمكن تنزيل التحديث لعدم توفر بصمة SHA-256 صالحة.',
      );
    }
    final token = CancelToken();
    _activeToken = token;
    onStatus(UpdateStatus.downloading);
    try {
      return await _store.download(
        url: info.downloadUrl,
        fileName: info.assetName,
        expectedSize: info.fileSizeBytes,
        expectedSha256: expectedSha256,
        verifyApk: !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
        cancelToken: token,
        onProgress: (received, total, bytesPerSecond) {
          final remaining = total > received && bytesPerSecond > 0
              ? Duration(seconds: ((total - received) / bytesPerSecond).ceil())
              : null;
          onProgress(
            DownloadProgress(
              receivedBytes: received,
              totalBytes: total,
              bytesPerSecond: bytesPerSecond,
              remaining: remaining,
            ),
          );
        },
        onVerifying: () => onStatus(UpdateStatus.verifying),
      );
    } finally {
      _activeToken = null;
    }
  }

  Future<void> cancel() async {
    final token = _activeToken;
    if (token != null) await _store.cancel(token);
  }

  Future<void> verifyFile(AppUpdateInfo info, String path) => _store.verifyFile(
    path: path,
    expectedSize: info.fileSizeBytes,
    expectedSha256: info.expectedSha256!,
    verifyApk: !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
  );

  Future<void> validateAndroidApk(String path, int? versionCode) =>
      _store.validateAndroidApk(path, versionCode);

  Future<bool> canRequestAndroidInstall() => _store.canRequestAndroidInstall();

  Future<void> openAndroidInstallSettings() =>
      _store.openAndroidInstallSettings();

  Future<bool> installAndroidApk(String path) => _store.installAndroidApk(path);

  Future<void> installWindowsFile(String path) =>
      _store.installWindowsFile(path);
}
