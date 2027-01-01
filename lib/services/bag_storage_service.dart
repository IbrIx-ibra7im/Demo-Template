import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/bag_document.dart';

class BagStorageService {
  BagStorageService._();

  static final BagStorageService instance = BagStorageService._();
  static const _indexKey = 'ibrix_bag_documents_v1';

  final ValueNotifier<List<BagDocument>> documentsNotifier =
      ValueNotifier(const []);

  SharedPreferences? _preferences;
  Directory? _bagDir;

  Future<Directory> getBagDirectory() async {
    final existing = _bagDir;
    if (existing != null && await existing.exists()) return existing;
    final appDocs = await getApplicationDocumentsDirectory();
    final dir = Directory('${appDocs.path}/ibrix_bag');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _bagDir = dir;
    return dir;
  }

  Future<void> initialize() async {
    if (_preferences != null) return;
    _preferences = await SharedPreferences.getInstance();
    final raw = _preferences!.getString(_indexKey);
    if (raw == null || raw.isEmpty) {
      documentsNotifier.value = const [];
      return;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final items = decoded
            .map(BagDocument.fromJson)
            .whereType<BagDocument>()
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        documentsNotifier.value = List.unmodifiable(items);
      }
    } on FormatException {
      documentsNotifier.value = const [];
    }
  }

  String _generateId() => DateTime.now().microsecondsSinceEpoch.toString();

  String _sanitizeExtension(String pathOrName, String fallback) {
    final dot = pathOrName.lastIndexOf('.');
    if (dot < 0 || dot == pathOrName.length - 1) return fallback;
    final ext = pathOrName
        .substring(dot + 1)
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]'), '');
    return ext.isEmpty ? fallback : ext;
  }

  Future<String> createFilePath(String extension) async {
    final dir = await getBagDirectory();
    final cleanExt = extension.replaceAll('.', '').toLowerCase();
    return '${dir.path}/doc_${_generateId()}.$cleanExt';
  }

  Future<BagDocument> saveFromFile({
    required String sourcePath,
    required String title,
    required BagDocumentType type,
    String? thumbnailPath,
    int pageCount = 1,
    String? textContent,
    String? preferredExtension,
  }) async {
    await initialize();
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw const FormatException('الملف المحدد غير موجود.');
    }
    final ext = preferredExtension ?? _sanitizeExtension(sourcePath, 'bin');
    final destPath = await createFilePath(ext);
    final copied = await source.copy(destPath);
    final sizeBytes = await copied.length();

    String? savedThumb;
    if (thumbnailPath != null && thumbnailPath != sourcePath) {
      final thumbSource = File(thumbnailPath);
      if (await thumbSource.exists()) {
        final thumbExt = _sanitizeExtension(thumbnailPath, 'png');
        final thumbDest = await createFilePath('thumb_$thumbExt');
        await thumbSource.copy(thumbDest);
        savedThumb = thumbDest;
      }
    } else if (const {'png', 'jpg', 'jpeg', 'webp'}.contains(ext)) {
      savedThumb = destPath;
    }

    final doc = BagDocument(
      id: _generateId(),
      title: title.trim().isEmpty ? type.label : title.trim(),
      type: type,
      filePath: destPath,
      createdAt: DateTime.now(),
      thumbnailPath: savedThumb,
      pageCount: pageCount,
      sizeBytes: sizeBytes,
      textContent: textContent,
      mimeExtension: ext,
    );
    await _insertDocument(doc);
    return doc;
  }

  Future<BagDocument> saveFromBytes({
    required Uint8List bytes,
    required String extension,
    required String title,
    required BagDocumentType type,
    String? thumbnailPath,
    int pageCount = 1,
    String? textContent,
  }) async {
    await initialize();
    final cleanExt = extension.replaceAll('.', '').toLowerCase();
    final destPath = await createFilePath(cleanExt);
    final file = File(destPath);
    await file.writeAsBytes(bytes, flush: true);

    String? savedThumb;
    if (thumbnailPath != null) {
      final thumbSource = File(thumbnailPath);
      if (await thumbSource.exists()) {
        final thumbExt = _sanitizeExtension(thumbnailPath, 'png');
        final thumbDest = await createFilePath('t_$thumbExt');
        await thumbSource.copy(thumbDest);
        savedThumb = thumbDest;
      }
    } else if (const {'png', 'jpg', 'jpeg', 'webp'}.contains(cleanExt)) {
      savedThumb = destPath;
    }

    final doc = BagDocument(
      id: _generateId(),
      title: title.trim().isEmpty ? type.label : title.trim(),
      type: type,
      filePath: destPath,
      createdAt: DateTime.now(),
      thumbnailPath: savedThumb,
      pageCount: pageCount,
      sizeBytes: bytes.length,
      textContent: textContent,
      mimeExtension: cleanExt,
    );
    await _insertDocument(doc);
    return doc;
  }

  Future<BagDocument> saveTextDocument({
    required String text,
    required String title,
    required BagDocumentType type,
  }) async {
    final bytes = Uint8List.fromList(utf8.encode(text));
    return saveFromBytes(
      bytes: bytes,
      extension: 'txt',
      title: title,
      type: type,
      textContent: text,
      pageCount: 1,
    );
  }

  Future<void> renameDocument(String id, String newTitle) async {
    await initialize();
    final trimmed = newTitle.trim();
    if (trimmed.isEmpty) return;
    final next = documentsNotifier.value
        .map((doc) => doc.id == id ? doc.copyWith(title: trimmed) : doc)
        .toList(growable: false);
    documentsNotifier.value = List.unmodifiable(next);
    await _persist();
  }

  Future<void> deleteDocument(BagDocument doc) async {
    await initialize();
    final next = documentsNotifier.value
        .where((item) => item.id != doc.id)
        .toList(growable: false);
    documentsNotifier.value = List.unmodifiable(next);
    await _persist();

    try {
      final file = File(doc.filePath);
      if (await file.exists()) await file.delete();
      if (doc.thumbnailPath != null && doc.thumbnailPath != doc.filePath) {
        final thumb = File(doc.thumbnailPath!);
        if (await thumb.exists()) await thumb.delete();
      }
    } catch (_) {
      // Ignore file removal errors if already gone.
    }
  }

  Future<void> openDocument(BagDocument doc) async {
    await OpenFilex.open(doc.filePath);
  }

  Future<void> shareDocument(BagDocument doc) async {
    final file = File(doc.filePath);
    if (await file.exists()) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(doc.filePath)],
          text: doc.title,
        ),
      );
    } else if (doc.textContent != null && doc.textContent!.isNotEmpty) {
      await SharePlus.instance.share(ShareParams(text: doc.textContent!));
    }
  }

  int get totalSizeBytes =>
      documentsNotifier.value.fold(0, (sum, doc) => sum + doc.sizeBytes);

  String get formattedTotalSize {
    final bytes = totalSizeBytes;
    if (bytes < 1024) return '$bytes ب';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} ك.ب';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} م.ب';
  }

  Future<void> _insertDocument(BagDocument doc) async {
    final next = [doc, ...documentsNotifier.value];
    documentsNotifier.value = List.unmodifiable(next);
    await _persist();
  }

  Future<void> _persist() async {
    await _preferences?.setString(
      _indexKey,
      jsonEncode(documentsNotifier.value.map((d) => d.toJson()).toList()),
    );
  }
}
