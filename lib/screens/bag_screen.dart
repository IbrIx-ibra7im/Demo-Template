import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../config/app_config.dart';
import '../models/bag_document.dart';
import '../services/bag_pdf_service.dart';
import '../services/bag_storage_service.dart';
import 'bag/documents_list_screen.dart';
import 'bag/id_card_screen.dart';
import 'bag/ocr_screen.dart';
import 'bag/pdf_tools_screen.dart';
import 'bag/scan_preview_screen.dart';
import 'bag/sign_redact_screen.dart';
import 'bag/translator_screen.dart';

class BagScreen extends StatefulWidget {
  const BagScreen({super.key});

  @override
  State<BagScreen> createState() => _BagScreenState();
}

class _BagScreenState extends State<BagScreen> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _searchController = TextEditingController();
  final BagStorageService _storage = BagStorageService.instance;

  @override
  void initState() {
    super.initState();
    unawaited(_storage.initialize());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _singleScan() async {
    try {
      final photo = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 92,
      );
      if (photo == null || !mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ScanPreviewScreen(
            initialPaths: [photo.path],
            multiPage: false,
          ),
        ),
      );
    } catch (_) {
      _showMessage('تعذّر فتح الكاميرا. تحقق من صلاحية الكاميرا.');
    }
  }

  Future<void> _multiScan() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'مسح متعدد الصفحات',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('البدء بالتصوير بالكاميرا'),
                onTap: () => Navigator.of(context).pop('camera'),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('اختيار عدة صور من المعرض'),
                onTap: () => Navigator.of(context).pop('gallery'),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    try {
      List<String> paths = const [];
      if (choice == 'camera') {
        final photo = await _picker.pickImage(
          source: ImageSource.camera,
          imageQuality: 92,
        );
        if (photo != null) paths = [photo.path];
      } else {
        final picked = await _picker.pickMultiImage(imageQuality: 92);
        paths = picked.map((x) => x.path).toList();
      }
      if (paths.isEmpty || !mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ScanPreviewScreen(
            initialPaths: paths,
            multiPage: true,
          ),
        ),
      );
    } catch (_) {
      _showMessage('تعذّر التقاط أو اختيار الصور.');
    }
  }

  void _openIdCard() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const IdCardScreen()),
    );
  }

  Future<void> _openSignRedact() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'توقيع وطمس مستند',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('تصوير مستند جديد'),
                onTap: () => Navigator.of(context).pop('camera'),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('اختيار صورة من المعرض'),
                onTap: () => Navigator.of(context).pop('gallery'),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    try {
      final picked = await _picker.pickImage(
        source:
            choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
        imageQuality: 92,
      );
      if (picked == null || !mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SignRedactScreen(imagePath: picked.path),
        ),
      );
    } catch (_) {
      _showMessage('تعذّر فتح الصورة للتوقيع.');
    }
  }

  void _openPdfTools() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const PdfToolsScreen()),
    );
  }

  Future<void> _importImages() async {
    try {
      final picked = await _picker.pickMultiImage(imageQuality: 92);
      if (picked.isEmpty) return;
      if (picked.length == 1) {
        final file = picked.first;
        await _storage.saveFromFile(
          sourcePath: file.path,
          title: _stripExtension(file.name, 'صورة مستوردة'),
          type: BagDocumentType.image,
        );
        _showMessage('تم استيراد الصورة إلى الحقيبة.');
        return;
      }

      if (!mounted) return;
      final asPdf = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('تم اختيار ${picked.length} صور'),
          content: const Text(
            'هل تريد دمجها في ملف PDF واحد أم حفظها كصور منفصلة؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('صور منفصلة'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('ملف PDF واحد'),
            ),
          ],
        ),
      );
      if (asPdf == null) return;
      if (asPdf) {
        final bytes = await BagPdfService.createPdfFromImagePaths(
          picked.map((x) => x.path).toList(),
        );
        final now = DateTime.now();
        await _storage.saveFromBytes(
          bytes: bytes,
          extension: 'pdf',
          title:
              'صور مستوردة ${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
          type: BagDocumentType.pdf,
          thumbnailPath: picked.first.path,
          pageCount: picked.length,
        );
        _showMessage('تم حفظ ${picked.length} صور كملف PDF.');
      } else {
        for (final file in picked) {
          await _storage.saveFromFile(
            sourcePath: file.path,
            title: _stripExtension(file.name, 'صورة مستوردة'),
            type: BagDocumentType.image,
          );
        }
        _showMessage('تم استيراد ${picked.length} صور إلى الحقيبة.');
      }
    } catch (_) {
      _showMessage('تعذّر استيراد الصور.');
    }
  }

  Future<void> _importFiles() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'png', 'jpg', 'jpeg', 'webp', 'txt'],
      );
      if (files.isEmpty) return;
      var count = 0;
      for (final file in files) {
        final path = file.path;
        if (path == null) continue;
        final ext = (file.extension ?? '').toLowerCase();
        final type = ext == 'pdf'
            ? BagDocumentType.pdf
            : const {'png', 'jpg', 'jpeg', 'webp'}.contains(ext)
                ? BagDocumentType.image
                : BagDocumentType.file;
        var pageCount = 1;
        if (ext == 'pdf') {
          try {
            pageCount = await BagPdfService.getPdfPageCount(path);
          } catch (_) {
            pageCount = 1;
          }
        }
        await _storage.saveFromFile(
          sourcePath: path,
          title: _stripExtension(file.name, 'ملف مستورد'),
          type: type,
          pageCount: pageCount,
          preferredExtension: ext.isEmpty ? null : ext,
        );
        count++;
      }
      if (count > 0) {
        _showMessage('تم استيراد $count ملف إلى الحقيبة.');
      }
    } catch (_) {
      _showMessage('تعذّر استيراد الملفات.');
    }
  }

  void _openOcr() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const OcrScreen()),
    );
  }

  void _openTranslator({ImageSource? imageSource}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TranslatorScreen(initialImageSource: imageSource),
      ),
    );
  }

  void _openAllDocuments() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DocumentsListScreen(
          initialQuery: _searchController.text.trim(),
        ),
      ),
    );
  }

  void _showStorageSheet({required bool isBadge}) {
    final docs = _storage.documentsNotifier.value;
    final counts = <BagDocumentType, int>{};
    for (final doc in docs) {
      counts[doc.type] = (counts[doc.type] ?? 0) + 1;
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    isBadge
                        ? Icons.workspace_premium_rounded
                        : Icons.cloud_done_rounded,
                    color: isBadge
                        ? const Color(0xFFD97706)
                        : const Color(0xFF2563EB),
                    size: 26,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    isBadge ? 'إحصائيات الحقيبة' : 'تخزين المستندات المحلي',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppConfig.borderColor),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _StatPill(
                      label: 'المستندات',
                      value: '${docs.length}',
                    ),
                    _StatPill(
                      label: 'المساحة المستخدمة',
                      value: _storage.formattedTotalSize,
                    ),
                  ],
                ),
              ),
              if (counts.isNotEmpty) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: counts.entries
                      .map(
                        (e) => Chip(
                          label: Text('${e.key.label}: ${e.value}'),
                        ),
                      )
                      .toList(),
                ),
              ] else ...[
                const SizedBox(height: 12),
                Text(
                  'جميع مستنداتك محفوظة بأمان على جهازك ويمكنك مشاركتها أو تصديرها كـ PDF في أي وقت.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _stripExtension(String name, String fallback) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return fallback;
    final dot = trimmed.lastIndexOf('.');
    if (dot <= 0) return trimmed;
    return trimmed.substring(0, dot);
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tools = <_BagToolItem>[
      _BagToolItem(
        label: 'مسح ضوئي',
        icon: Icons.document_scanner_outlined,
        iconColor: const Color(0xFF0D9488),
        bgColor: const Color(0xFFE6F7F5),
        onTap: _singleScan,
      ),
      _BagToolItem(
        label: 'مسح متعدد',
        icon: Icons.photo_library_outlined,
        iconColor: const Color(0xFF0284C7),
        bgColor: const Color(0xFFE8F3FC),
        onTap: _multiScan,
      ),
      _BagToolItem(
        label: 'بطاقة ID',
        icon: Icons.badge_outlined,
        iconColor: const Color(0xFF0891B2),
        bgColor: const Color(0xFFE5F6FA),
        onTap: _openIdCard,
      ),
      _BagToolItem(
        label: 'توقيع وطمس',
        icon: Icons.draw_outlined,
        iconColor: const Color(0xFF7C3AED),
        bgColor: const Color(0xFFF3ECFE),
        onTap: _openSignRedact,
      ),
      _BagToolItem(
        label: 'أدوات PDF',
        icon: Icons.picture_as_pdf_rounded,
        iconColor: const Color(0xFFDC2626),
        bgColor: const Color(0xFFFDECEC),
        onTap: _openPdfTools,
      ),
      _BagToolItem(
        label: 'استيراد صور',
        icon: Icons.image_outlined,
        iconColor: const Color(0xFF2563EB),
        bgColor: const Color(0xFFEBF1FE),
        onTap: _importImages,
      ),
      _BagToolItem(
        label: 'استيراد ملفات',
        icon: Icons.drive_folder_upload_rounded,
        iconColor: const Color(0xFF4F46E5),
        bgColor: const Color(0xFFEEEDFD),
        onTap: _importFiles,
      ),
      _BagToolItem(
        label: 'استخراج النص',
        icon: Icons.text_fields_rounded,
        iconColor: const Color(0xFF059669),
        bgColor: const Color(0xFFE7F7F0),
        onTap: _openOcr,
      ),
    ];

    return Stack(
      children: [
        SafeArea(
          bottom: false,
          child: ValueListenableBuilder<List<BagDocument>>(
            valueListenable: _storage.documentsNotifier,
            builder: (context, allDocs, _) {
              final query = _searchController.text;
              final filtered =
                  allDocs.where((doc) => doc.matchesQuery(query)).toList();
              final recent = filtered.take(6).toList();

              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 46,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: AppConfig.borderColor),
                          ),
                          child: TextField(
                            controller: _searchController,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              hintText: 'بحث في المستندات...',
                              hintStyle: TextStyle(
                                fontFamily: AppConfig.fontFamily,
                                fontSize: 14,
                                color: Color(0xFF94A3B8),
                              ),
                              prefixIcon: Icon(
                                Icons.search_rounded,
                                color: Color(0xFF475569),
                              ),
                              border: InputBorder.none,
                              contentPadding:
                                  EdgeInsets.symmetric(vertical: 11),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      IconButton(
                        tooltip: 'التخزين المحلي',
                        onPressed: () => _showStorageSheet(isBadge: false),
                        icon: const Icon(
                          Icons.cloud_rounded,
                          color: Color(0xFF3B82F6),
                          size: 28,
                        ),
                      ),
                      const SizedBox(width: 2),
                      InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => _showStorageSheet(isBadge: true),
                        child: Container(
                          width: 42,
                          height: 42,
                          decoration: const BoxDecoration(
                            color: Color(0xFFFEF3C7),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.workspace_premium_rounded,
                            color: Color(0xFFD97706),
                            size: 23,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AppConfig.borderColor),
                    ),
                    child: GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: tools.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 8,
                        childAspectRatio: 1.12,
                      ),
                      itemBuilder: (context, index) =>
                          _BagToolTile(item: tools[index]),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _TranslatorCard(
                    onCameraTranslate: () =>
                        _openTranslator(imageSource: ImageSource.camera),
                    onImageTranslate: () =>
                        _openTranslator(imageSource: ImageSource.gallery),
                    onTextTranslate: () => _openTranslator(),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Text(
                        'الأخيرة',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE2E8F0),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${filtered.length}',
                          style: const TextStyle(
                            fontFamily: AppConfig.fontFamily,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: _openAllDocuments,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'عرض الكل',
                              style: TextStyle(
                                fontFamily: AppConfig.fontFamily,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF475569),
                              ),
                            ),
                            SizedBox(width: 2),
                            Icon(
                              Icons.chevron_left_rounded,
                              size: 18,
                              color: Color(0xFF475569),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (recent.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.folder_open_rounded,
                              size: 38,
                              color: Color(0xFF94A3B8),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              query.trim().isNotEmpty
                                  ? 'لا توجد مستندات مطابقة للبحث'
                                  : 'لا توجد مستندات محفوظة بعد',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'استخدم الأدوات أعلاه أو زر الكاميرا لبدء المسح.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    ...recent.map((doc) => _RecentDocCard(doc: doc)),
                ],
              );
            },
          ),
        ),
        Positioned(
          bottom: 16,
          left: 18,
          child: FloatingActionButton(
            heroTag: 'bag_quick_camera',
            tooltip: 'مسح سريع بالكاميرا',
            backgroundColor: const Color(0xFF0D9488),
            foregroundColor: Colors.white,
            elevation: 4,
            shape: const CircleBorder(),
            onPressed: _singleScan,
            child: const Icon(Icons.camera_alt_rounded, size: 26),
          ),
        ),
      ],
    );
  }
}

