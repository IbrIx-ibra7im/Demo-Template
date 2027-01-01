import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

enum ScanFilter {
  original,
  enhanced,
  grayscale,
  blackAndWhite;

  String get label => switch (this) {
        ScanFilter.original => 'أصلي',
        ScanFilter.enhanced => 'واضح',
        ScanFilter.grayscale => 'رمادي',
        ScanFilter.blackAndWhite => 'أبيض وأسود',
      };

  List<double>? get colorMatrix => switch (this) {
        ScanFilter.original => null,
        ScanFilter.enhanced => const [
            1.28, 0, 0, 0, -24,
            0, 1.28, 0, 0, -24,
            0, 0, 1.28, 0, -24,
            0, 0, 0, 1, 0,
          ],
        ScanFilter.grayscale => const [
            0.299, 0.587, 0.114, 0, 0,
            0.299, 0.587, 0.114, 0, 0,
            0.299, 0.587, 0.114, 0, 0,
            0, 0, 0, 1, 0,
          ],
        ScanFilter.blackAndWhite => const [
            0.65, 1.28, 0.25, 0, -140,
            0.65, 1.28, 0.25, 0, -140,
            0.65, 1.28, 0.25, 0, -140,
            0, 0, 0, 1, 0,
          ],
      };
}

class BagPdfService {
  BagPdfService._();

  static pw.Font? _arabicFont;

  static Future<pw.Font> _loadArabicFont() async {
    final cached = _arabicFont;
    if (cached != null) return cached;
    final data = await rootBundle.load('assets/fonts/Tajawal-Regular.ttf');
    final font = pw.Font.ttf(data);
    _arabicFont = font;
    return font;
  }

  /// Applies a visual document-scan filter to an image and returns PNG bytes.
  static Future<Uint8List> applyScanFilter(
    String imagePath,
    ScanFilter filter, {
    int maxDimension = 1800,
  }) async {
    final rawBytes = await File(imagePath).readAsBytes();
    final codec = await ui.instantiateImageCodec(
      rawBytes,
      targetWidth: null,
      targetHeight: null,
    );
    final frame = await codec.getNextFrame();
    final source = frame.image;

    final scale = (source.width > maxDimension || source.height > maxDimension)
        ? maxDimension /
            (source.width > source.height ? source.width : source.height)
        : 1.0;
    final targetW = (source.width * scale).round().clamp(1, maxDimension);
    final targetH = (source.height * scale).round().clamp(1, maxDimension);

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final paint = ui.Paint()..filterQuality = ui.FilterQuality.high;
    final matrix = filter.colorMatrix;
    if (matrix != null) {
      paint.colorFilter = ui.ColorFilter.matrix(matrix);
    }

    canvas.drawImageRect(
      source,
      ui.Rect.fromLTWH(
        0,
        0,
        source.width.toDouble(),
        source.height.toDouble(),
      ),
      ui.Rect.fromLTWH(0, 0, targetW.toDouble(), targetH.toDouble()),
      paint,
    );
    final picture = recorder.endRecording();
    final rendered = await picture.toImage(targetW, targetH);
    final byteData =
        await rendered.toByteData(format: ui.ImageByteFormat.png);
    source.dispose();
    rendered.dispose();
    if (byteData == null) {
      throw const FormatException('تعذّر معالجة الصورة.');
    }
    return byteData.buffer.asUint8List();
  }

  /// Combines front and back ID card photos onto one crisp white PNG page.
  static Future<Uint8List> composeIdCardImage({
    required String frontPath,
    required String backPath,
  }) async {
    Future<ui.Image> decode(String path) async {
      final bytes = await File(path).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      return frame.image;
    }

    final front = await decode(frontPath);
    final back = await decode(backPath);

    const pageW = 1240.0;
    const pageH = 1754.0;
    const margin = 90.0;
    const gap = 80.0;
    final maxCardW = pageW - margin * 2;
    final maxCardH = (pageH - margin * 2 - gap) / 2;

    ui.Rect fitRect(ui.Image img, double top) {
      final imgRatio = img.width / img.height;
      double w = maxCardW;
      double h = w / imgRatio;
      if (h > maxCardH) {
        h = maxCardH;
        w = h * imgRatio;
      }
      final left = (pageW - w) / 2;
      final centeredTop = top + (maxCardH - h) / 2;
      return ui.Rect.fromLTWH(left, centeredTop, w, h);
    }

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      const ui.Rect.fromLTWH(0, 0, pageW, pageH),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );

