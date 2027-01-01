import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import 'update_service.dart';

enum AppNotificationType {
  info,
  update,
  warning,
  announcement;

  static AppNotificationType fromString(String? value) {
    return switch (value?.trim().toLowerCase()) {
      'update' => AppNotificationType.update,
      'warning' || 'alert' => AppNotificationType.warning,
      'announcement' || 'news' => AppNotificationType.announcement,
      _ => AppNotificationType.info,
    };
  }
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    this.url,
    this.createdAt,
    this.minVersion,
    this.maxVersion,
  });

  final String id;
  final String title;
  final String body;
  final AppNotificationType type;
  final Uri? url;
  final DateTime? createdAt;
  final String? minVersion;
  final String? maxVersion;

  bool matchesVersion(String currentVersion) {
    try {
      final min = minVersion;
      if (min != null && UpdateService.isNewerVersion(min, currentVersion)) {
        return false;
      }
      final max = maxVersion;
      if (max != null && UpdateService.isNewerVersion(currentVersion, max)) {
        return false;
      }
    } on FormatException {
      return true;
    }
    return true;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'type': type.name,
    if (url != null) 'url': url.toString(),
    if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
    if (minVersion != null) 'minVersion': minVersion,
    if (maxVersion != null) 'maxVersion': maxVersion,
  };

  static AppNotification? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final id = _cleanString(map['id']);
    final title = _cleanString(map['title']);
    final body = _cleanString(map['body']);
    if (id == null || title == null || body == null) return null;

    Uri? parsedUrl;
    final rawUrl = _cleanString(map['url']);
    if (rawUrl != null) {
      final candidate = Uri.tryParse(rawUrl);
      if (candidate != null &&
          candidate.scheme == 'https' &&
          candidate.host.isNotEmpty &&
          candidate.userInfo.isEmpty) {
        parsedUrl = candidate;
      }
    }

    final createdAt = DateTime.tryParse(_cleanString(map['createdAt']) ?? '');
    return AppNotification(
      id: id,
      title: title,
      body: body,
      type: AppNotificationType.fromString(_cleanString(map['type'])),
      url: parsedUrl,
      createdAt: createdAt,
      minVersion: _cleanString(map['minVersion']),
      maxVersion: _cleanString(map['maxVersion']),
    );
  }

  static String? _cleanString(Object? value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();
  static const _channel = MethodChannel(AppConfig.notificationsMethodChannel);

  static const enabledKey = 'github_notifications_enabled_v1';
  static const backgroundEnabledKey = 'github_notifications_bg_enabled_v1';
  static const showOnHomeScreenKey = 'github_notifications_home_screen_v1';
  static const readIdsKey = 'github_notifications_read_ids_v1';
  static const shownIdsKey = 'github_notifications_shown_ids_v1';
  static const deletedIdsKey = 'github_notifications_deleted_ids_v1';
  static const cachedItemsKey = 'github_notifications_cache_v1';
  static const cachedRepoKey = 'github_notifications_repo_v1';
  static const lastCheckedKey = 'github_notifications_last_checked_v1';

  final http.Client _client = http.Client();
  final ValueNotifier<List<AppNotification>> notificationsNotifier =
      ValueNotifier(const []);
  final ValueNotifier<Set<String>> readIdsNotifier = ValueNotifier(const {});
  final ValueNotifier<int> unreadCountNotifier = ValueNotifier(0);
  final ValueNotifier<bool> enabledNotifier = ValueNotifier(true);
  final ValueNotifier<bool> backgroundEnabledNotifier = ValueNotifier(true);
  final ValueNotifier<bool> showOnHomeScreenNotifier = ValueNotifier(true);
  final ValueNotifier<bool> systemPermissionGrantedNotifier =
      ValueNotifier(true);
  final ValueNotifier<bool> backgroundScheduledNotifier = ValueNotifier(false);
  final ValueNotifier<DateTime?> lastCheckedAtNotifier = ValueNotifier(null);

  SharedPreferences? _preferences;
  Set<String> _shownIds = {};
  Set<String> _deletedIds = {};
  Future<List<AppNotification>>? _activeFetch;

  bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<void> initialize() => instance.initializeInstance();

  Future<void> initializeInstance() async {
    if (_preferences != null) return;
    _preferences = await SharedPreferences.getInstance();
    enabledNotifier.value = _preferences!.getBool(enabledKey) ?? true;
    backgroundEnabledNotifier.value =
        _preferences!.getBool(backgroundEnabledKey) ?? true;
    showOnHomeScreenNotifier.value =
        _preferences!.getBool(showOnHomeScreenKey) ?? true;
    readIdsNotifier.value =
        (_preferences!.getStringList(readIdsKey) ?? const []).toSet();
    _shownIds = (_preferences!.getStringList(shownIdsKey) ?? const []).toSet();
    _deletedIds =
        (_preferences!.getStringList(deletedIdsKey) ?? const []).toSet();
    lastCheckedAtNotifier.value = DateTime.tryParse(
      _preferences!.getString(lastCheckedKey) ?? '',
    );

    final cachedRepo = _preferences!.getString(cachedRepoKey);
    final cachedRaw = _preferences!.getString(cachedItemsKey);
    if (cachedRaw != null && cachedRepo == AppConfig.repositorySlug) {
      try {
        final decoded = jsonDecode(cachedRaw);
        final items = parseNotifications(decoded)
            .where((item) => !_deletedIds.contains(item.id))
            .toList(growable: false);
        notificationsNotifier.value = items;
        _updateUnreadCount();
      } on FormatException {
        await _preferences!.remove(cachedItemsKey);
      }
    } else if (cachedRepo != null && cachedRepo != AppConfig.repositorySlug) {
      _deletedIds = {};
      await _preferences!.remove(deletedIdsKey);
      await _preferences!.remove(cachedItemsKey);
      await _preferences!.remove(cachedRepoKey);
    }

    if (isAndroid) {
      await pullBackgroundShownIds();
      await syncBackgroundConfig();
      await refreshSystemStatus();
    }
  }

  Future<void> setEnabled(bool enabled) async {
    await initializeInstance();
    if (enabled && isAndroid) {
      await requestPermission();
    }
    enabledNotifier.value = enabled;
    await _preferences!.setBool(enabledKey, enabled);
    if (isAndroid) {
      await syncBackgroundConfig();
      await refreshSystemStatus();
    }
  }

  Future<void> setBackgroundEnabled(bool enabled) async {
    await initializeInstance();
    if (enabled) {
      if (isAndroid) {
        await requestPermission();
      }
      if (!enabledNotifier.value) {
        enabledNotifier.value = true;
        await _preferences!.setBool(enabledKey, true);
      }
    }
    backgroundEnabledNotifier.value = enabled;
    await _preferences!.setBool(backgroundEnabledKey, enabled);
    if (isAndroid) {
      await syncBackgroundConfig();
      await refreshSystemStatus();
    }
  }

  Future<void> setShowOnHomeScreen(bool enabled) async {
    await initializeInstance();
    if (enabled && isAndroid) {
      await requestPermission();
    }
    showOnHomeScreenNotifier.value = enabled;
    await _preferences!.setBool(showOnHomeScreenKey, enabled);
    if (isAndroid) {
      await syncBackgroundConfig();
    }
  }

  /// Ensures background notifications and home/lock screen display are active.
  /// Used automatically when the user enters the Settings screen.
  Future<({bool permissionGranted, bool backgroundScheduled})>
      activateBackgroundNotifications({
    bool respectExistingDisabled = true,
  }) async {
    await initializeInstance();
    if (!respectExistingDisabled) {
      enabledNotifier.value = true;
      backgroundEnabledNotifier.value = true;
      showOnHomeScreenNotifier.value = true;
      await _preferences!.setBool(enabledKey, true);
      await _preferences!.setBool(backgroundEnabledKey, true);
      await _preferences!.setBool(showOnHomeScreenKey, true);
    }

    if (!isAndroid) {
      systemPermissionGrantedNotifier.value = true;
      return (permissionGranted: true, backgroundScheduled: false);
    }

    final shouldActivate =
        enabledNotifier.value && backgroundEnabledNotifier.value;
    bool granted = await areSystemNotificationsEnabled();
    if (shouldActivate && !granted) {
      granted = await requestPermission();
    }
    final scheduled = await syncBackgroundConfig();
    systemPermissionGrantedNotifier.value = granted;
    backgroundScheduledNotifier.value = scheduled;
    return (permissionGranted: granted, backgroundScheduled: scheduled);
  }

  Future<void> refreshSystemStatus() async {
    if (!isAndroid) return;
    final granted = await areSystemNotificationsEnabled();
    systemPermissionGrantedNotifier.value = granted;
    try {
      final scheduled =
          await _channel.invokeMethod<bool>('isBackgroundScheduled') ?? false;
      backgroundScheduledNotifier.value = scheduled;
    } on PlatformException {
      backgroundScheduledNotifier.value = false;
    } on MissingPluginException {
      backgroundScheduledNotifier.value = false;
    }
  }

  Future<bool> syncBackgroundConfig() async {
    if (!isAndroid) return false;
    final knownIds = {
      ..._shownIds,
      ...readIdsNotifier.value,
      ..._deletedIds,
    }.toList(growable: false);
    try {
      final scheduled = await _channel.invokeMethod<bool>(
        'syncBackgroundConfig',
        {
          'url': AppConfig.notificationsUrl,
          'fallbackUrl': AppConfig.notificationsFallbackApiUrl,
          'userAgent': AppConfig.userAgent,
          'enabled': enabledNotifier.value,
          'backgroundEnabled': backgroundEnabledNotifier.value,
          'showOnHomeScreen': showOnHomeScreenNotifier.value,
          'repoSlug': AppConfig.repositorySlug,
          'knownIds': knownIds,
        },
      );
      backgroundScheduledNotifier.value = scheduled ?? false;
      return scheduled ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> pullBackgroundShownIds() async {
    if (!isAndroid || _preferences == null) return;
    try {
      final ids =
          await _channel.invokeListMethod<String>('getBackgroundShownIds');
      if (ids != null && ids.isNotEmpty) {
        final merged = {..._shownIds, ...ids};
        if (merged.length != _shownIds.length) {
          _shownIds = merged;
          await _preferences!.setStringList(shownIdsKey, _shownIds.toList());
        }
      }
      final lastBgMillis =
          await _channel.invokeMethod<int>('getLastBackgroundCheck');
      if (lastBgMillis != null && lastBgMillis > 0) {
        final bgDate = DateTime.fromMillisecondsSinceEpoch(lastBgMillis);
        final current = lastCheckedAtNotifier.value;
        if (current == null || bgDate.isAfter(current)) {
          lastCheckedAtNotifier.value = bgDate;
        }
      }
    } on PlatformException {
      // Ignore native pull failures.
    } on MissingPluginException {
      // Ignore on unsupported platforms.
    }
  }

  Future<void> openNotificationSettings() async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openNotificationSettings');
    } on PlatformException {
      // Ignore.
    } on MissingPluginException {
      // Ignore.
    }
  }

  Future<void> openBatterySettings() async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openBatterySettings');
    } on PlatformException {
      // Ignore.
    } on MissingPluginException {
      // Ignore.
    }
  }

  Future<bool> consumeOpenNotificationsIntent() async {
    if (!isAndroid) return false;
    try {
      return await _channel
              .invokeMethod<bool>('consumeOpenNotificationsIntent') ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> showTestNotification() async {
    await initializeInstance();
    if (!isAndroid) return false;
    final granted = await requestPermission();
    systemPermissionGrantedNotifier.value = granted;
    if (!granted) return false;
    try {
      return await _channel.invokeMethod<bool>('show', {
            'id': 900001,
            'title': 'إشعارات ${AppConfig.appName} مفعّلة',
            'body':
                'ستصلك الإشعارات الجديدة في الخلفية وتظهر مباشرة على الشاشة الرئيسية.',
            'showOnHomeScreen': true,
          }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> requestPermission() async {
    if (!isAndroid) return true;
    try {
      final granted =
          await _channel.invokeMethod<bool>('requestPermission') ?? false;
      systemPermissionGrantedNotifier.value = granted;
      return granted;
    } on PlatformException {
      systemPermissionGrantedNotifier.value = false;
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> areSystemNotificationsEnabled() async {
    if (!isAndroid) return true;
    try {
      return await _channel.invokeMethod<bool>('areNotificationsEnabled') ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  bool isRead(String id) => readIdsNotifier.value.contains(id);

  Future<void> markAsRead(String id) async {
    await initializeInstance();
    if (readIdsNotifier.value.contains(id)) return;
    final next = {...readIdsNotifier.value, id};
    readIdsNotifier.value = next;
    await _preferences!.setStringList(readIdsKey, next.toList());
    _updateUnreadCount();
    await syncBackgroundConfig();
  }

  Future<void> markAllAsRead() async {
    await initializeInstance();
    final next = {
      ...readIdsNotifier.value,
      ...notificationsNotifier.value.map((item) => item.id),
    };
    readIdsNotifier.value = next;
    await _preferences!.setStringList(readIdsKey, next.toList());
    _updateUnreadCount();
    await syncBackgroundConfig();
  }

  Future<void> deleteNotification(String id) async {
    await initializeInstance();
    _deletedIds = {..._deletedIds, id};
    await _preferences!.setStringList(deletedIdsKey, _deletedIds.toList());

    final remaining = notificationsNotifier.value
        .where((item) => item.id != id)
        .toList(growable: false);
    notificationsNotifier.value = remaining;
    await _preferences!.setString(
      cachedItemsKey,
      jsonEncode(remaining.map((item) => item.toJson()).toList()),
    );
    _updateUnreadCount();
    await syncBackgroundConfig();
  }

  Future<void> deleteAllNotifications() async {
    await initializeInstance();
    final currentIds = notificationsNotifier.value.map((item) => item.id);
    _deletedIds = {..._deletedIds, ...currentIds};
    await _preferences!.setStringList(deletedIdsKey, _deletedIds.toList());

    notificationsNotifier.value = const [];
    await _preferences!.setString(cachedItemsKey, jsonEncode(const []));
    _updateUnreadCount();
    await syncBackgroundConfig();
  }

  /// Fetches notifications from GitHub and returns newly arrived unread items.
  Future<List<AppNotification>> fetchNotifications({
    bool manual = false,
    bool showSystemAlert = true,
  }) async {
    await initializeInstance();
    if (!manual && !enabledNotifier.value) {
      return const [];
    }
    final active = _activeFetch;
    if (active != null) return active;

    final task = _performFetch(
      manual: manual,
      showSystemAlert: showSystemAlert,
    ).whenComplete(() => _activeFetch = null);
    _activeFetch = task;
    return task;
  }

  Future<List<AppNotification>> _performFetch({
    required bool manual,
    required bool showSystemAlert,
  }) async {
    final rawText = await _downloadManifestText(manual: manual);
    final decoded = jsonDecode(rawText);
    final parsed = parseNotifications(decoded);

    String? currentVersion;
    try {
      final info = await PackageInfo.fromPlatform();
      currentVersion = info.version;
    } catch (_) {
      currentVersion = null;
    }

    final filtered = (currentVersion == null
            ? parsed
            : parsed.where((n) => n.matchesVersion(currentVersion!)))
        .where((n) => !_deletedIds.contains(n.id))
        .toList(growable: false);

    notificationsNotifier.value = filtered;
    final now = DateTime.now();
    lastCheckedAtNotifier.value = now;
    await _preferences!.setString(lastCheckedKey, now.toIso8601String());
    await _preferences!.setString(cachedRepoKey, AppConfig.repositorySlug);
    await _preferences!.setString(
      cachedItemsKey,
      jsonEncode(filtered.map((item) => item.toJson()).toList()),
    );
    _updateUnreadCount();

    final readIds = readIdsNotifier.value;
    final newlyArrived = filtered
        .where((item) => !readIds.contains(item.id) && !_shownIds.contains(item.id))
        .toList();

    if (newlyArrived.isNotEmpty) {
      _shownIds = {
        ..._shownIds,
        ...newlyArrived.map((item) => item.id),
      };
      await _preferences!.setStringList(shownIdsKey, _shownIds.toList());
      await syncBackgroundConfig();

      if (showSystemAlert && enabledNotifier.value && isAndroid) {
        final systemEnabled = await areSystemNotificationsEnabled();
        if (systemEnabled) {
          for (final notification in newlyArrived.take(3)) {
            await _showAndroidNotification(notification);
          }
        }
      }
    }

    return newlyArrived;
  }

  Future<String> _downloadManifestText({required bool manual}) async {
    final rawBase = Uri.parse(AppConfig.notificationsUrl);
    final rawUri = manual
        ? rawBase.replace(
            queryParameters: {'t': DateTime.now().millisecondsSinceEpoch.toString()},
          )
        : rawBase;

    try {
      final response = await _client
          .get(
            rawUri,
            headers: {
              'Accept': 'application/json',
              'User-Agent': AppConfig.userAgent,
              'Cache-Control': 'no-cache',
            },
          )
          .timeout(AppConfig.requestTimeout);
      if (response.statusCode == 200) {
        return utf8.decode(response.bodyBytes);
      }
      if (response.statusCode == 404) {
        throw FormatException(
          'لم يتم إنشاء ملف ${AppConfig.notificationsFileName} بعد.',
        );
      }
    } catch (error) {
      if (error is FormatException) rethrow;
    }

    // Fallback to GitHub Contents API if raw.githubusercontent.com fails.
    final apiUri = Uri.parse(AppConfig.notificationsFallbackApiUrl);
    final apiResponse = await _client
        .get(
          apiUri,
          headers: {
            'Accept': 'application/vnd.github+json',
            'User-Agent': AppConfig.userAgent,
          },
        )
        .timeout(AppConfig.requestTimeout);
    if (apiResponse.statusCode != 200) {
      throw http.ClientException(
        'تعذّر جلب الإشعارات (HTTP ${apiResponse.statusCode}).',
        apiUri,
      );
    }
    final payload = jsonDecode(utf8.decode(apiResponse.bodyBytes));
    if (payload is! Map || payload['content'] is! String) {
      throw const FormatException('صيغة الاستجابة غير صالحة.');
    }
    final normalized = (payload['content'] as String).replaceAll('\n', '').trim();
    return utf8.decode(base64Decode(normalized));
  }

  Future<void> _showAndroidNotification(AppNotification notification) async {
    try {
      await _channel.invokeMethod<void>('show', {
        'id': notification.id.hashCode & 0x7fffffff,
        'title': notification.title,
        'body': notification.body,
        'showOnHomeScreen': showOnHomeScreenNotifier.value,
      });
    } on PlatformException {
      // Ignore native notification failures; in-app inbox still has the item.
    } on MissingPluginException {
      // Ignore on unsupported platforms.
    }
  }

  void _updateUnreadCount() {
    final readIds = readIdsNotifier.value;
    unreadCountNotifier.value = notificationsNotifier.value
        .where((item) => !readIds.contains(item.id))
        .length;
  }

  @visibleForTesting
  static List<AppNotification> parseNotifications(Object? decoded) {
    final List<dynamic> rawList;
    if (decoded is List) {
      rawList = decoded;
    } else if (decoded is Map && decoded['notifications'] is List) {
      rawList = decoded['notifications'] as List;
    } else {
      throw const FormatException('صيغة ملف الإشعارات غير صالحة.');
    }

    final seenIds = <String>{};
    final items = <AppNotification>[];
    for (final entry in rawList) {
      final parsed = AppNotification.fromJson(entry);
      if (parsed == null || !seenIds.add(parsed.id)) continue;
      items.add(parsed);
    }

    items.sort((a, b) {
      final aDate = a.createdAt;
      final bDate = b.createdAt;
      if (aDate == null && bDate == null) return 0;
      if (aDate == null) return 1;
      if (bDate == null) return -1;
      return bDate.compareTo(aDate);
    });
    return List.unmodifiable(items);
  }
}