class _BagToolItem {
  const _BagToolItem({
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.bgColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color iconColor;
  final Color bgColor;
  final VoidCallback onTap;
}

class _BagToolTile extends StatelessWidget {
  const _BagToolTile({required this.item});

  final _BagToolItem item;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: item.onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: item.bgColor,
              shape: BoxShape.circle,
            ),
            child: Icon(item.icon, color: item.iconColor, size: 26),
          ),
          const SizedBox(height: 8),
          Text(
            item.label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: AppConfig.fontFamily,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppConfig.primaryColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _TranslatorCard extends StatelessWidget {
  const _TranslatorCard({
    required this.onCameraTranslate,
    required this.onImageTranslate,
    required this.onTextTranslate,
  });

  final VoidCallback onCameraTranslate;
  final VoidCallback onImageTranslate;
  final VoidCallback onTextTranslate;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppConfig.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(
                  color: Color(0xFFF1ECFD),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.translate_rounded,
                  color: Color(0xFF5B4BDB),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'المترجم الفوري (إنجليزي ⇄ عربي)',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'ترجمة النصوص والصور والتصوير المباشر',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _TranslatorButton(
                  icon: Icons.camera_alt_outlined,
                  label: 'تصوير وترجمة',
                  background: const Color(0xFFE3ECF8),
                  foreground: const Color(0xFF1E293B),
                  onTap: onCameraTranslate,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TranslatorButton(
                  icon: Icons.image_search_outlined,
                  label: 'ترجمة صورة',
                  background: const Color(0xFFE6EDF8),
                  foreground: const Color(0xFF1E293B),
                  onTap: onImageTranslate,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _TranslatorButton(
                  icon: Icons.text_fields_rounded,
                  label: 'ترجمة نص',
                  background: const Color(0xFF5B4BDB),
                  foreground: Colors.white,
                  onTap: onTextTranslate,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TranslatorButton extends StatelessWidget {
  const _TranslatorButton({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: foreground, size: 17),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppConfig.fontFamily,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: foreground,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentDocCard extends StatelessWidget {
  const _RecentDocCard({required this.doc});

  final BagDocument doc;

  @override
  Widget build(BuildContext context) {
    final thumb = doc.thumbnailPath;
    final hasThumb = thumb != null && File(thumb).existsSync();
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: hasThumb
            ? ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(
                  File(thumb),
                  width: 44,
                  height: 44,
                  fit: BoxFit.cover,
                ),
              )
            : Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: doc.type.backgroundColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(doc.type.icon, color: doc.type.color, size: 22),
              ),
        title: Text(
          doc.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${doc.type.label} • ${doc.pageCount} ص • ${doc.formattedSize}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        trailing: IconButton(
          tooltip: 'مشاركة',
          onPressed: () => BagStorageService.instance.shareDocument(doc),
          icon: const Icon(Icons.share_outlined, size: 20),
        ),
        onTap: () => BagStorageService.instance.openDocument(doc),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppConfig.primaryColor,
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 2),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
