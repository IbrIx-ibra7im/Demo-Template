import 'package:flutter/material.dart';

enum BagDocumentType {
  scan,
  multiScan,
  idCard,
  signed,
  pdf,
  image,
  file,
  ocr,
  translation;

  String get label => switch (this) {
        BagDocumentType.scan => 'مسح ضوئي',
        BagDocumentType.multiScan => 'مسح متعدد',
        BagDocumentType.idCard => 'بطاقة ID',
        BagDocumentType.signed => 'توقيع وطمس',
        BagDocumentType.pdf => 'PDF',
        BagDocumentType.image => 'صورة',
        BagDocumentType.file => 'ملف',
        BagDocumentType.ocr => 'نص مستخرج',
        BagDocumentType.translation => 'ترجمة',
      };

  IconData get icon => switch (this) {
        BagDocumentType.scan => Icons.document_scanner_outlined,
        BagDocumentType.multiScan => Icons.collections_outlined,
        BagDocumentType.idCard => Icons.badge_outlined,
        BagDocumentType.signed => Icons.draw_outlined,
        BagDocumentType.pdf => Icons.picture_as_pdf_rounded,
        BagDocumentType.image => Icons.image_outlined,
        BagDocumentType.file => Icons.insert_drive_file_outlined,
        BagDocumentType.ocr => Icons.text_fields_rounded,
        BagDocumentType.translation => Icons.translate_rounded,
      };

  Color get color => switch (this) {
        BagDocumentType.scan => const Color(0xFF0D9488),
        BagDocumentType.multiScan => const Color(0xFF0284C7),
        BagDocumentType.idCard => const Color(0xFF0891B2),
        BagDocumentType.signed => const Color(0xFF7C3AED),
        BagDocumentType.pdf => const Color(0xFFDC2626),
        BagDocumentType.image => const Color(0xFF2563EB),
        BagDocumentType.file => const Color(0xFF4F46E5),
        BagDocumentType.ocr => const Color(0xFF059669),
        BagDocumentType.translation => const Color(0xFF6D28D9),
      };

  Color get backgroundColor => switch (this) {
        BagDocumentType.scan => const Color(0xFFE6F7F5),
        BagDocumentType.multiScan => const Color(0xFFE8F3FC),
        BagDocumentType.idCard => const Color(0xFFE5F6FA),
        BagDocumentType.signed => const Color(0xFFF3ECFE),
        BagDocumentType.pdf => const Color(0xFFFDECEC),
        BagDocumentType.image => const Color(0xFFEBF1FE),
        BagDocumentType.file => const Color(0xFFEEEDFD),
        BagDocumentType.ocr => const Color(0xFFE7F7F0),
        BagDocumentType.translation => const Color(0xFFF1ECFD),
      };

  static BagDocumentType fromName(String? value) {
    return BagDocumentType.values.firstWhere(
      (type) => type.name == value,
      orElse: () => BagDocumentType.file,
    );
  }
}

class BagDocument {
  const BagDocument({
    required this.id,
    required this.title,
    required this.type,
    required this.filePath,
    required this.createdAt,
    this.thumbnailPath,
    this.pageCount = 1,
    this.sizeBytes = 0,
    this.textContent,
    this.mimeExtension,
  });

  final String id;
  final String title;
  final BagDocumentType type;
  final String filePath;
  final DateTime createdAt;
  final String? thumbnailPath;
  final int pageCount;
  final int sizeBytes;
  final String? textContent;
  final String? mimeExtension;

  bool get isPdf =>
      (mimeExtension ?? '').toLowerCase() == 'pdf' ||
      filePath.toLowerCase().endsWith('.pdf');

  bool get isImage {
    final ext = (mimeExtension ?? '').toLowerCase();
    final lower = filePath.toLowerCase();
    return const {'png', 'jpg', 'jpeg', 'webp'}.contains(ext) ||
        lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp');
  }

  String get formattedSize {
    if (sizeBytes <= 0) return '';
    if (sizeBytes < 1024) return '$sizeBytes ب';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} ك.ب';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} م.ب';
  }

  bool matchesQuery(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return title.toLowerCase().contains(q) ||
        type.label.toLowerCase().contains(q) ||
        (textContent?.toLowerCase().contains(q) ?? false);
  }

  BagDocument copyWith({
    String? title,
    BagDocumentType? type,
    String? filePath,
    String? thumbnailPath,
    int? pageCount,
    int? sizeBytes,
    String? textContent,
    String? mimeExtension,
  }) {
    return BagDocument(
      id: id,
      title: title ?? this.title,
      type: type ?? this.type,
      filePath: filePath ?? this.filePath,
      createdAt: createdAt,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      pageCount: pageCount ?? this.pageCount,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      textContent: textContent ?? this.textContent,
      mimeExtension: mimeExtension ?? this.mimeExtension,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'type': type.name,
        'filePath': filePath,
        'createdAt': createdAt.toIso8601String(),
        if (thumbnailPath != null) 'thumbnailPath': thumbnailPath,
        'pageCount': pageCount,
        'sizeBytes': sizeBytes,
        if (textContent != null) 'textContent': textContent,
        if (mimeExtension != null) 'mimeExtension': mimeExtension,
      };

  static BagDocument? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    final id = map['id'];
    final title = map['title'];
    final filePath = map['filePath'];
    final createdRaw = map['createdAt'];
    if (id is! String || title is! String || filePath is! String) return null;
    final createdAt = DateTime.tryParse(createdRaw is String ? createdRaw : '');
    if (createdAt == null) return null;
    return BagDocument(
      id: id,
      title: title,
      type: BagDocumentType.fromName(map['type'] as String?),
      filePath: filePath,
      createdAt: createdAt,
      thumbnailPath: map['thumbnailPath'] as String?,
      pageCount: (map['pageCount'] as num?)?.toInt() ?? 1,
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      textContent: map['textContent'] as String?,
      mimeExtension: map['mimeExtension'] as String?,
    );
  }
}
