import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../services/notification_service.dart';

enum _NotificationFilter { all, unread, updates }

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final NotificationService _service = NotificationService.instance;
  _NotificationFilter _filter = _NotificationFilter.all;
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
        final message = error is FormatException
            ? error.message
            : 'تعذّر جلب الإشعارات حالياً. تحقق من اتصال الإنترنت وحاول مرة أخرى.';
        setState(() => _error = message);
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _markAllAsRead() async {
    await _service.markAllAsRead();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تحديد جميع الإشعارات كمقروءة.')),
    );
  }

  Future<void> _deleteNotification(AppNotification notification) async {
    await _service.deleteNotification(notification.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم حذف الإشعار.')),
    );
  }

  Future<void> _confirmDeleteAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف جميع الإشعارات؟'),
        content: const Text(
          'سيتم مسح جميع الإشعارات الحالية من هذا الجهاز.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('حذف الكل'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _service.deleteAllNotifications();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم حذف جميع الإشعارات.')),
    );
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

  Future<void> _showDetails(AppNotification notification) async {
    await _service.markAsRead(notification.id);
    if (!mounted) return;
    final meta = _typeMeta(notification.type, Theme.of(context).colorScheme);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: meta.tint.withValues(alpha: .12),
                    child: Icon(meta.icon, color: meta.tint, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _TypePill(label: meta.label, color: meta.tint),
                        if (notification.createdAt != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            _formatFullDate(notification.createdAt!),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                notification.title,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              Text(
                notification.body,
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(height: 1.65),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  if (notification.url != null) ...[
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          _openUrl(notification.url!);
                        },
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: const Text('فتح الرابط'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('إغلاق'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: 'حذف الإشعار',
                    color: const Color(0xFFDC2626),
                    onPressed: () {
                      Navigator.of(context).pop();
                      _deleteNotification(notification);
                    },
                    icon: const Icon(Icons.delete_outline_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<AppNotification> _applyFilter(
    List<AppNotification> items,
    Set<String> readIds,
  ) {
    return switch (_filter) {
      _NotificationFilter.all => items,
      _NotificationFilter.unread =>
        items.where((item) => !readIds.contains(item.id)).toList(),
      _NotificationFilter.updates =>
        items
            .where((item) => item.type == AppNotificationType.update)
            .toList(),
    };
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
              return TextButton.icon(
                onPressed: _markAllAsRead,
                icon: const Icon(Icons.done_all_rounded, size: 18),
                label: const Text('قراءة الكل'),
              );
            },
          ),
          ValueListenableBuilder<List<AppNotification>>(
            valueListenable: _service.notificationsNotifier,
            builder: (context, items, _) {
              if (items.isEmpty) return const SizedBox.shrink();
              return IconButton(
                tooltip: 'حذف الإشعارات',
                color: const Color(0xFFDC2626),
                onPressed: _confirmDeleteAll,
                icon: const Icon(Icons.delete_outline_rounded),
              );
            },
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: IconButton(
              tooltip: 'تحديث',
              onPressed: _loading ? null : () => _refresh(manual: true),
              icon: const Icon(Icons.refresh_rounded),
            ),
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
                final unreadCount = items
                    .where((item) => !readIds.contains(item.id))
                    .length;
                final filtered = _applyFilter(items, readIds);

                if (_loading && items.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }

                return ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                  children: [
                    _SummaryBanner(
                      total: items.length,
                      unread: unreadCount,
                      lastCheckedAtNotifier: _service.lastCheckedAtNotifier,
                    ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ChoiceChip(
                            label: Text('الكل (${items.length})'),
                            selected: _filter == _NotificationFilter.all,
                            onSelected: (_) => setState(
                              () => _filter = _NotificationFilter.all,
                            ),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: Text('غير المقروءة ($unreadCount)'),
                            selected: _filter == _NotificationFilter.unread,
                            onSelected: (_) => setState(
                              () => _filter = _NotificationFilter.unread,
                            ),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: const Text('التحديثات'),
                            selected: _filter == _NotificationFilter.updates,
                            onSelected: (_) => setState(
                              () => _filter = _NotificationFilter.updates,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: ClipRRect(
                          borderRadius: BorderRadius.all(Radius.circular(4)),
                          child: LinearProgressIndicator(minHeight: 3),
                        ),
                      ),
                    if (_error != null)
                      Card(
                        color: const Color(0xFFFEF2F2),
                        margin: const EdgeInsets.only(bottom: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: const BorderSide(color: Color(0xFFFECACA)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.cloud_off_rounded,
                                color: Color(0xFFDC2626),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _error!,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: const Color(0xFF991B1B)),
                                ),
                              ),
                              TextButton(
                                onPressed: () => _refresh(manual: true),
                                child: const Text('إعادة'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (filtered.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 52,
                        ),
                        child: Column(
                          children: [
                            Container(
                              width: 76,
                              height: 76,
                              decoration: const BoxDecoration(
                                color: Color(0xFFEEF2F7),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                _error != null
                                    ? Icons.cloud_off_rounded
                                    : Icons.notifications_none_rounded,
                                size: 36,
                                color: const Color(0xFF64748B),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              items.isEmpty
                                  ? (_error != null
                                        ? 'تعذّر جلب الإشعارات'
                                        : 'لا توجد إشعارات حالياً')
                                  : 'لا توجد إشعارات مطابقة للتصفية',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              items.isEmpty
                                  ? 'ستظهر هنا الإشعارات والأخبار الجديدة عند توفرها.'
                                  : 'جرّب اختيار تبويب آخر لعرض بقية الإشعارات.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: const Color(0xFF64748B)),
                            ),
                            const SizedBox(height: 18),
                            FilledButton.icon(
                              onPressed: () {
                                if (items.isNotEmpty) {
                                  setState(
                                    () => _filter = _NotificationFilter.all,
                                  );
                                } else {
                                  _refresh(manual: true);
                                }
                              },
                              icon: Icon(
                                items.isNotEmpty
                                    ? Icons.filter_alt_off_rounded
                                    : Icons.refresh_rounded,
                                size: 18,
                              ),
                              label: Text(
                                items.isNotEmpty
                                    ? 'عرض الكل'
                                    : 'إعادة المحاولة',
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      ...filtered.map(
                        (item) => _NotificationCard(
                          notification: item,
                          isUnread: !readIds.contains(item.id),
                          onTap: () => _showDetails(item),
                          onDelete: () => _deleteNotification(item),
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

class _SummaryBanner extends StatelessWidget {
  const _SummaryBanner({
    required this.total,
    required this.unread,
    required this.lastCheckedAtNotifier,
  });

  final int total;
  final int unread;
  final ValueNotifier<DateTime?> lastCheckedAtNotifier;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppConfig.primaryColor, AppConfig.headerGradientMidColor],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              unread > 0
                  ? Icons.notifications_active_rounded
                  : Icons.notifications_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  unread > 0
                      ? 'لديك $unread إشعار غير مقروء'
                      : 'كل الإشعارات مقروءة',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 3),
                ValueListenableBuilder<DateTime?>(
                  valueListenable: lastCheckedAtNotifier,
                  builder: (context, date, _) => Text(
                    date == null
                        ? 'إجمالي الإشعارات: $total • لم يتم الفحص بعد'
                        : 'إجمالي: $total • آخر فحص: ${_formatRelativeDate(date)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Colors.white.withValues(alpha: .86),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.notification,
    required this.isUnread,
    required this.onTap,
    required this.onDelete,
    this.onOpenUrl,
  });

  final AppNotification notification;
  final bool isUnread;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback? onOpenUrl;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final meta = _typeMeta(notification.type, scheme);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: isUnread ? const Color(0xFFF0FDFA) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isUnread ? const Color(0xFF5EEAD4) : const Color(0xFFE4E9F1),
          width: isUnread ? 1.2 : 1,
        ),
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
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: meta.tint.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(meta.icon, color: meta.tint, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _TypePill(label: meta.label, color: meta.tint),
                            const Spacer(),
                            if (notification.createdAt != null)
                              Text(
                                _formatRelativeDate(notification.createdAt!),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            if (isUnread) ...[
                              const SizedBox(width: 6),
                              Container(
                                width: 9,
                                height: 9,
                                decoration: const BoxDecoration(
                                  color: AppConfig.secondaryColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          notification.title,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                fontWeight: isUnread
                                    ? FontWeight.w800
                                    : FontWeight.w700,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                notification.body,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(height: 1.55),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (onOpenUrl != null)
                    TextButton.icon(
                      onPressed: onOpenUrl,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                      ),
                      icon: const Icon(Icons.open_in_new_rounded, size: 17),
                      label: const Text('فتح الرابط'),
                    ),
                  TextButton.icon(
                    onPressed: onDelete,
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFDC2626),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 17),
                    label: const Text('حذف'),
                  ),
                  const Spacer(),
                  Text(
                    'عرض التفاصيل',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppConfig.secondaryDarkColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.chevron_left_rounded,
                    size: 18,
                    color: AppConfig.secondaryDarkColor,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TypePill extends StatelessWidget {
  const _TypePill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: AppConfig.fontFamily,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

({IconData icon, Color tint, String label}) _typeMeta(
  AppNotificationType type,
  ColorScheme scheme,
) {
  return switch (type) {
    AppNotificationType.update => (
      icon: Icons.system_update_alt_rounded,
      tint: AppConfig.secondaryDarkColor,
      label: 'تحديث',
    ),
    AppNotificationType.warning => (
      icon: Icons.warning_amber_rounded,
      tint: const Color(0xFFD97706),
      label: 'تنبيه',
    ),
    AppNotificationType.announcement => (
      icon: Icons.campaign_rounded,
      tint: const Color(0xFF1D4ED8),
      label: 'إعلان',
    ),
    AppNotificationType.info => (
      icon: Icons.info_outline_rounded,
      tint: scheme.primary,
      label: 'معلومة',
    ),
  };
}

String _formatRelativeDate(DateTime date) {
  final local = date.toLocal();
  final diff = DateTime.now().difference(local);
  if (diff.isNegative) return _formatFullDate(local);
  if (diff.inMinutes < 1) return 'الآن';
  if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} د';
  if (diff.inHours < 24) return 'منذ ${diff.inHours} س';
  if (diff.inDays == 1) return 'أمس';
  if (diff.inDays < 7) return 'منذ ${diff.inDays} أيام';
  return _formatFullDate(local);
}

String _formatFullDate(DateTime date) {
  final local = date.toLocal();
  final month = local.month.toString().padLeft(2, '0');
  final day = local.day.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '${local.year}-$month-$day  $hour:$minute';
}
