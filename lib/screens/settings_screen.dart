import 'dart:async';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app.dart';
import '../config/app_config.dart';
import '../services/notification_service.dart';
import '../services/update_service.dart';
import 'information_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.strings});

  final AppStrings strings;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  String _version = '1.4.1';
  bool _activatingNotifications = false;
  bool _sendingTest = false;

  NotificationService get _notifications => NotificationService.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadVersion();
    if (AppConfig.enableNotifications) {
      _activatingNotifications = true;
      unawaited(_activateBackgroundNotifications());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        mounted &&
        AppConfig.enableNotifications) {
      unawaited(_notifications.refreshSystemStatus());
    }
  }

  Future<void> _activateBackgroundNotifications() async {
    try {
      await _notifications.activateBackgroundNotifications();
    } finally {
      if (mounted) setState(() => _activatingNotifications = false);
    }
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _version = info.version);
    } catch (_) {
      // Keep default fallback version label.
    }
  }

  Future<void> _sendTestNotification() async {
    if (_sendingTest) return;
    setState(() => _sendingTest = true);
    try {
      final shown = await _notifications.showTestNotification();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            shown
                ? 'تم إرسال إشعار تجريبي إلى الشاشة الرئيسية.'
                : 'يرجى السماح بالإشعارات من إعدادات الهاتف أولاً.',
          ),
          action: shown
              ? null
              : SnackBarAction(
                  label: 'الإعدادات',
                  onPressed: _notifications.openNotificationSettings,
                ),
        ),
      );
    } finally {
      if (mounted) setState(() => _sendingTest = false);
    }
  }

  Future<void> _openExternal(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return;
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.strings.openLinkFailed)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.strings.openLinkFailed)),
        );
      }
    }
  }

  Future<void> _share() async {
    await SharePlus.instance.share(
      ShareParams(text: AppConfig.shareMessage),
    );
  }

  Future<void> _rate() => _openExternal(AppConfig.rateUrl);

  void _openInfo({required bool privacy}) {
    final strings = widget.strings;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InformationScreen(
          strings: strings,
          title: privacy ? strings.privacy : strings.about,
          description: privacy
              ? strings.privacyDescription
              : strings.aboutDescription,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return Scaffold(
      appBar: AppBar(title: Text(strings.settings)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          if (AppConfig.enableNotifications) ...[
            const _SectionLabel(title: 'الإشعارات في الخلفية والشاشة الرئيسية'),
            _NotificationStatusBanner(
              notifications: _notifications,
              activating: _activatingNotifications,
            ),
            const SizedBox(height: 10),
            Card(
              child: Column(
                children: [
                  ValueListenableBuilder<bool>(
                    valueListenable: _notifications.enabledNotifier,
                    builder: (context, enabled, _) => SwitchListTile(
                      secondary:
                          const Icon(Icons.notifications_active_outlined),
                      title: const Text('تفعيل الإشعارات'),
                      subtitle: const Text('استقبال التنبيهات والأخبار الجديدة'),
                      value: enabled,
                      onChanged: _notifications.setEnabled,
                    ),
                  ),
                  const Divider(height: 1, indent: 56),
                  ValueListenableBuilder<bool>(
                    valueListenable: _notifications.backgroundEnabledNotifier,
                    builder: (context, bgEnabled, _) => SwitchListTile(
                      secondary: const Icon(Icons.sync_rounded),
                      title: const Text('الإشعارات في خلفية الهاتف'),
                      subtitle: const Text(
                        'فحص الإشعارات تلقائياً حتى عند إغلاق التطبيق',
                      ),
                      value: bgEnabled,
                      onChanged: _notifications.setBackgroundEnabled,
                    ),
                  ),
                  const Divider(height: 1, indent: 56),
                  ValueListenableBuilder<bool>(
                    valueListenable: _notifications.showOnHomeScreenNotifier,
                    builder: (context, showHome, _) => SwitchListTile(
                      secondary: const Icon(Icons.phone_android_rounded),
                      title: const Text('إظهار الإشعار في الشاشة الرئيسية'),
                      subtitle: const Text(
                        'عرض إشعار منبثق مع صوت وظهور على شاشة القفل',
                      ),
                      value: showHome,
                      onChanged: _notifications.setShowOnHomeScreen,
                    ),
                  ),
                  if (_notifications.isAndroid) ...[
                    const Divider(height: 1, indent: 56),
                    ListTile(
                      leading: const Icon(Icons.send_to_mobile_rounded),
                      title: const Text('تجربة إشعار على الشاشة الرئيسية'),
                      subtitle: const Text(
                        'إرسال إشعار فوري للتأكد من ظهوره',
                      ),
                      trailing: _sendingTest
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.chevron_left_rounded),
                      onTap: _sendingTest ? null : _sendTestNotification,
                    ),
                    const Divider(height: 1, indent: 56),
                    ListTile(
                      leading: const Icon(Icons.battery_saver_rounded),
                      title: const Text('إعدادات البطارية للخلفية'),
                      subtitle: const Text(
                        'استثناء التطبيق لمنع إيقاف الإشعارات في الخلفية',
                      ),
                      trailing: const Icon(Icons.chevron_left_rounded),
                      onTap: _notifications.openBatterySettings,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
          const _SectionLabel(title: 'التواصل والمشاركة'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.chat_rounded,
                    color: Color(0xFF16A34A),
                  ),
                  title: const Text('واتساب'),
                  subtitle: const Text('تواصل معنا مباشرة'),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () => _openExternal(AppConfig.whatsappUrl),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.share_outlined),
                  title: Text(strings.share),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: _share,
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.star_outline_rounded),
                  title: Text(strings.rate),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: _rate,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const _SectionLabel(title: 'معلومات'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: Text(strings.about),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () => _openInfo(privacy: false),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: Text(strings.privacy),
                  trailing: const Icon(Icons.chevron_left_rounded),
                  onTap: () => _openInfo(privacy: true),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.system_update_alt_rounded),
                  title: Text(strings.version),
                  trailing: Text(
                    _version,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
          if (AppConfig.enableUpdates) ...[
            const SizedBox(height: 20),
            const _SectionLabel(title: 'التحديثات'),
            Card(
              child: Column(
                children: [
                  if (!AppConfig.forceAllUpdates) ...[
                    ValueListenableBuilder<bool>(
                      valueListenable: UpdateService.autoCheckEnabledNotifier,
                      builder: (context, enabled, _) => SwitchListTile(
                        secondary: const Icon(Icons.autorenew_rounded),
                        title: const Text('الفحص التلقائي عند التشغيل'),
                        value: enabled,
                        onChanged: UpdateService.instance.setAutoCheckEnabled,
                      ),
                    ),
                    const Divider(height: 1, indent: 56),
                  ],
                  ListTile(
                    leading: const Icon(Icons.search_rounded),
                    title: const Text('فحص التحديثات الآن'),
                    trailing: const Icon(Icons.chevron_left_rounded),
                    onTap: () => checkUpdate(context, manual: true),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _NotificationStatusBanner extends StatelessWidget {
  const _NotificationStatusBanner({
    required this.notifications,
    required this.activating,
  });

  final NotificationService notifications;
  final bool activating;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: notifications.systemPermissionGrantedNotifier,
      builder: (context, permissionGranted, _) {
        return ValueListenableBuilder<bool>(
          valueListenable: notifications.backgroundScheduledNotifier,
          builder: (context, scheduled, _) {
            final isActive = !notifications.isAndroid
                ? true
                : permissionGranted && scheduled;
            final bgColor = isActive
                ? const Color(0xFFF0FDFA)
                : const Color(0xFFFFFBEB);
            final borderColor = isActive
                ? const Color(0xFF99F6E4)
                : const Color(0xFFFDE68A);
            final accentColor = isActive
                ? AppConfig.secondaryDarkColor
                : const Color(0xFFB45309);

            final title = activating
                ? 'جارٍ تفعيل الإشعارات في الخلفية...'
                : isActive
                    ? 'الإشعارات مفعّلة في الخلفية'
                    : !permissionGranted
                        ? 'يلزم السماح بالإشعارات من إعدادات الهاتف'
                        : 'الفحص في الخلفية متوقف حالياً';
            final subtitle = !permissionGranted
                ? 'اضغط هنا لفتح إعدادات الإشعارات والسماح بعرضها على الشاشة الرئيسية.'
                : isActive
                    ? 'سيصلك أي إشعار جديد وتظهر التنبيهات على الشاشة الرئيسية وشاشة القفل.'
                    : 'فعّل خيار «الإشعارات في خلفية الهاتف» لاستقبال التنبيهات عند إغلاق التطبيق.';

            return Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: activating
                        ? Padding(
                            padding: const EdgeInsets.all(10),
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: accentColor,
                            ),
                          )
                        : Icon(
                            isActive
                                ? Icons.check_circle_outline_rounded
                                : Icons.notifications_paused_outlined,
                            color: accentColor,
                            size: 22,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style:
                              Theme.of(context).textTheme.titleSmall?.copyWith(
                                    color: accentColor,
                                  ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (!permissionGranted && notifications.isAndroid) ...[
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: notifications.openNotificationSettings,
                      child: const Text('فتح'),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 8, bottom: 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
