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

class TranslatorScreen extends StatefulWidget {
  const TranslatorScreen({
    super.key,
    this.initialText,
    this.initialImageSource,
  });

  final String? initialText;
  final ImageSource? initialImageSource;

  @override
  State<TranslatorScreen> createState() => _TranslatorScreenState();
}

class _TranslatorScreenState extends State<TranslatorScreen> {
  final ImagePicker _picker = ImagePicker();
  late final TextEditingController _sourceController;
  final TextEditingController _resultController = TextEditingController();
  String _fromLang = 'en';
  String _toLang = 'ar';
  String? _previewImagePath;
  bool _busy = false;
  String? _statusText;
  String? _error;

  @override
  void initState() {
    super.initState();
    _sourceController = TextEditingController(text: widget.initialText ?? '');
    if (widget.initialText != null && widget.initialText!.trim().isNotEmpty) {
      if (OcrTranslationService.hasArabic(widget.initialText!)) {
        _fromLang = 'ar';
        _toLang = 'en';
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _translate());
    } else if (widget.initialImageSource != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _pickAndTranslateImage(widget.initialImageSource!),
      );
    }
  }

  @override
  void dispose() {
    _sourceController.dispose();
    _resultController.dispose();
    super.dispose();
  }

  void _swapLanguages() {
    setState(() {
      final tmp = _fromLang;
      _fromLang = _toLang;
      _toLang = tmp;
      if (_resultController.text.trim().isNotEmpty) {
        final prevSource = _sourceController.text;
        _sourceController.text = _resultController.text;
        _resultController.text = prevSource;
      }
    });
  }

  Future<void> _pickAndTranslateImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(source: source, imageQuality: 85);
      if (picked == null || !mounted) return;
      setState(() {
        _previewImagePath = picked.path;
        _busy = true;
        _error = null;
        _statusText = 'جارٍ استخراج النص من الصورة...';
      });
      final ocrLang = _fromLang == 'ar' ? 'ara' : 'eng';
      final extracted = await OcrTranslationService.extractTextFromImage(
        picked.path,
        language: ocrLang,
      );
      if (!mounted) return;
      _sourceController.text = extracted;
      if (extracted.isEmpty) {
        setState(() {
          _busy = false;
          _statusText = null;
          _error = 'لم يتم العثور على نص واضح في الصورة.';
        });
        return;
      }
      setState(() => _statusText = 'جارٍ الترجمة...');
      final translated = await OcrTranslationService.translateText(
        extracted,
        from: 'auto',
        to: _toLang,
      );
      if (!mounted) return;
      setState(() {
        _resultController.text = translated;
        _busy = false;
        _statusText = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _statusText = null;
        _error = error is FormatException
            ? error.message
            : 'تعذّرت قراءة الصورة أو ترجمتها. تحقق من اتصال الإنترنت.';
      });
    }
  }

  Future<void> _translate() async {
    final text = _sourceController.text.trim();
    if (text.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _statusText = 'جارٍ الترجمة...';
    });
    try {
      final translated = await OcrTranslationService.translateText(
        text,
        from: _fromLang,
        to: _toLang,
      );
      if (!mounted) return;
      setState(() => _resultController.text = translated);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is FormatException
            ? error.message
            : 'تعذّرت الترجمة حالياً. حاول مرة أخرى.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _statusText = null;
        });
      }
    }
  }

  Future<void> _copyResult() async {
    final text = _resultController.text.trim();
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم نسخ الترجمة.')),
    );
  }

  Future<void> _shareResult() async {
    final text = _resultController.text.trim();
    if (text.isEmpty) return;
    await SharePlus.instance.share(ShareParams(text: text));
  }

  Future<void> _saveTranslation({required bool asPdf}) async {
    final source = _sourceController.text.trim();
    final result = _resultController.text.trim();
    if (result.isEmpty) return;
    final combined = 'النص الأصلي:\n$source\n\nالترجمة:\n$result';
    final now = DateTime.now();
    final title =
        'ترجمة ${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    if (asPdf) {
      final bytes = await BagPdfService.createTextPdf(
        title: title,
        text: combined,
        subtitle:
            '${_fromLang == 'ar' ? 'العربية' : 'English'} ← ${_toLang == 'ar' ? 'العربية' : 'English'}',
      );
      await BagStorageService.instance.saveFromBytes(
        bytes: bytes,
        extension: 'pdf',
        title: title,
        type: BagDocumentType.translation,
        textContent: combined,
      );
    } else {
      await BagStorageService.instance.saveTextDocument(
        text: combined,
        title: title,
        type: BagDocumentType.translation,
      );
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          asPdf
              ? 'تم حفظ الترجمة كملف PDF في الحقيبة.'
              : 'تم حفظ الترجمة في الحقيبة.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasResult = _resultController.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('المترجم الفوري (إنجليزي ⇄ عربي)')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Center(
                      child: Text(
                        _fromLang == 'en' ? 'الإنجليزية' : 'العربية',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'تبديل اللغة',
                    onPressed: _swapLanguages,
                    icon: const Icon(Icons.swap_horiz_rounded),
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        _toLang == 'ar' ? 'العربية' : 'الإنجليزية',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _pickAndTranslateImage(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt_outlined, size: 18),
                  label: const Text('تصوير وترجمة'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _pickAndTranslateImage(ImageSource.gallery),
                  icon: const Icon(Icons.image_search_outlined, size: 18),
                  label: const Text('ترجمة صورة'),
                ),
              ),
            ],
          ),
          if (_previewImagePath != null) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                height: 130,
                color: const Color(0xFFF1F5F9),
                child: Image.file(
                  File(_previewImagePath!),
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _sourceController,
            maxLines: 5,
            decoration: InputDecoration(
              labelText: 'أدخل أو الصق النص هنا',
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
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _translate,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF5B4BDB),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.translate_rounded),
            label: Text(_statusText ?? 'ترجمة الآن'),
          ),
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
                  style: const TextStyle(color: Color(0xFF991B1B)),
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          TextField(
            controller: _resultController,
            maxLines: 6,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'نتيجة الترجمة',
              alignLabelWithHint: true,
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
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
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: hasResult ? _copyResult : null,
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('نسخ'),
              ),
              OutlinedButton.icon(
                onPressed: hasResult ? _shareResult : null,
                icon: const Icon(Icons.share_outlined, size: 18),
                label: const Text('مشاركة'),
              ),
              OutlinedButton.icon(
                onPressed: hasResult
                    ? () => _saveTranslation(asPdf: false)
                    : null,
                icon: const Icon(Icons.save_outlined, size: 18),
                label: const Text('حفظ'),
              ),
              OutlinedButton.icon(
                onPressed: hasResult
                    ? () => _saveTranslation(asPdf: true)
                    : null,
                icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                label: const Text('حفظ PDF'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
