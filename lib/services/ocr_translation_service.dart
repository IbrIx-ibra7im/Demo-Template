import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

class OcrTranslationService {
  OcrTranslationService._();

  static const _timeout = Duration(seconds: 25);

  /// Returns true if the text contains Arabic characters.
  static bool hasArabic(String text) =>
      RegExp(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF]').hasMatch(text);

  /// Extracts text from an image using OCR.space HTTPS API (supports Arabic & English).
  /// [language] accepts `'ara'`, `'eng'`, or `'auto'`.
  static Future<String> extractTextFromImage(
    String imagePath, {
    String language = 'ara',
  }) async {
    final file = File(imagePath);
    if (!await file.exists()) {
      throw const FormatException('لم يتم العثور على ملف الصورة.');
    }
    final bytes = await file.readAsBytes();
    if (bytes.length > 5 * 1024 * 1024) {
      throw const FormatException(
        'حجم الصورة كبير جداً (الحد الأقصى 5 ميجابايت). جرّب صورة أصغر.',
      );
    }

    final uri = Uri.parse('https://api.ocr.space/parse/image');
    final request = http.MultipartRequest('POST', uri)
      ..fields['apikey'] = 'helloworld'
      ..fields['language'] = language == 'auto' ? 'ara' : language
      ..fields['isOverlayRequired'] = 'false'
      ..fields['OCREngine'] = language == 'eng' ? '2' : '1'
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: file.uri.pathSegments.isEmpty
              ? 'scan.jpg'
              : file.uri.pathSegments.last,
        ),
      );

    final streamed = await request.send().timeout(_timeout);
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode != 200) {
      throw FormatException(
        'تعذّر الاتصال بخدمة استخراج النص (رمز ${response.statusCode}).',
      );
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map) {
      throw const FormatException('استجابة غير صالحة من خدمة استخراج النص.');
    }
    if (decoded['IsErroredOnProcessing'] == true) {
      final errors = decoded['ErrorMessage'];
      final message = errors is List && errors.isNotEmpty
          ? errors.first.toString()
          : 'تعذّر قراءة النص من هذه الصورة.';
      throw FormatException(message);
    }

    final results = decoded['ParsedResults'];
    if (results is! List || results.isEmpty) {
      return '';
    }
    final buffer = StringBuffer();
    for (final entry in results) {
      if (entry is Map) {
        final text = (entry['ParsedText'] ?? '').toString().trim();
        if (text.isNotEmpty) {
          if (buffer.isNotEmpty) buffer.writeln();
          buffer.write(text);
        }
      }
    }
    return buffer.toString().trim();
  }

  /// Translates text between Arabic and English using Google Translate endpoint
  /// with automatic fallback to MyMemory API.
  static Future<String> translateText(
    String text, {
    required String from,
    required String to,
  }) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return '';

    final source = from == 'auto' ? (hasArabic(cleaned) ? 'ar' : 'en') : from;
    final target = to == source ? (source == 'ar' ? 'en' : 'ar') : to;

    try {
      final result = await _translateWithGoogle(cleaned, source, target);
      if (result.isNotEmpty) return result;
    } catch (_) {
      // Fallback to MyMemory below.
    }

    try {
      final result = await _translateWithMyMemory(cleaned, source, target);
      if (result.isNotEmpty) return result;
    } catch (_) {
      // Fall through to error message.
    }

    throw const FormatException(
      'تعذّر إتمام الترجمة حالياً. تحقق من اتصال الإنترنت وحاول مرة أخرى.',
    );
  }

  static Future<String> _translateWithGoogle(
    String text,
    String from,
    String to,
  ) async {
    final uri = Uri.https('translate.googleapis.com', '/translate_a/single', {
      'client': 'gtx',
      'sl': from,
      'tl': to,
      'dt': 't',
      'q': text,
    });
    final response = await http.get(uri).timeout(_timeout);
    if (response.statusCode != 200) {
      throw const FormatException('فشلت خدمة الترجمة.');
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! List || decoded.isEmpty || decoded.first is! List) {
      return '';
    }
    final buffer = StringBuffer();
    for (final segment in decoded.first as List) {
      if (segment is List && segment.isNotEmpty && segment.first != null) {
        buffer.write(segment.first.toString());
      }
    }
    return buffer.toString().trim();
  }

  static Future<String> _translateWithMyMemory(
    String text,
    String from,
    String to,
  ) async {
    final uri = Uri.https('api.mymemory.translated.net', '/get', {
      'q': text,
      'langpair': '$from|$to',
    });
    final response = await http.get(uri).timeout(_timeout);
    if (response.statusCode != 200) {
      throw const FormatException('فشلت خدمة الترجمة الاحتياطية.');
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is Map && decoded['responseData'] is Map) {
      final translated =
          (decoded['responseData'] as Map)['translatedText']?.toString() ?? '';
      return translated.trim();
    }
    return '';
  }
}
