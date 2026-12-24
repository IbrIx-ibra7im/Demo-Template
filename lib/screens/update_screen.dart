import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/update_config.dart';
import '../services/update_service.dart';
import '../widgets/update_dialog.dart';

class UpdateScreen extends StatefulWidget {
  const UpdateScreen({super.key, required this.isArabic});

  final bool isArabic;

  @override
  State<UpdateScreen> createState() => _UpdateScreenState();
}

class _UpdateScreenState extends State<UpdateScreen> {
  final UpdateService _service = UpdateService.instance;
  late bool _arabic;
  String _currentVersion = '—';
  int? _currentBuild;
  AppUpdateInfo? _info;
  List<Map<String, dynamic>> _history = const [];
  String? _error;
  bool _loading = true;

  bool get _isArabic => _arabic;

  @override
  void initState() {
    super.initState();
    _arabic = widget.isArabic;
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
        _error = error.toString();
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

  String _text(String arabic, String english) => _isArabic ? arabic : english;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: _isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_text('تحديث التطبيق', 'App updates')),
          actions: [
            TextButton(
              onPressed: () => setState(() => _arabic = !_arabic),
              child: Text(_isArabic ? 'EN' : 'عربي'),
            ),
          ],
        ),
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
              _text('الإصدار المثبت', 'Installed version'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            _InfoRow(
              label: _text('الإصدار', 'Version'),
              value: _currentVersion,
            ),
            _InfoRow(
              label: _text('رقم البناء', 'Build number'),
              value: _currentBuild?.toString() ?? '—',
            ),
            ValueListenableBuilder<DateTime?>(
              valueListenable: UpdateService.lastCheckedAtNotifier,
              builder: (context, date, _) => _InfoRow(
                label: _text('آخر فحص', 'Last checked'),
                value: date == null
                    ? _text('لم يتم الفحص بعد', 'Not checked yet')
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
                    _text('الإصدار المتاح', 'Available release'),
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
              Text(_text('لا توجد بيانات إصدار.', 'No release information.'))
            else ...[
              _InfoRow(label: _text('العنوان', 'Title'), value: info.title),
              _InfoRow(label: _text('الإصدار', 'Version'), value: info.version),
              if (info.versionCode != null)
                _InfoRow(
                  label: _text('رقم البناء', 'Build number'),
                  value: '${info.versionCode}',
                ),
              _InfoRow(
                label: _text('تاريخ النشر', 'Published'),
                value: info.publishedAt?.toLocal().toString() ?? '—',
              ),
              _InfoRow(
                label: _text('حجم الملف', 'File size'),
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
                Text(
                  _text('ملاحظات الإصدار', 'Release notes'),
                  style: const TextStyle(fontWeight: FontWeight.bold),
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
                    _text('هذا التحديث إلزامي.', 'This update is mandatory.'),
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
                      label: Text(_text('تنزيل التحديث', 'Download update')),
                    ),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _text('التطبيق محدّث.', 'The app is up to date.'),
                  ),
                ),
            ],
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _openReleases,
                icon: const Icon(Icons.open_in_new_rounded),
                label: Text(_text('صفحة الإصدارات', 'Release page')),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _loading ? null : () => _load(manual: true),
                icon: const Icon(Icons.refresh_rounded),
                label: Text(_text('فحص الآن', 'Check now')),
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
              _text('سجل الإصدارات', 'Release history'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (_history.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_text('لا يوجد سجل بعد.', 'No history yet.')),
              )
            else
              ..._history.map(
                (item) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.history_rounded),
                  title: Text(item['title']?.toString() ?? 'IBRIX'),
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
    UpdateStatus.checking => _text('جارٍ الفحص', 'Checking'),
    UpdateStatus.updateAvailable => _text('يتوفر تحديث', 'Update available'),
    UpdateStatus.upToDate => _text('محدّث', 'Up to date'),
    UpdateStatus.downloading => _text('جارٍ التنزيل', 'Downloading'),
    UpdateStatus.paused => _text('متوقف مؤقتاً', 'Paused'),
    UpdateStatus.verifying => _text('جارٍ التحقق', 'Verifying'),
    UpdateStatus.readyToInstall => _text('جاهز للتثبيت', 'Ready to install'),
    UpdateStatus.installing => _text('جارٍ التثبيت', 'Installing'),
    UpdateStatus.completed => _text('مكتمل', 'Completed'),
    UpdateStatus.error => _text('خطأ', 'Error'),
    UpdateStatus.cancelled => _text('ملغي', 'Cancelled'),
    UpdateStatus.idle => _text('جاهز', 'Idle'),
  };

  Future<void> _openReleases() async {
    try {
      final opened = await launchUrl(
        Uri.parse(UpdateConfig.releasesUrl),
        mode: LaunchMode.externalApplication,
      );
      if (opened || !mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _text('تعذّر فتح صفحة الإصدارات.', 'Could not open releases.'),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${_text('تعذّر فتح صفحة الإصدارات:', 'Could not open releases:')} $error',
          ),
        ),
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
