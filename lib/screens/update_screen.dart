import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../services/update_service.dart';
import '../widgets/update_dialog.dart';

class UpdateScreen extends StatefulWidget {
  const UpdateScreen({super.key});

  @override
  State<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends State<UpdateScreen> {
  final UpdateService _service = UpdateService.instance;
  String _currentVersion = '—';
  int? _currentBuild;
  AppUpdateInfo? _info;
  List<Map<String, dynamic>> _history = const [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool manual = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      final info = await _service.checkForUpdate(bypassCache: manual);
      final history = await _service.getReleaseHistory();
      if (!mounted) return;
      setState(() {
        _currentVersion = packageInfo.version;
        _currentBuild = int.tryParse(packageInfo.buildNumber);
        _history = history;
        _info = info;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = formatUpdateError(error);
        _loading = false;
      });
    }
  }

  Future<void> _showUpdate() async {
    final info = _info;
    if (info == null || !info.hasUpdate) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => UpdateDialog(info: info, service: _service),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('تحديث التطبيق')),
      body: RefreshIndicator(
        onRefresh: () => _load(manual: true),
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            _currentVersionCard(),
            const SizedBox(height: 14),
            _updateCard(),
            const SizedBox(height: 14),
            _historyCard(),
          ],
        ),
      ),
    );
  }

  Widget _currentVersionCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'الإصدار المثبت',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            _InfoRow(label: 'الإصدار', value: _currentVersion),
            _InfoRow(
              label: 'رقم البناء',
              value: _currentBuild?.toString() ?? '—',
            ),
            ValueListenableBuilder<DateTime?>(
              valueListenable: UpdateService.lastCheckedAtNotifier,
              builder: (context, date, _) => _InfoRow(
                label: 'آخر فحص',
                value: date == null
                    ? 'لم يتم الفحص بعد'
                    : date.toLocal().toString(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _updateCard() {
    final info = _info;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'الإصدار المتاح',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                ValueListenableBuilder<UpdateStatus>(
                  valueListenable: _service.statusNotifier,
                  builder: (context, status, _) => Text(
                    _statusLabel(status),
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_loading)
              const LinearProgressIndicator()
            else if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              )
            else if (info == null)
              const Text('لا توجد بيانات إصدار.')
            else ...[
              _InfoRow(label: 'العنوان', value: info.title),
              _InfoRow(label: 'الإصدار', value: info.version),
              if (info.versionCode != null)
                _InfoRow(label: 'رقم البناء', value: '${info.versionCode}'),
              _InfoRow(
                label: 'تاريخ النشر',
                value: info.publishedAt?.toLocal().toString() ?? '—',
              ),
              _InfoRow(
                label: 'حجم الملف',
                value: info.fileSizeBytes == null
                    ? '—'
                    : DownloadProgress.formatSize(info.fileSizeBytes!),
              ),
              if (info.description.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(info.description),
              ],
              if (info.releaseNotesList.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Text(
                  'ملاحظات الإصدار',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                ...info.releaseNotesList.map(
                  (note) => Padding(
                    padding: const EdgeInsetsDirectional.only(start: 8, top: 4),
                    child: Text('•  $note'),
                  ),
                ),
              ],
              if (info.isMandatory)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'هذا التحديث إلزامي.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              if (info.hasUpdate)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _showUpdate,
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('تنزيل التحديث'),
                    ),
                  ),
                )
              else
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('التطبيق محدّث.'),
                ),
            ],
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _openReleases,
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('صفحة الإصدارات'),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _loading ? null : () => _load(manual: true),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('فحص الآن'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _historyCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'سجل الإصدارات',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (_history.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('لا يوجد سجل بعد.'),
              )
            else
              ..._history.map(
                (item) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.history_rounded),
                  title: Text(item['title']?.toString() ?? AppConfig.appName),
                  subtitle: Text(
                    '${item['tagName'] ?? ''}  ${item['publishedAt'] ?? ''}',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _statusLabel(UpdateStatus status) => switch (status) {
    UpdateStatus.checking => 'جارٍ الفحص',
    UpdateStatus.updateAvailable => 'يتوفر تحديث',
    UpdateStatus.upToDate => 'محدّث',
    UpdateStatus.downloading => 'جارٍ التنزيل',
    UpdateStatus.paused => 'متوقف مؤقتاً',
    UpdateStatus.verifying => 'جارٍ التحقق',
    UpdateStatus.readyToInstall => 'جاهز للتثبيت',
    UpdateStatus.installing => 'جارٍ التثبيت',
    UpdateStatus.completed => 'مكتمل',
    UpdateStatus.error => 'خطأ',
    UpdateStatus.cancelled => 'ملغي',
    UpdateStatus.idle => 'جاهز',
  };

  Future<void> _openReleases() async {
    try {
      final opened = await launchUrl(
        Uri.parse(AppConfig.releasesUrl),
        mode: LaunchMode.externalApplication,
      );
      if (opened || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر فتح صفحة الإصدارات.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذّر فتح صفحة الإصدارات: $error')),
      );
    }
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Flexible(child: Text(value, textAlign: TextAlign.end)),
        ],
      ),
    );
  }
}
