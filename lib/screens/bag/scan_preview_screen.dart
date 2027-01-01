import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../config/app_config.dart';
import '../../models/bag_document.dart';
import '../../services/bag_pdf_service.dart';
import '../../services/bag_storage_service.dart';

class ScanPreviewScreen extends StatefulWidget {
  const ScanPreviewScreen({
    super.key,
    required this.initialPaths,
    required this.multiPage,
  });

  final List<String> initialPaths;
  final bool multiPage;

  @override
  State<ScanPreviewScreen> createState() => _ScanPreviewScreenState();
}

class _ScanPreviewScreenState extends State<ScanPreviewScreen> {
  final ImagePicker _picker = ImagePicker();
  late final TextEditingController _titleController;
  late final List<String> _pages;
  int _currentIndex = 0;
  ScanFilter _filter = ScanFilter.enhanced;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _pages = List<String>.from(widget.initialPaths);
    final now = DateTime.now();
    final dateTag =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    _titleController = TextEditingController(
      text: widget.multiPage ? 'مستند متعدد $dateTag' : 'مسح ضوئي $dateTag',
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _addPage({required bool fromCamera}) async {
    try {
      if (fromCamera) {
        final photo = await _picker.pickImage(
          source: ImageSource.camera,
          imageQuality: 92,
        );
        if (photo != null && mounted) {
          setState(() {
            _pages.add(photo.path);
            _currentIndex = _pages.length - 1;
          });
        }
      } else {
        final picked = await _picker.pickMultiImage(imageQuality: 92);
        if (picked.isNotEmpty && mounted) {
          setState(() {
            _pages.addAll(picked.map((x) => x.path));
            _currentIndex = _pages.length - 1;
          });
        }
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر التقاط أو اختيار الصورة.')),
      );
    }
  }

  void _removeCurrentPage() {
    if (_pages.length <= 1) return;
    setState(() {
      _pages.removeAt(_currentIndex);
      if (_currentIndex >= _pages.length) {
        _currentIndex = _pages.length - 1;
      }
    });
  }

  Future<void> _save({required bool asPdf}) async {
    if (_pages.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      final processed = <Uint8List>[];
      for (final path in _pages) {
        processed.add(await BagPdfService.applyScanFilter(path, _filter));
      }
      final title = _titleController.text.trim().isEmpty
          ? (widget.multiPage ? 'مسح متعدد' : 'مسح ضوئي')
          : _titleController.text.trim();
      final docType =
          widget.multiPage || _pages.length > 1
              ? BagDocumentType.multiScan
              : BagDocumentType.scan;

      final firstProcessedBytes = processed.first;
      final thumbPath = await BagStorageService.instance.createFilePath('png');
      final thumbFile = File(thumbPath);
      await thumbFile.writeAsBytes(firstProcessedBytes, flush: true);

      if (asPdf) {
        final pdfBytes = await BagPdfService.createPdfFromImageBytes(processed);
        await BagStorageService.instance.saveFromBytes(
          bytes: pdfBytes,
          extension: 'pdf',
          title: title,
          type: docType,
          thumbnailPath: thumbPath,
          pageCount: _pages.length,
        );
        if (await thumbFile.exists()) await thumbFile.delete();
      } else {
        await BagStorageService.instance.saveFromBytes(
          bytes: firstProcessedBytes,
          extension: 'png',
          title: title,
          type: docType,
          pageCount: 1,
        );
        if (await thumbFile.exists()) await thumbFile.delete();
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            asPdf
                ? 'تم حفظ المستند بصيغة PDF (${_pages.length} صفحة).'
                : 'تم حفظ الصورة الممسوحة في الحقيبة.',
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر حفظ المستند. حاول مرة أخرى.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activePath = _pages.isNotEmpty ? _pages[_currentIndex] : null;
    final matrix = _filter.colorMatrix;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.multiPage ? 'مسح متعدد' : 'معاينة المسح الضوئي'),
        actions: [
          if (_pages.length > 1)
            IconButton(
              tooltip: 'حذف الصفحة الحالية',
              color: const Color(0xFFDC2626),
              onPressed: _saving ? null : _removeCurrentPage,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _titleController,
              decoration: InputDecoration(
                labelText: 'اسم المستند',
                prefixIcon: const Icon(Icons.edit_outlined),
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
          ),
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(18),
              ),
              clipBehavior: Clip.antiAlias,
              child: activePath == null
                  ? const Center(
                      child: Text(
                        'لا توجد صفحات بعد',
                        style: TextStyle(color: Colors.white70),
                      ),
                    )
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        InteractiveViewer(
                          minScale: 1,
                          maxScale: 4,
                          child: Center(
                            child: matrix == null
                                ? Image.file(
                                    File(activePath),
                                    fit: BoxFit.contain,
                                  )
                                : ColorFiltered(
                                    colorFilter: ColorFilter.matrix(matrix),
                                    child: Image.file(
                                      File(activePath),
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                          ),
                        ),
                        Positioned(
                          top: 10,
                          left: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black54,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${_currentIndex + 1} / ${_pages.length}',
                              style: const TextStyle(
                                fontFamily: AppConfig.fontFamily,
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          if (widget.multiPage || _pages.length > 1)
            SizedBox(
              height: 74,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                itemCount: _pages.length + 2,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  if (index == _pages.length) {
                    return _AddPageThumb(
                      icon: Icons.camera_alt_outlined,
                      label: 'كاميرا',
                      onTap: () => _addPage(fromCamera: true),
                    );
                  }
                  if (index == _pages.length + 1) {
                    return _AddPageThumb(
                      icon: Icons.photo_library_outlined,
                      label: 'المعرض',
                      onTap: () => _addPage(fromCamera: false),
                    );
                  }
                  final selected = index == _currentIndex;
                  return GestureDetector(
                    onTap: () => setState(() => _currentIndex = index),
                    child: Container(
                      width: 56,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected
                              ? AppConfig.secondaryColor
                              : AppConfig.borderColor,
                          width: selected ? 2.5 : 1,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.file(File(_pages[index]), fit: BoxFit.cover),
                    ),
                  );
                },
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
            child: Row(
              children: ScanFilter.values.map((filter) {
                return Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    label: Text(filter.label),
                    selected: _filter == filter,
                    onSelected: (_) => setState(() => _filter = filter),
                  ),
                );
              }).toList(),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Row(
                children: [
                  if (_pages.length == 1) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : () => _save(asPdf: false),
                        icon: const Icon(Icons.image_outlined, size: 19),
                        label: const Text('حفظ كصورة'),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _saving ? null : () => _save(asPdf: true),
                      icon: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.picture_as_pdf_rounded, size: 19),
                      label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ كـ PDF'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddPageThumb extends StatelessWidget {
  const _AddPageThumb({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        width: 60,
        decoration: BoxDecoration(
          color: const Color(0xFFF0FDFA),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFF99F6E4)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: AppConfig.secondaryDarkColor),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontFamily: AppConfig.fontFamily,
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: AppConfig.secondaryDarkColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
