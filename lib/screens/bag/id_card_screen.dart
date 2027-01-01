import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../config/app_config.dart';
import '../../models/bag_document.dart';
import '../../services/bag_pdf_service.dart';
import '../../services/bag_storage_service.dart';

class IdCardScreen extends StatefulWidget {
  const IdCardScreen({super.key});

  @override
  State<IdCardScreen> createState() => _IdCardScreenState();
}

class _IdCardScreenState extends State<IdCardScreen> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _titleController = TextEditingController();
  String? _frontPath;
  String? _backPath;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _titleController.text =
        'بطاقة ID ${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _pickSide({required bool isFront}) async {
    final source = await showModalBottomSheet<ImageSource>(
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
                isFront ? 'تصوير الوجه الأمامي' : 'تصوير الوجه الخلفي',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 14),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('التقاط بالكاميرا'),
                onTap: () => Navigator.of(context).pop(ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('اختيار من المعرض'),
                onTap: () => Navigator.of(context).pop(ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null) return;
    try {
      final picked = await _picker.pickImage(source: source, imageQuality: 92);
      if (picked != null && mounted) {
        setState(() {
          if (isFront) {
            _frontPath = picked.path;
          } else {
            _backPath = picked.path;
          }
        });
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر التقاط أو اختيار الصورة.')),
      );
    }
  }

  Future<void> _saveCombined({required bool asPdf}) async {
    final front = _frontPath;
    final back = _backPath;
    if (front == null || back == null || _saving) return;

    setState(() => _saving = true);
    try {
      final title = _titleController.text.trim().isEmpty
          ? 'بطاقة ID'
          : _titleController.text.trim();
      final combinedBytes = await BagPdfService.composeIdCardImage(
        frontPath: front,
        backPath: back,
      );

      if (asPdf) {
        final frontBytes =
            await BagPdfService.applyScanFilter(front, ScanFilter.enhanced);
        final backBytes =
            await BagPdfService.applyScanFilter(back, ScanFilter.enhanced);
        final pdfBytes = await BagPdfService.createIdCardPdf(
          frontBytes: frontBytes,
          backBytes: backBytes,
          title: title,
        );
        final thumbPath = await BagStorageService.instance.createFilePath('png');
        final thumbFile = File(thumbPath);
        await thumbFile.writeAsBytes(combinedBytes, flush: true);

        await BagStorageService.instance.saveFromBytes(
          bytes: pdfBytes,
          extension: 'pdf',
          title: title,
          type: BagDocumentType.idCard,
          thumbnailPath: thumbPath,
          pageCount: 1,
        );
        if (await thumbFile.exists()) await thumbFile.delete();
      } else {
        await BagStorageService.instance.saveFromBytes(
          bytes: combinedBytes,
          extension: 'png',
          title: title,
          type: BagDocumentType.idCard,
          pageCount: 1,
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            asPdf
                ? 'تم دمج البطاقة وحفظها كملف PDF.'
                : 'تم دمج البطاقة وحفظها كصورة.',
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر دمج وجهَي البطاقة.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _frontPath != null && _backPath != null;
    return Scaffold(
      appBar: AppBar(title: const Text('مسح بطاقة ID')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          TextField(
            controller: _titleController,
            decoration: InputDecoration(
              labelText: 'اسم البطاقة',
              prefixIcon: const Icon(Icons.badge_outlined),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppConfig.borderColor),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppConfig.borderColor),
              ),
            ),
          ),
          const SizedBox(height: 18),
          _IdSideCard(
            title: 'الوجه الأمامي',
            subtitle: 'اضغط لالتقاط أو اختيار الوجه الأمامي للبطاقة',
            imagePath: _frontPath,
            onTap: () => _pickSide(isFront: true),
          ),
          const SizedBox(height: 14),
          _IdSideCard(
            title: 'الوجه الخلفي',
            subtitle: 'اضغط لالتقاط أو اختيار الوجه الخلفي للبطاقة',
            imagePath: _backPath,
            onTap: () => _pickSide(isFront: false),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: ready && !_saving
                      ? () => _saveCombined(asPdf: false)
                      : null,
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('حفظ كصورة'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: ready && !_saving
                      ? () => _saveCombined(asPdf: true)
                      : null,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.picture_as_pdf_rounded),
                  label: Text(_saving ? 'جارٍ الدمج...' : 'حفظ PDF'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _IdSideCard extends StatelessWidget {
  const _IdSideCard({
    required this.title,
    required this.subtitle,
    required this.imagePath,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String? imagePath;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 190,
              color: const Color(0xFFF1F5F9),
              child: imagePath == null
                  ? Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 58,
                          height: 58,
                          decoration: const BoxDecoration(
                            color: Color(0xFFE5F6FA),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.add_a_photo_outlined,
                            color: Color(0xFF0891B2),
                            size: 28,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          title,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    )
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.file(File(imagePath!), fit: BoxFit.contain),
                        Positioned(
                          bottom: 10,
                          left: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text(
                              'تغيير الصورة',
                              style: TextStyle(
                                fontFamily: AppConfig.fontFamily,
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
