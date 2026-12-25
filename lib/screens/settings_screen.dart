import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app.dart';
import '../config/app_config.dart';
import '../services/notification_service.dart';
import '../services/update_service.dart';
import '../widgets/brand_mark.dart';
import 'information_screen.dart';
import 'notifications_screen.dart';
import 'update_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.strings});

  final AppStrings strings;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _version = '1.0.0';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (mounted) setState(() => _version = info.version);
  }

  Future<void> _share() async {
    await SharePlus.instance.share(
      ShareParams(text: AppConfig.shareMessage),
    );
  }

  Future<void> _rate() async {
    final uri = Uri.parse(AppConfig.rateUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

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
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          const Center(child: BrandMark(size: 66)),
          const SizedBox(height: 12),
          Center(
            child: Text(
              strings.appTagline,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          const SizedBox(height: 24),
          if (AppConfig.enableNotifications) ...[
            _SectionLabel(title: strings.notifications),
            Card(
              child: Column(
                children: [
                  ValueListenableBuilder<bool>(
                    valueListenable:
                        NotificationService.instance.enabledNotifier,
                    builder: (context, enabled, _) => SwitchListTile(
                      secondary: const Icon(
                        Icons.notifications_active_outlined,
                      ),
                      title: const Text('تفعيل إشعارات التطبيق'),
                      subtitle: const Text(
                        'استقبال التنبيهات المرسلة من GitHub',
                      ),
                      value: enabled,
                      onChanged: NotificationService.instance.setEnabled,
                    ),
                  ),
                  const Divider(height: 1, indent: 56),
                  ValueListenableBuilder<int>(
                    valueListenable:
                        NotificationService.instance.unreadCountNotifier,
                    builder: (context, unread, _) => ListTile(
                      leading: const Icon(Icons.inbox_outlined),
                      title: const Text('عرض الإشعارات'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (unread > 0)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 6),
                              child: Text(
                                '$unread غير مقروء',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          const Icon(Icons.chevron_left_rounded),
                        ],
                      ),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const NotificationsScreen(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
          _SectionLabel(title: strings.appName),
          Card(
            child: Column(
              children: [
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
                const Divider(height: 1, indent: 56),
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
                  ListTile(
                    leading: const Icon(Icons.system_update_alt_rounded),
                    title: const Text('الإصدار الحالي'),
                    subtitle: Text(_version),
                    trailing: TextButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const UpdateScreen(),
                        ),
                      ),
                      child: const Text('التفاصيل'),
                    ),
                  ),
                  const Divider(height: 1, indent: 56),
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
          const SizedBox(height: 18),
          Center(
            child: Text(
              '${strings.designer}: ${strings.designerName}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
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
