import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../../config/app_config.dart';
import '../../models/bag_document.dart';
import '../../services/bag_pdf_service.dart';
import '../../services/bag_storage_service.dart';
import '../../services/ocr_translation_service.dart';
import 'translator_screen.dart';

class OcrScreen extends StatefulWidget {
  const OcrScreen({super.key, this.initialImagePath});

  final String? initialImagePath;

  @override
  State<OcrScreen> createState() => _OcrScreenState();
}

class _OcrScreenState extends State<OcrScreen> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _textController = TextEditingController();
  String? _imagePath;
  String _language = 'ara';
  bool _extracting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _imagePath = widget.initialImagePath;
    if (_imagePath != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _runOcr());
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(source: source, imageQuality: 85);
      if (picked == null || !mounted) return;
      setState(() {
        _imagePath = picked.path;
        _error = null;
      });
      await _runOcr();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر التقاط أو اختيار الصورة.')),
      );
    }
  }

  Future<void> _runOcr() async {
    final path = _imagePath;
    if (path == null || _extracting) return;
    setState(() {
      _extracting = true;
      _error = null;
    });
    try {
      final extracted = await OcrTranslationService.extractTextFromImage(
        path,
        language: _language,
      );
      if (!mounted) return;
      setState(() {
        _textController.text = extracted;
        if (extracted.isEmpty) {
          _error = 'لم يتم العثور على نص واضح في الصورة. جرّب تغيير اللغة أو تصوير أوضح.';
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is FormatException
            ? error.message
            : 'تعذّر استخراج النص حالياً. تحقق من اتصال الإنترنت وحاول مرة أخرى.';
      });
    } finally {
      if (mounted) setState(() => _extracting = false);
    }
  }

  Future<void> _copy() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم نسخ النص.')),
    );
  }

  Future<void> _share() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    await SharePlus.instance.share(ShareParams(text: text));
  }

  Future<void> _saveAsText() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    final now = DateTime.now();
    await BagStorageService.instance.saveTextDocument(
      text: text,
      title:
          'نص مستخرج ${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
      type: BagDocumentType.ocr,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم حفظ النص في الحقيبة.')),
    );
  }

  Future<void> _exportPdf() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    final now = DateTime.now();
    final title =
        'نص مستخرج ${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final pdfBytes = await BagPdfService.createTextPdf(
      title: title,
      text: text,
      subtitle: 'تم الاستخراج عبر حقيبة ${AppConfig.appName}',
    );
    await BagStorageService.instance.saveFromBytes(
      bytes: pdfBytes,
      extension: 'pdf',
      title: title,
      type: BagDocumentType.ocr,
      textContent: text,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم تصدير النص كملف PDF في الحقيبة.')),
    );
  }

  void _openTranslator() {
    final text = _textController.text.trim();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TranslatorScreen(initialText: text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasText = _textController.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('استخراج النص (OCR)')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        children: [
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _extracting
                      ? null
                      : () => _pickImage(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt_outlined, size: 19),
                  label: const Text('تصوير مستند'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _extracting
                      ? null
                      : () => _pickImage(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined, size: 19),
                  label: const Text('اختيار صورة'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Text('لغة النص: '),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('العربية'),
                selected: _language == 'ara',
                onSelected: (_) {
                  setState(() => _language = 'ara');
                  if (_imagePath != null) _runOcr();
                },
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('English'),
                selected: _language == 'eng',
                onSelected: (_) {
                  setState(() => _language = 'eng');
                  if (_imagePath != null) _runOcr();
                },
              ),
            ],
          ),
          if (_imagePath != null) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                height: 170,
                width: double.infinity,
                color: const Color(0xFFF1F5F9),
                child: Image.file(File(_imagePath!), fit: BoxFit.contain),
              ),
            ),
          ],
          if (_extracting) ...[
            const SizedBox(height: 18),
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 8),
            const Text(
              'جارٍ قراءة واستخراج النص من الصورة...',
              textAlign: TextAlign.center,
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Card(
              color: const Color(0xFFFEF2F2),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(color: Color(0xFFFECACA)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFF991B1B),
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          TextField(
            controller: _textController,
            maxLines: 9,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'النص المستخرج (يمكنك التعديل عليه)',
              alignLabelWithHint: true,
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: AppConfig.borderColor),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: AppConfig.borderColor),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: hasText ? _copy : null,
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('نسخ'),
              ),
              OutlinedButton.icon(
                onPressed: hasText ? _share : null,
                icon: const Icon(Icons.share_outlined, size: 18),
                label: const Text('مشاركة'),
              ),
              OutlinedButton.icon(
                onPressed: hasText ? _saveAsText : null,
                icon: const Icon(Icons.save_outlined, size: 18),
                label: const Text('حفظ نص'),
              ),
              OutlinedButton.icon(
                onPressed: hasText ? _exportPdf : null,
                icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                label: const Text('تصدير PDF'),
              ),
              FilledButton.icon(
                onPressed: hasText ? _openTranslator : null,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF5B4BDB),
                ),
                icon: const Icon(Icons.translate_rounded, size: 18),
                label: const Text('ترجمة النص'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
