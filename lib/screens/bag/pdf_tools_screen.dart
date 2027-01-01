import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../config/app_config.dart';
import '../../models/bag_document.dart';
import '../../services/bag_pdf_service.dart';
import '../../services/bag_storage_service.dart';

class PdfToolsScreen extends StatefulWidget {
  const PdfToolsScreen({super.key});

  @override
  State<PdfToolsScreen> createState() => _PdfToolsScreenState();
}

class _PdfToolsScreenState extends State<PdfToolsScreen> {
  final ImagePicker _imagePicker = ImagePicker();
  bool _busy = false;
  String? _busyMessage;

  Future<void> _runTask(String label, Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _busyMessage = label;
    });
    try {
      await task();
    } catch (error) {
      if (!mounted) return;
      final message = error is FormatException
          ? error.message
          : 'تعذّر إتمام العملية. تأكد من صلاحية الملفات المحددة.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyMessage = null;
        });
      }
    }
  }

  Future<void> _imagesToPdf() async {
    await _runTask('جارٍ تحويل الصور إلى PDF...', () async {
      final picked = await _imagePicker.pickMultiImage(imageQuality: 90);
      if (picked.isEmpty) return;
      final bytes = await BagPdfService.createPdfFromImagePaths(
        picked.map((x) => x.path).toList(),
      );
      final now = DateTime.now();
      await BagStorageService.instance.saveFromBytes(
        bytes: bytes,
        extension: 'pdf',
        title:
            'صور PDF ${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
        type: BagDocumentType.pdf,
        thumbnailPath: picked.first.path,
        pageCount: picked.length,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تم إنشاء ملف PDF من ${picked.length} صورة بنجاح.'),
        ),
      );
    });
  }

  Future<void> _mergePdfs() async {
    await _runTask('جارٍ دمج ملفات PDF...', () async {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      final paths = picked.map((f) => f.path).whereType<String>().toList();
      if (paths.isEmpty) return;
      if (paths.length < 2) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('اختر ملفَّي PDF على الأقل للدمج.')),
          );
        }
        return;
      }
      final result = await BagPdfService.mergePdfs(paths);
      final now = DateTime.now();
      await BagStorageService.instance.saveFromBytes(
        bytes: result.bytes,
        extension: 'pdf',
        title:
            'PDF مدمج ${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
        type: BagDocumentType.pdf,
        pageCount: result.pageCount,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم دمج ${paths.length} ملفات في PDF واحد (${result.pageCount} صفحة).',
          ),
        ),
      );
    });
  }

  Future<void> _splitPdf() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    final path = picked?.path;
    if (path == null) return;

    final totalPages = await BagPdfService.getPdfPageCount(path);
    if (!mounted) return;
    final startController = TextEditingController(text: '1');
    final endController = TextEditingController(text: '$totalPages');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('تقسيم PDF ($totalPages صفحة)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('حدد نطاق الصفحات المطلوب استخراجها:'),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: startController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'من صفحة',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: endController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'إلى صفحة',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('استخراج وحفظ'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final start = int.tryParse(startController.text.trim()) ?? 1;
    final end = int.tryParse(endController.text.trim()) ?? totalPages;

    await _runTask('جارٍ تقسيم ملف PDF...', () async {
      final result = await BagPdfService.splitPdf(
        pdfPath: path,
        startPage: start,
        endPage: end,
      );
      await BagStorageService.instance.saveFromBytes(
        bytes: result.bytes,
        extension: 'pdf',
        title: 'صفحات $start-$end من PDF',
        type: BagDocumentType.pdf,
        pageCount: result.pageCount,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم استخراج ${result.pageCount} صفحة وحفظها في الحقيبة.',
          ),
        ),
      );
    });
  }

  Future<void> _extractPdfText() async {
    await _runTask('جارٍ استخراج النص من PDF...', () async {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
      );
      final path = picked?.path;
      if (path == null) return;
      final text = await BagPdfService.extractTextFromPdf(path);
      if (!mounted) return;
      if (text.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'هذا الملف مصوّر ولا يحتوي نصاً قابلاً للنسخ. استخدم «استخراج النص (OCR)».',
            ),
          ),
        );
        return;
      }
      if (!mounted) return;
      final outerMessenger = ScaffoldMessenger.of(context);
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (context) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.92,
          builder: (context, controller) => Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'النص المستخرج من PDF',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: SingleChildScrollView(
                    controller: controller,
                    child: SelectableText(
                      text,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: text));
                          Navigator.of(context).pop();
                          outerMessenger.showSnackBar(
                            const SnackBar(content: Text('تم نسخ النص.')),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded),
                        label: const Text('نسخ'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () async {
                          await BagStorageService.instance.saveTextDocument(
                            text: text,
                            title: 'نص من PDF',
                            type: BagDocumentType.ocr,
                          );
                          if (!context.mounted) return;
                          Navigator.of(context).pop();
                          outerMessenger.showSnackBar(
                            const SnackBar(
                              content: Text('تم حفظ النص في الحقيبة.'),
                            ),
                          );
                        },
                        icon: const Icon(Icons.save_outlined),
                        label: const Text('حفظ في الحقيبة'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('أدوات PDF')),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
            children: [
              _PdfToolCard(
                icon: Icons.collections_outlined,
                color: const Color(0xFF0284C7),
                background: const Color(0xFFE8F3FC),
                title: 'تحويل الصور إلى PDF',
                subtitle: 'اختر عدة صور لجمعها في ملف PDF واحد',
                onTap: _imagesToPdf,
              ),
              const SizedBox(height: 12),
              _PdfToolCard(
                icon: Icons.merge_type_rounded,
                color: const Color(0xFFDC2626),
                background: const Color(0xFFFDECEC),
                title: 'دمج ملفات PDF',
                subtitle: 'ادمج ملفين أو أكثر في ملف PDF واحد مرتّب',
                onTap: _mergePdfs,
              ),
              const SizedBox(height: 12),
              _PdfToolCard(
                icon: Icons.content_cut_rounded,
                color: const Color(0xFF7C3AED),
                background: const Color(0xFFF3ECFE),
                title: 'تقسيم PDF / استخراج صفحات',
                subtitle: 'اختر نطاق صفحات معيّن لحفظه كملف مستقل',
                onTap: _splitPdf,
              ),
              const SizedBox(height: 12),
              _PdfToolCard(
                icon: Icons.text_snippet_outlined,
                color: const Color(0xFF059669),
                background: const Color(0xFFE7F7F0),
                title: 'استخراج النص من PDF',
                subtitle: 'قراءة ونسخ النص من ملفات PDF النصية',
                onTap: _extractPdfText,
              ),
              const SizedBox(height: 24),
              Text(
                'ملفات PDF المحفوظة',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 10),
              ValueListenableBuilder<List<BagDocument>>(
                valueListenable: BagStorageService.instance.documentsNotifier,
                builder: (context, docs, _) {
                  final pdfs = docs.where((d) => d.isPdf).toList();
                  if (pdfs.isEmpty) {
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          'لا توجد ملفات PDF محفوظة بعد.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    );
                  }
                  return Column(
                    children: pdfs.map((doc) {
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          leading: Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFDECEC),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.picture_as_pdf_rounded,
                              color: Color(0xFFDC2626),
                            ),
                          ),
                          title: Text(
                            doc.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${doc.pageCount} صفحة • ${doc.formattedSize}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          trailing: IconButton(
                            tooltip: 'مشاركة',
                            onPressed: () =>
                                BagStorageService.instance.shareDocument(doc),
                            icon: const Icon(Icons.share_outlined),
                          ),
                          onTap: () =>
                              BagStorageService.instance.openDocument(doc),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
          if (_busy)
            ColoredBox(
              color: Colors.black38,
              child: Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 14),
                        Text(
                          _busyMessage ?? 'جارٍ التنفيذ...',
                          style: const TextStyle(
                            fontFamily: AppConfig.fontFamily,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PdfToolCard extends StatelessWidget {
  const _PdfToolCard({
    required this.icon,
    required this.color,
    required this.background,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: color, size: 25),
        ),
        title: Text(title, style: Theme.of(context).textTheme.titleSmall),
        subtitle: Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
        trailing: const Icon(
          Icons.chevron_left_rounded,
          color: Color(0xFF94A3B8),
        ),
        onTap: onTap,
      ),
    );
  }
}
