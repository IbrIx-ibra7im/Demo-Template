import 'dart:io';

import 'package:flutter/material.dart';

import '../../config/app_config.dart';
import '../../models/bag_document.dart';
import '../../services/bag_storage_service.dart';
import 'sign_redact_screen.dart';

class DocumentsListScreen extends StatefulWidget {
  const DocumentsListScreen({super.key, this.initialQuery = ''});

  final String initialQuery;

  @override
  State<DocumentsListScreen> createState() => _DocumentsListScreenState();
}

class _DocumentsListScreenState extends State<DocumentsListScreen> {
  late final TextEditingController _searchController;
  BagDocumentType? _selectedType;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.initialQuery);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _rename(BagDocument doc) async {
    final controller = TextEditingController(text: doc.title);
    final newName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إعادة تسمية المستند'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'الاسم الجديد',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (newName != null && newName.isNotEmpty) {
      await BagStorageService.instance.renameDocument(doc.id, newName);
    }
  }

  Future<void> _confirmDelete(BagDocument doc) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف المستند؟'),
        content: Text('سيتم حذف «${doc.title}» من الجهاز نهائياً.'),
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
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await BagStorageService.instance.deleteDocument(doc);
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text;
    return Scaffold(
      appBar: AppBar(title: const Text('جميع المستندات')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'بحث في المستندات...',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: const BorderSide(color: AppConfig.borderColor),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: const BorderSide(color: AppConfig.borderColor),
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('الكل'),
                  selected: _selectedType == null,
                  onSelected: (_) => setState(() => _selectedType = null),
                ),
                const SizedBox(width: 8),
                ...BagDocumentType.values.map(
                  (type) => Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      label: Text(type.label),
                      selected: _selectedType == type,
                      onSelected: (_) => setState(() => _selectedType = type),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ValueListenableBuilder<List<BagDocument>>(
              valueListenable: BagStorageService.instance.documentsNotifier,
              builder: (context, allDocs, _) {
                final filtered = allDocs.where((doc) {
                  if (_selectedType != null && doc.type != _selectedType) {
                    return false;
                  }
                  return doc.matchesQuery(query);
                }).toList();

                if (filtered.isEmpty) {
                  return Center(
                    child: Text(
                      allDocs.isEmpty
                          ? 'لا توجد مستندات محفوظة في الحقيبة بعد.'
                          : 'لا توجد نتائج مطابقة لبحثك.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: const Color(0xFF64748B),
                          ),
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final doc = filtered[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        leading: _DocThumbnail(doc: doc),
                        title: Text(
                          doc.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${doc.type.label} • ${doc.formattedSize} • ${_formatDate(doc.createdAt)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        onTap: () =>
                            BagStorageService.instance.openDocument(doc),
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) {
                            switch (value) {
                              case 'open':
                                BagStorageService.instance.openDocument(doc);
                              case 'share':
                                BagStorageService.instance.shareDocument(doc);
                              case 'sign':
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => SignRedactScreen(
                                      imagePath: doc.filePath,
                                      initialTitle: '${doc.title} (موقّع)',
                                    ),
                                  ),
                                );
                              case 'rename':
                                _rename(doc);
                              case 'delete':
                                _confirmDelete(doc);
                            }
                          },
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                              value: 'open',
                              child: Text('فتح'),
                            ),
                            const PopupMenuItem(
                              value: 'share',
                              child: Text('مشاركة'),
                            ),
                            if (doc.isImage)
                              const PopupMenuItem(
                                value: 'sign',
                                child: Text('توقيع وطمس'),
                              ),
                            const PopupMenuItem(
                              value: 'rename',
                              child: Text('إعادة تسمية'),
                            ),
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text(
                                'حذف',
                                style: TextStyle(color: Color(0xFFDC2626)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _DocThumbnail extends StatelessWidget {
  const _DocThumbnail({required this.doc});

  final BagDocument doc;

  @override
  Widget build(BuildContext context) {
    final thumb = doc.thumbnailPath;
    if (thumb != null && File(thumb).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.file(
          File(thumb),
          width: 44,
          height: 44,
          fit: BoxFit.cover,
        ),
      );
    }
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: doc.type.backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(doc.type.icon, color: doc.type.color, size: 22),
    );
  }
}

String _formatDate(DateTime date) {
  final d = date.toLocal();
  final month = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '${d.year}-$month-$day';
}
