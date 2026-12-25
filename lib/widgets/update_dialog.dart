import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../services/update_service.dart';

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({super.key, required this.info, required this.service});

  final AppUpdateInfo info;
  final UpdateService service;

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  String? _filePath;
  String? _errorMessage;
  bool _installFailed = false;
  bool _askingToClose = false;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
      lowerBound: .94,
      upperBound: 1.06,
    );
    _filePath = widget.service.downloadedFilePathFor(widget.info);
    final status = widget.service.statusNotifier.value;
    if (status == UpdateStatus.readyToInstall && _filePath == null) {
      widget.service.statusNotifier.value = UpdateStatus.updateAvailable;
    } else if (status == UpdateStatus.error ||
        status == UpdateStatus.cancelled ||
        status == UpdateStatus.completed) {
      widget.service.clearTransientStatus();
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  bool _isActive(UpdateStatus status) =>
      status == UpdateStatus.downloading ||
      status == UpdateStatus.verifying ||
      status == UpdateStatus.installing;

  Future<void> _download() async {
    setState(() {
      _errorMessage = null;
      _installFailed = false;
    });
    try {
      final path = await widget.service.downloadUpdate(widget.info);
      if (mounted && path.isNotEmpty) setState(() => _filePath = path);
    } catch (error) {
      if (mounted) setState(() => _errorMessage = formatUpdateError(error));
    }
  }

  Future<void> _install() async {
    final filePath = _filePath ?? widget.service.downloadedFilePathFor(widget.info);
    if (filePath == null) {
      setState(() {
        _installFailed = false;
        _errorMessage = 'تعذّر العثور على ملف التحديث المحمّل. أعد التنزيل.';
      });
      widget.service.statusNotifier.value = UpdateStatus.error;
      return;
    }
    setState(() {
      _filePath = filePath;
      _errorMessage = null;
      _installFailed = false;
    });
    try {
      final result = await widget.service.installUpdate(widget.info, filePath);
      if (result == InstallResult.permissionRequired && mounted) {
        final openSettings = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('إذن تثبيت التحديث'),
            content: const Text(
              'يلزم السماح لهذا التطبيق بتثبيت التطبيقات من هذا المصدر. '
              'سيتم فتح إعدادات Android لمنح الإذن.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('لاحقاً'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('فتح الإعدادات'),
              ),
            ],
          ),
        );
        if (openSettings == true) {
          await widget.service.openInstallPermissionSettings();
        }
      }
    } catch (error) {
      if (mounted) {
        widget.service.statusNotifier.value = UpdateStatus.error;
        setState(() {
          _installFailed = true;
          _errorMessage = formatUpdateError(error);
        });
      }
    }
  }

  Future<void> _cancelDownload() async {
    await widget.service.cancelDownload();
  }

  Future<void> _rememberLater() async {
    await widget.service.dismissUpdate(widget.info.version);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _confirmClose() async {
    if (_askingToClose) return;
    _askingToClose = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إلغاء العملية؟'),
        content: const Text(
          'سيتم إيقاف العملية الحالية. يمكن استكمال التنزيل لاحقاً.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('متابعة'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('إلغاء'),
          ),
        ],
      ),
    );
    _askingToClose = false;
    if (confirmed != true || !mounted) return;
    final status = widget.service.statusNotifier.value;
    if (status == UpdateStatus.downloading) await _cancelDownload();
    if (mounted && !widget.info.isMandatory) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<UpdateStatus>(
      valueListenable: widget.service.statusNotifier,
      builder: (context, status, _) {
        final active = _isActive(status);
        if (active && !_pulseController.isAnimating) {
          _pulseController.repeat(reverse: true);
        } else if (!active && _pulseController.isAnimating) {
          _pulseController.stop();
        }
        return PopScope(
          canPop: !widget.info.isMandatory && !active,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && active) _confirmClose();
          },
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 24,
              ),
              contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 4),
              title: Column(
                children: [
                  ScaleTransition(
                    scale: _pulseController,
                    child: _StatusIcon(status: status),
                  ),
                  const SizedBox(height: 12),
                  Text(_statusTitle(status), textAlign: TextAlign.center),
                ],
              ),
              content: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: 440,
                  maxHeight: MediaQuery.sizeOf(context).height * .58,
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: _contentFor(status),
                ),
              ),
              actionsAlignment: MainAxisAlignment.spaceBetween,
              actions: _actionsFor(status),
            ),
          ),
        );
      },
    );
  }

  String _statusTitle(UpdateStatus status) => switch (status) {
    UpdateStatus.downloading => 'جارٍ تنزيل التحديث',
    UpdateStatus.paused => 'التنزيل متوقف مؤقتاً',
    UpdateStatus.verifying => 'جارٍ التحقق من الملف',
    UpdateStatus.readyToInstall => 'التحديث جاهز للتثبيت',
    UpdateStatus.installing => 'جارٍ بدء التثبيت',
    UpdateStatus.completed => 'اكتملت العملية',
    UpdateStatus.error => 'تعذّر إكمال التحديث',
    UpdateStatus.cancelled => 'تم إلغاء التنزيل',
    _ => 'يتوفر إصدار جديد ${widget.info.version}',
  };

  Widget _contentFor(UpdateStatus status) {
    return switch (status) {
      UpdateStatus.downloading => _downloadProgress(),
      UpdateStatus.verifying => const _MessagePanel(
        key: ValueKey('verifying'),
        icon: Icons.verified_user_outlined,
        message: 'جارٍ فحص حجم الملف وبصمة SHA-256 للتأكد من سلامته.',
      ),
      UpdateStatus.readyToInstall => const _MessagePanel(
        key: ValueKey('ready'),
        icon: Icons.security_rounded,
        message: 'تم التحقق من الملف. يمكنك الآن تثبيت التحديث بأمان.',
      ),
      UpdateStatus.installing => const _MessagePanel(
        key: ValueKey('installing'),
        icon: Icons.install_mobile_rounded,
        message: 'يتم فتح مثبت النظام. اتبع التعليمات الظاهرة على جهازك.',
      ),
      UpdateStatus.completed => const _MessagePanel(
        key: ValueKey('completed'),
        icon: Icons.check_circle_outline_rounded,
        message: 'تم فتح رابط التحديث أو مثبت النظام بنجاح.',
      ),
      UpdateStatus.error => _MessagePanel(
        key: const ValueKey('error'),
        icon: Icons.error_outline_rounded,
        message:
            _errorMessage ??
            widget.service.lastErrorMessage ??
            'حدث خطأ غير متوقع أثناء التحديث.',
        color: Theme.of(context).colorScheme.error,
      ),
      UpdateStatus.cancelled => const _MessagePanel(
        key: ValueKey('cancelled'),
        icon: Icons.pause_circle_outline_rounded,
        message: 'احتُفظ بالجزء الذي تم تنزيله لاستكماله لاحقاً.',
      ),
      _ => _overview(),
    };
  }

  Widget _overview() {
    final info = widget.info;
    return ListView(
      key: const ValueKey('overview'),
      shrinkWrap: true,
      children: [
        Text(
          info.description.isNotEmpty
              ? info.description
              : 'يتوفر إصدار جديد من تطبيق ${AppConfig.appName}.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                _VersionRow(
                  label: 'الإصدار الحالي',
                  value: info.currentVersion,
                ),
                const Divider(height: 18),
                _VersionRow(label: 'الإصدار الجديد', value: info.version),
                if (info.versionCode != null) ...[
                  const Divider(height: 18),
                  _VersionRow(
                    label: 'رقم البناء',
                    value: '${info.versionCode}',
                  ),
                ],
                const Divider(height: 18),
                _VersionRow(
                  label: 'حجم الملف',
                  value: info.fileSizeBytes == null
                      ? 'غير محدد'
                      : DownloadProgress.formatSize(info.fileSizeBytes!),
                ),
              ],
            ),
          ),
        ),
        if (info.isMandatory) ...[
          const SizedBox(height: 8),
          const _MessagePanel(
            icon: Icons.warning_amber_rounded,
            message: 'هذا التحديث إلزامي للحفاظ على توافق التطبيق.',
            color: Colors.deepOrange,
          ),
        ],
        if (info.releaseNotesList.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text(
            'ملاحظات الإصدار',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          ...info.releaseNotesList.map(
            (note) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  '),
                  Expanded(child: Text(note)),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _downloadProgress() {
    return ValueListenableBuilder<DownloadProgress?>(
      key: const ValueKey('download-progress'),
      valueListenable: widget.service.progressNotifier,
      builder: (context, progress, _) {
        final current = progress;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(
              value: current == null || current.totalBytes <= 0
                  ? null
                  : current.fraction,
            ),
            const SizedBox(height: 12),
            Text(current?.percentage ?? '0%'),
            const SizedBox(height: 8),
            _VersionRow(
              label: 'تم تنزيله',
              value: current == null
                  ? '—'
                  : '${current.receivedSize} / ${current.totalSize}',
            ),
            _VersionRow(label: 'السرعة', value: current?.speed ?? '—'),
            _VersionRow(
              label: 'الوقت المتبقي',
              value: current?.remainingTime ?? '—',
            ),
          ],
        );
      },
    );
  }

  List<Widget> _actionsFor(UpdateStatus status) {
    if (status == UpdateStatus.downloading) {
      return [
        TextButton(
          onPressed: _cancelDownload,
          child: const Text('إلغاء التنزيل'),
        ),
      ];
    }
    if (status == UpdateStatus.readyToInstall) {
      return [
        if (!widget.info.isMandatory)
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('تثبيت لاحقاً'),
          ),
        FilledButton.icon(
          onPressed: _install,
          icon: const Icon(Icons.install_mobile_rounded),
          label: const Text('تثبيت التحديث'),
        ),
      ];
    }
    if (status == UpdateStatus.error || status == UpdateStatus.cancelled) {
      final retryAction =
          status == UpdateStatus.error && _installFailed && _filePath != null
          ? _install
          : _download;
      final retryLabel =
          status == UpdateStatus.error && _installFailed && _filePath != null
          ? 'إعادة محاولة التثبيت'
          : 'إعادة المحاولة';
      return [
        if (!widget.info.isMandatory)
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إغلاق'),
          ),
        FilledButton(onPressed: retryAction, child: Text(retryLabel)),
      ];
    }
    if (status == UpdateStatus.completed) {
      return [
        if (!widget.info.isMandatory)
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('تم'),
          ),
      ];
    }
    if (status == UpdateStatus.installing || status == UpdateStatus.verifying) {
      return const [];
    }
    return [
      if (!widget.info.isMandatory)
        TextButton(
          onPressed: _rememberLater,
          child: const Text('تذكيري لاحقاً'),
        ),
      FilledButton.icon(
        onPressed: _download,
        icon: const Icon(Icons.download_rounded),
        label: const Text('تنزيل التحديث'),
      ),
    ];
  }
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon({required this.status});

  final UpdateStatus status;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (status) {
      UpdateStatus.downloading => (Icons.downloading_rounded, Colors.blue),
      UpdateStatus.verifying => (Icons.shield_outlined, Colors.teal),
      UpdateStatus.readyToInstall => (Icons.verified_rounded, Colors.green),
      UpdateStatus.installing => (Icons.install_mobile_rounded, Colors.teal),
      UpdateStatus.error => (Icons.error_outline_rounded, Colors.red),
      UpdateStatus.completed => (
        Icons.check_circle_outline_rounded,
        Colors.green,
      ),
      _ => (Icons.system_update_alt_rounded, Colors.indigo),
    };
    return CircleAvatar(
      radius: 31,
      backgroundColor: color.withValues(alpha: .12),
      child: Icon(icon, size: 32, color: color),
    );
  }
}

class _VersionRow extends StatelessWidget {
  const _VersionRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          const SizedBox(width: 12),
          Flexible(child: Text(value, textAlign: TextAlign.end)),
        ],
      ),
    );
  }
}

class _MessagePanel extends StatelessWidget {
  const _MessagePanel({
    super.key,
    required this.icon,
    required this.message,
    this.color,
  });

  final IconData icon;
  final String message;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: tint),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }
}