    final borderPaint = ui.Paint()
      ..color = const ui.Color(0xFFCBD5E1)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 3;
    final imagePaint = ui.Paint()..filterQuality = ui.FilterQuality.high;

    final frontRect = fitRect(front, margin);
    canvas.drawImageRect(
      front,
      ui.Rect.fromLTWH(0, 0, front.width.toDouble(), front.height.toDouble()),
      frontRect,
      imagePaint,
    );
    canvas.drawRect(frontRect.inflate(6), borderPaint);

    final backRect = fitRect(back, margin + maxCardH + gap);
    canvas.drawImageRect(
      back,
      ui.Rect.fromLTWH(0, 0, back.width.toDouble(), back.height.toDouble()),
      backRect,
      imagePaint,
    );
    canvas.drawRect(backRect.inflate(6), borderPaint);

    final picture = recorder.endRecording();
    final output = await picture.toImage(pageW.round(), pageH.round());
    final data = await output.toByteData(format: ui.ImageByteFormat.png);
    front.dispose();
    back.dispose();
    output.dispose();
    if (data == null) {
      throw const FormatException('تعذّر دمج وجهَي البطاقة.');
    }
    return data.buffer.asUint8List();
  }

  /// Creates a multi-page PDF from image byte arrays.
  static Future<Uint8List> createPdfFromImageBytes(
    List<Uint8List> imagesBytes,
  ) async {
    if (imagesBytes.isEmpty) {
      throw const FormatException('لا توجد صور لتحويلها إلى PDF.');
    }
    final document = pw.Document();
    for (final bytes in imagesBytes) {
      final image = pw.MemoryImage(bytes);
      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(16),
          build: (_) => pw.Center(
            child: pw.Image(image, fit: pw.BoxFit.contain),
          ),
        ),
      );
    }
    return document.save();
  }

  /// Creates a multi-page PDF directly from image file paths.
  static Future<Uint8List> createPdfFromImagePaths(List<String> paths) async {
    final bytesList = <Uint8List>[];
    for (final path in paths) {
      bytesList.add(await File(path).readAsBytes());
    }
    return createPdfFromImageBytes(bytesList);
  }

  /// Creates an RTL Arabic-ready PDF containing front & back ID card images.
  static Future<Uint8List> createIdCardPdf({
    required Uint8List frontBytes,
    required Uint8List backBytes,
    required String title,
  }) async {
    final font = await _loadArabicFont();
    final document = pw.Document();
    final front = pw.MemoryImage(frontBytes);
    final back = pw.MemoryImage(backBytes);

    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (_) => pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Text(
                title,
                style: pw.TextStyle(font: font, fontSize: 18),
                textAlign: pw.TextAlign.center,
              ),
              pw.SizedBox(height: 20),
              pw.Text(
                'الوجه الأمامي',
                style: pw.TextStyle(
                  font: font,
                  fontSize: 12,
                  color: PdfColors.grey700,
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(8),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400),
                    borderRadius: const pw.BorderRadius.all(
                      pw.Radius.circular(8),
                    ),
                  ),
                  child: pw.Center(
                    child: pw.Image(front, fit: pw.BoxFit.contain),
                  ),
                ),
              ),
              pw.SizedBox(height: 20),
              pw.Text(
                'الوجه الخلفي',
                style: pw.TextStyle(
                  font: font,
                  fontSize: 12,
                  color: PdfColors.grey700,
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(8),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey400),
                    borderRadius: const pw.BorderRadius.all(
                      pw.Radius.circular(8),
                    ),
                  ),
                  child: pw.Center(
                    child: pw.Image(back, fit: pw.BoxFit.contain),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return document.save();
  }

  /// Creates an RTL Arabic-ready PDF from plain text.
  static Future<Uint8List> createTextPdf({
    required String title,
    required String text,
    String? subtitle,
  }) async {
    final font = await _loadArabicFont();
    final document = pw.Document();
    final hasArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(text);
    final paragraphs = text.split('\n');

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (_) => [
          pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Text(
                  title,
                  style: pw.TextStyle(font: font, fontSize: 18),
                ),
                if (subtitle != null && subtitle.isNotEmpty) ...[
                  pw.SizedBox(height: 4),
                  pw.Text(
                    subtitle,
                    style: pw.TextStyle(
                      font: font,
                      fontSize: 11,
                      color: PdfColors.grey600,
                    ),
                  ),
                ],
                pw.Divider(color: PdfColors.grey300),
                pw.SizedBox(height: 12),
              ],
            ),
          ),
          ...paragraphs.map(
            (line) => pw.Directionality(
              textDirection:
                  hasArabic ? pw.TextDirection.rtl : pw.TextDirection.ltr,
              child: pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 6),
                child: pw.Text(
                  line.isEmpty ? ' ' : line,
                  style: pw.TextStyle(font: font, fontSize: 12.5, height: 1.5),
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return document.save();
  }

  /// Merges multiple PDF files into a single PDF using Syncfusion pure-Dart PDF.
  static Future<({Uint8List bytes, int pageCount})> mergePdfs(
    List<String> pdfPaths,
  ) async {
    if (pdfPaths.length < 2) {
      throw const FormatException('اختر ملفَّي PDF على الأقل للدمج.');
    }
    final output = sf.PdfDocument();
    try {
      for (final path in pdfPaths) {
        final inputBytes = await File(path).readAsBytes();
        final input = sf.PdfDocument(inputBytes: inputBytes);
        try {
          for (var i = 0; i < input.pages.count; i++) {
            final template = input.pages[i].createTemplate();
            final size = input.pages[i].size;
            final section = output.sections!.add();
            section.pageSettings.size = size;
            section.pageSettings.margins.all = 0;
            final newPage = section.pages.add();
            newPage.graphics.drawPdfTemplate(
              template,
              ui.Offset.zero,
              size,
            );
          }
        } finally {
          input.dispose();
        }
      }
      final bytes = Uint8List.fromList(await output.save());
      return (bytes: bytes, pageCount: output.pages.count);
    } finally {
      output.dispose();
    }
  }

  /// Extracts a 1-indexed inclusive page range from a PDF into a new PDF.
  static Future<({Uint8List bytes, int pageCount})> splitPdf({
    required String pdfPath,
    required int startPage,
    required int endPage,
  }) async {
    final inputBytes = await File(pdfPath).readAsBytes();
    final input = sf.PdfDocument(inputBytes: inputBytes);
    final output = sf.PdfDocument();
    try {
      final total = input.pages.count;
      final safeStart = startPage.clamp(1, total);
      final safeEnd = endPage.clamp(safeStart, total);
      for (var i = safeStart - 1; i < safeEnd; i++) {
        final template = input.pages[i].createTemplate();
        final size = input.pages[i].size;
        final section = output.sections!.add();
        section.pageSettings.size = size;
        section.pageSettings.margins.all = 0;
        final newPage = section.pages.add();
        newPage.graphics.drawPdfTemplate(template, ui.Offset.zero, size);
      }
      final bytes = Uint8List.fromList(await output.save());
      return (bytes: bytes, pageCount: output.pages.count);
    } finally {
      input.dispose();
      output.dispose();
    }
  }

  static Future<int> getPdfPageCount(String pdfPath) async {
    final bytes = await File(pdfPath).readAsBytes();
    final doc = sf.PdfDocument(inputBytes: bytes);
    try {
      return doc.pages.count;
    } finally {
      doc.dispose();
    }
  }

  static Future<String> extractTextFromPdf(String pdfPath) async {
    final bytes = await File(pdfPath).readAsBytes();
    final doc = sf.PdfDocument(inputBytes: bytes);
    try {
      return sf.PdfTextExtractor(doc).extractText().trim();
    } finally {
      doc.dispose();
    }
  }
}
