import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../config/app_config.dart';
import '../../models/bag_document.dart';
import '../../services/bag_pdf_service.dart';
import '../../services/bag_storage_service.dart';

enum _EditTool { sign, redact }

class _DrawStroke {
  _DrawStroke({
    required this.points,
    required this.color,
    required this.width,
  });

  final List<Offset> points;
  final Color color;
  final double width;
}

class _RedactRect {
  _RedactRect({
    required this.rect,
    required this.color,
  });

  final Rect rect;
  final Color color;
}

class _EditAction {
  _EditAction.stroke(this.stroke) : redact = null;
  _EditAction.redact(this.redact) : stroke = null;

  final _DrawStroke? stroke;
  final _RedactRect? redact;
}

class SignRedactScreen extends StatefulWidget {
  const SignRedactScreen({
    super.key,
    required this.imagePath,
    this.initialTitle,
  });

  final String imagePath;
  final String? initialTitle;

  @override
  State<SignRedactScreen> createState() => _SignRedactScreenState();
}

class _SignRedactScreenState extends State<SignRedactScreen> {
  final GlobalKey _canvasKey = GlobalKey();
  late final TextEditingController _titleController;
  final List<_EditAction> _actions = [];

  _EditTool _tool = _EditTool.sign;
  Color _penColor = const Color(0xFF1D4ED8);
  Color _redactColor = Colors.black;
  double _penWidth = 3.2;
  _DrawStroke? _activeStroke;
  Offset? _redactStart;
  Rect? _activeRedact;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(
      text: widget.initialTitle ?? 'مستند موقّع',
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  void _onPanStart(DragStartDetails details) {
    final pos = details.localPosition;
    setState(() {
      if (_tool == _EditTool.sign) {
        _activeStroke = _DrawStroke(
          points: [pos],
          color: _penColor,
          width: _penWidth,
        );
      } else {
        _redactStart = pos;
        _activeRedact = Rect.fromPoints(pos, pos);
      }
    });
  }

  void _onPanUpdate(DragUpdateDetails details) {
    final pos = details.localPosition;
    setState(() {
      if (_tool == _EditTool.sign && _activeStroke != null) {
        _activeStroke!.points.add(pos);
      } else if (_tool == _EditTool.redact && _redactStart != null) {
        _activeRedact = Rect.fromPoints(_redactStart!, pos);
      }
    });
  }

  void _onPanEnd(DragEndDetails details) {
    setState(() {
      if (_tool == _EditTool.sign && _activeStroke != null) {
        _actions.add(_EditAction.stroke(_activeStroke!));
        _activeStroke = null;
      } else if (_tool == _EditTool.redact && _activeRedact != null) {
        if (_activeRedact!.width > 4 && _activeRedact!.height > 4) {
          _actions.add(
            _EditAction.redact(
              _RedactRect(rect: _activeRedact!, color: _redactColor),
            ),
          );
        }
        _redactStart = null;
        _activeRedact = null;
      }
    });
  }

  void _undo() {
    if (_actions.isEmpty) return;
    setState(() => _actions.removeLast());
  }

  void _clear() {
    if (_actions.isEmpty) return;
    setState(() => _actions.clear());
  }

  Future<void> _save({required bool asPdf}) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final boundary = _canvasKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        throw const FormatException('تعذّر حفظ الرسم.');
      }
      final image = await boundary.toImage(pixelRatio: 2.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (byteData == null) {
        throw const FormatException('تعذّر تحويل الصورة.');
      }
      final pngBytes = byteData.buffer.asUint8List();
      final title = _titleController.text.trim().isEmpty
          ? 'مستند موقّع'
          : _titleController.text.trim();

      if (asPdf) {
        final pdfBytes = await BagPdfService.createPdfFromImageBytes([pngBytes]);
        final thumbPath = await BagStorageService.instance.createFilePath('png');
        final thumbFile = File(thumbPath);
        await thumbFile.writeAsBytes(pngBytes, flush: true);
        await BagStorageService.instance.saveFromBytes(
          bytes: pdfBytes,
          extension: 'pdf',
          title: title,
          type: BagDocumentType.signed,
          thumbnailPath: thumbPath,
          pageCount: 1,
        );
        if (await thumbFile.exists()) await thumbFile.delete();
      } else {
        await BagStorageService.instance.saveFromBytes(
          bytes: pngBytes,
          extension: 'png',
          title: title,
          type: BagDocumentType.signed,
          pageCount: 1,
        );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            asPdf
                ? 'تم حفظ المستند الموقّع بصيغة PDF.'
                : 'تم حفظ المستند الموقّع في الحقيبة.',
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر حفظ التعديلات. حاول مرة أخرى.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('توقيع وطمس'),
        actions: [
          IconButton(
            tooltip: 'تراجع',
            onPressed: _actions.isEmpty ? null : _undo,
            icon: const Icon(Icons.undo_rounded),
          ),
          IconButton(
            tooltip: 'مسح الكل',
            onPressed: _actions.isEmpty ? null : _clear,
            icon: const Icon(Icons.clear_all_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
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
            child: Center(
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppConfig.borderColor),
                ),
                clipBehavior: Clip.antiAlias,
                child: RepaintBoundary(
                  key: _canvasKey,
                  child: GestureDetector(
                    onPanStart: _onPanStart,
                    onPanUpdate: _onPanUpdate,
                    onPanEnd: _onPanEnd,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Image.file(
                          File(widget.imagePath),
                          fit: BoxFit.contain,
                        ),
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _AnnotationPainter(
                              actions: _actions,
                              activeStroke: _activeStroke,
                              activeRedact: _activeRedact,
                              activeRedactColor: _redactColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppConfig.borderColor)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        avatar: const Icon(Icons.draw_outlined, size: 18),
                        label: const Text('توقيع'),
                        selected: _tool == _EditTool.sign,
                        onSelected: (_) =>
                            setState(() => _tool = _EditTool.sign),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        avatar: const Icon(Icons.visibility_off_outlined, size: 18),
                        label: const Text('طمس مربع'),
                        selected: _tool == _EditTool.redact,
                        onSelected: (_) =>
                            setState(() => _tool = _EditTool.redact),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_tool == _EditTool.sign)
                  Row(
                    children: [
                      const Text('اللون:'),
                      const SizedBox(width: 8),
                      for (final color in const [
                        Color(0xFF1D4ED8),
                        Colors.black,
                        Color(0xFFDC2626),
                        Color(0xFF0F766E),
                      ])
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: GestureDetector(
                            onTap: () => setState(() => _penColor = color),
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: color,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: _penColor == color
                                      ? AppConfig.secondaryColor
                                      : Colors.transparent,
                                  width: 3,
                                ),
                              ),
                            ),
                          ),
                        ),
                      Expanded(
                        child: Slider(
                          min: 1.5,
                          max: 7,
                          value: _penWidth,
                          onChanged: (v) => setState(() => _penWidth = v),
                        ),
                      ),
                    ],
                  )
                else
                  Row(
                    children: [
                      const Text('لون الطمس:'),
                      const SizedBox(width: 10),
                      for (final color in const [
                        Colors.black,
                        Colors.white,
                        Color(0xFF64748B),
                      ])
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 10),
                          child: GestureDetector(
                            onTap: () => setState(() => _redactColor = color),
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: _redactColor == color
                                      ? AppConfig.secondaryColor
                                      : AppConfig.borderColor,
                                  width: _redactColor == color ? 2.5 : 1,
                                ),
                              ),
                            ),
                          ),
                        ),
                      const Expanded(
                        child: Text(
                          'اسحب على المنطقة لإخفائها',
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _saving
                                ? null
                                : () => _save(asPdf: false),
                            icon: const Icon(Icons.image_outlined, size: 19),
                            label: const Text('حفظ صورة'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _saving
                                ? null
                                : () => _save(asPdf: true),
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
                            label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ PDF'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AnnotationPainter extends CustomPainter {
  _AnnotationPainter({
    required this.actions,
    required this.activeStroke,
    required this.activeRedact,
    required this.activeRedactColor,
  });

  final List<_EditAction> actions;
  final _DrawStroke? activeStroke;
  final Rect? activeRedact;
  final Color activeRedactColor;

  void _paintStroke(Canvas canvas, _DrawStroke stroke) {
    final paint = Paint()
      ..color = stroke.color
      ..strokeWidth = stroke.width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    if (stroke.points.length == 1) {
      canvas.drawCircle(stroke.points.first, stroke.width / 2, paint);
      return;
    }
    final path = Path()
      ..moveTo(stroke.points.first.dx, stroke.points.first.dy);
    for (var i = 1; i < stroke.points.length; i++) {
      path.lineTo(stroke.points[i].dx, stroke.points[i].dy);
    }
    canvas.drawPath(path, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final action in actions) {
      if (action.stroke != null) {
        _paintStroke(canvas, action.stroke!);
      } else if (action.redact != null) {
        canvas.drawRect(
          action.redact!.rect,
          Paint()..color = action.redact!.color,
        );
      }
    }
    if (activeStroke != null) {
      _paintStroke(canvas, activeStroke!);
    }
    if (activeRedact != null) {
      canvas.drawRect(
        activeRedact!,
        Paint()..color = activeRedactColor.withValues(alpha: .85),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AnnotationPainter oldDelegate) => true;
}
