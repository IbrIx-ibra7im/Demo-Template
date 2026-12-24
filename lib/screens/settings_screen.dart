import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app.dart';
import '../services/update_service.dart';
import '../widgets/brand_mark.dart';
import 'information_screen.dart';
import 'update_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.strings,
    required this.isDark,
    required this.isArabic,
    required this.onDarkModeChanged,
    required this.onLanguageChanged,
  });

  final AppStrings strings;
  final bool isDark;
  final bool isArabic;
  final ValueChanged<bool> onDarkModeChanged;
  final ValueChanged<bool> onLanguageChanged;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late bool _dark;
  late bool _arabic;
  String _version = '1.0.0';

  @override
  void initState() {
    super.initState();
    _dark = widget.isDark;
    _arabic = widget.isArabic;
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (mounted) setState(() => _version = info.version);
  }

  AppStrings get _strings => AppStrings(_arabic);

  Future<void> _share() async {
    await SharePlus.instance.share(
      ShareParams(
        text: _arabic
            ? 'اكتشف منصة IBRIX للبرامج والتطبيقات: https://ibrix-ibra7im.github.io/'
            : 'Discover IBRIX for desktop software and apps: https://ibrix-ibra7im.github.io/',
      ),
    );
  }

  Future<void> _rate() async {
    final uri = Uri.parse('https://ibrix-ibra7im.github.io/');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _openInfo({required bool privacy}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InformationScreen(
          strings: _strings,
          title: privacy ? _strings.privacy : _strings.about,
          description: privacy
              ? _strings.privacyDescription
              : _strings.aboutDescription,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = _strings;
    return Scaffold(
      appBar: AppBar(title: Text(strings.settings)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          const Center(child: BrandMark(size: 66)),
          const SizedBox(height: 12),
          Center(
            child: Text(
              strings.isArabic
                  ? 'تجربتك للبرامج والتطبيقات'
                  : 'Your home for apps and software',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          const SizedBox(height: 24),
          _SectionLabel(title: strings.settings),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.dark_mode_outlined),
                  title: Text(strings.darkMode),
                  value: _dark,
                  onChanged: (value) {
                    setState(() => _dark = value);
                    widget.onDarkModeChanged(value);
                  },
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.language_rounded),
                  title: Text(strings.language),
                  trailing: DropdownButton<bool>(
                    value: _arabic,
                    underline: const SizedBox.shrink(),
                    items: [
                      DropdownMenuItem(
                        value: true,
                        child: Text(strings.arabic),
                      ),
                      DropdownMenuItem(
                        value: false,
                        child: Text(strings.english),
                      ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() => _arabic = value);
                      widget.onLanguageChanged(value);
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _SectionLabel(title: strings.appName),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.share_outlined),
                  title: Text(strings.share),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _share,
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.star_outline_rounded),
                  title: Text(strings.rate),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _rate,
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: Text(strings.about),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _openInfo(privacy: false),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: Text(strings.privacy),
                  trailing: const Icon(Icons.chevron_right_rounded),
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
          const SizedBox(height: 20),
          _SectionLabel(title: strings.isArabic ? 'التحديثات' : 'Updates'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.system_update_alt_rounded),
                  title: Text(
                    strings.isArabic ? 'الإصدار الحالي' : 'Current version',
                  ),
                  subtitle: Text(_version),
                  trailing: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => UpdateScreen(isArabic: _arabic),
                      ),
                    ),
                    child: Text(strings.isArabic ? 'التفاصيل' : 'Details'),
                  ),
                ),
                const Divider(height: 1, indent: 56),
                ValueListenableBuilder<bool>(
                  valueListenable: UpdateService.autoCheckEnabledNotifier,
                  builder: (context, enabled, _) => SwitchListTile(
                    secondary: const Icon(Icons.autorenew_rounded),
                    title: Text(
                      strings.isArabic
                          ? 'الفحص التلقائي عند التشغيل'
                          : 'Check automatically at startup',
                    ),
                    value: enabled,
                    onChanged: UpdateService.instance.setAutoCheckEnabled,
                  ),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.search_rounded),
                  title: Text(
                    strings.isArabic
                        ? 'فحص التحديثات الآن'
                        : 'Check for updates now',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => checkUpdate(context, manual: true),
                ),
              ],
            ),
          ),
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
