import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/notification_service.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final NotificationService _service = NotificationService.instance;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh(manual: false);
  }

  Future<void> _refresh({bool manual = true}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _service.fetchNotifications(manual: manual, showSystemAlert: false);
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _openUrl(Uri uri) async {
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر فتح الرابط.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر فتح الرابط.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الإشعارات'),
        actions: [
          ValueListenableBuilder<int>(
            valueListenable: _service.unreadCountNotifier,
            builder: (context, unread, _) {
              if (unread == 0) return const SizedBox.shrink();
              return TextButton(
                onPressed: _service.markAllAsRead,
                child: const Text('قراءة الكل'),
              );
            },
          ),
          IconButton(
            tooltip: 'تحديث',
            onPressed: _loading ? null : () => _refresh(manual: true),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _refresh(manual: true),
        child: ValueListenableBuilder<List<AppNotification>>(
          valueListenable: _service.notificationsNotifier,
          builder: (context, items, _) {
            return ValueListenableBuilder<Set<String>>(
              valueListenable: _service.readIdsNotifier,
              builder: (context, readIds, _) {
                if (_loading && items.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (items.isEmpty) {
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(24),
                    children: [
                      const SizedBox(height: 80),
                      Icon(
                        _error != null
                            ? Icons.cloud_off_rounded
                            : Icons.notifications_none_rounded,
                        size: 64,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _error != null
                            ? 'تعذّر جلب الإشعارات'
                            : 'لا توجد إشعارات حالياً',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _error ?? 'ستظهر هنا أي إشعارات جديدة يتم إرسالها من GitHub.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Center(
                        child: FilledButton.icon(
                          onPressed: () => _refresh(manual: true),
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('إعادة المحاولة'),
                        ),
                      ),
                    ],
                  );
                }

                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: LinearProgressIndicator(minHeight: 2),
                      ),
                    if (_error != null)
                      Card(
                        color: Theme.of(context).colorScheme.errorContainer,
                        margin: const EdgeInsets.only(bottom: 12),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                color: Theme.of(context).colorScheme.error,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onErrorContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ...items.map(
                      (item) => _NotificationCard(
                        notification: item,
                        isUnread: !readIds.contains(item.id),
                        onTap: () => _service.markAsRead(item.id),
                        onOpenUrl: item.url == null
                            ? null
                            : () {
                                _service.markAsRead(item.id);
                                _openUrl(item.url!);
                              },
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.notification,
    required this.isUnread,
    required this.onTap,
    this.onOpenUrl,
  });

  final AppNotification notification;
  final bool isUnread;
  final VoidCallback onTap;
  final VoidCallback? onOpenUrl;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, tint) = switch (notification.type) {
      AppNotificationType.update => (
        Icons.system_update_alt_rounded,
        const Color(0xFF0F766E),
      ),
      AppNotificationType.warning => (
        Icons.warning_amber_rounded,
        const Color(0xFFD97706),
      ),
      AppNotificationType.announcement => (
        Icons.campaign_rounded,
        const Color(0xFF1D4ED8),
      ),
      AppNotificationType.info => (
        Icons.notifications_active_outlined,
        scheme.primary,
      ),
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: isUnread
            ? BorderSide(color: scheme.secondary.withValues(alpha: .65), width: 1.2)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    backgroundColor: tint.withValues(alpha: .12),
                    child: Icon(icon, color: tint),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                notification.title,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      fontWeight: isUnread
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                    ),
                              ),
                            ),
                            if (isUnread)
                              Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: scheme.secondary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                        if (notification.createdAt != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            _formatDate(notification.createdAt!),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                notification.body,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(height: 1.55),
              ),
              if (onOpenUrl != null) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: onOpenUrl,
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('فتح الرابط'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.year}-$month-$day  $hour:$minute';
  }
}
