import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

import '../../core/localization/app_l10n.dart';
import '../../core/utils/image_compression_helper.dart';

enum _EditorTool { draw, text, crop }

class _DrawStroke {
  final List<Offset> points;
  final Color color;
  final double strokeWidth;

  _DrawStroke({
    required this.points,
    required this.color,
    required this.strokeWidth,
  });
}

class _TextAnnotation {
  String text;
  Offset position;
  Color color;

  _TextAnnotation({
    required this.text,
    required this.position,
    required this.color,
  });
}

/// Éditeur d'image multi-plateforme (Windows, Web, Android, iOS) :
/// rotation 90°, recadrage interactif, dessin libre et notes textuelles.
class ImageEditorPage extends StatefulWidget {
  final Uint8List imageBytes;

  const ImageEditorPage({super.key, required this.imageBytes});

  @override
  State<ImageEditorPage> createState() => _ImageEditorPageState();
}

class _ImageEditorPageState extends State<ImageEditorPage> {
  final GlobalKey _canvasBoundaryKey = GlobalKey();

  late Uint8List _workingBytes;
  ui.Image? _decodedImage;
  bool _loadingImage = true;
  bool _saving = false;

  _EditorTool _tool = _EditorTool.draw;
  int _quarterTurns = 0;

  // Dessin
  final List<_DrawStroke> _strokes = [];
  _DrawStroke? _activeStroke;
  Color _selectedColor = const Color(0xFFE11D48);
  double _strokeWidth = 4.0;

  // Texte / Notes
  final List<_TextAnnotation> _annotations = [];

  // Recadrage (coordonnées normalisées 0..1)
  Rect _cropRect = const Rect.fromLTRB(0.05, 0.05, 0.95, 0.95);
  double? _cropAspectRatio; // null = libre
  String? _activeHandle;

  static const List<Color> _palette = [
    Colors.white,
    Colors.black,
    Color(0xFFE11D48),
    Color(0xFF1877F2),
    Color(0xFF2ECC71),
    Color(0xFFF59E0B),
    Color(0xFF8B5CF6),
  ];

  @override
  void initState() {
    super.initState();
    _workingBytes = widget.imageBytes;
    _decodeWorkingBytes();
  }

  Future<void> _decodeWorkingBytes() async {
    setState(() => _loadingImage = true);
    final codec = await ui.instantiateImageCodec(_workingBytes);
    final frame = await codec.getNextFrame();
    if (!mounted) return;
    setState(() {
      _decodedImage = frame.image;
      _loadingImage = false;
    });
  }

  void _rotate90() {
    setState(() {
      _quarterTurns = (_quarterTurns + 1) % 4;
    });
  }

  Future<void> _applyCropAndRotation() async {
    final img = _decodedImage;
    if (img == null) return;
    setState(() => _loadingImage = true);

    final srcW = img.width.toDouble();
    final srcH = img.height.toDouble();

    // D'abord appliquer la rotation sur une image intermédiaire si nécessaire
    final rotTurns = _quarterTurns % 4;
    final rotW = (rotTurns % 2 == 1) ? srcH : srcW;
    final rotH = (rotTurns % 2 == 1) ? srcW : srcH;

    final rotRecorder = ui.PictureRecorder();
    final rotCanvas = Canvas(rotRecorder);
    rotCanvas.translate(rotW / 2, rotH / 2);
    rotCanvas.rotate(rotTurns * 3.1415926535897932 / 2);
    rotCanvas.drawImage(img, Offset(-srcW / 2, -srcH / 2), Paint());
    final rotatedImg = await rotRecorder.endRecording().toImage(
      rotW.round(),
      rotH.round(),
    );

    // Puis appliquer le recadrage normalisé
    final cropPx = Rect.fromLTRB(
      (_cropRect.left * rotW).clamp(0.0, rotW - 2),
      (_cropRect.top * rotH).clamp(0.0, rotH - 2),
      (_cropRect.right * rotW).clamp(2.0, rotW),
      (_cropRect.bottom * rotH).clamp(2.0, rotH),
    );
    final outW = cropPx.width.round().clamp(1, rotW.round());
    final outH = cropPx.height.round().clamp(1, rotH.round());

    final cropRecorder = ui.PictureRecorder();
    final cropCanvas = Canvas(cropRecorder);
    cropCanvas.drawImageRect(
      rotatedImg,
      cropPx,
      Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
      Paint()..filterQuality = FilterQuality.high,
    );
    final croppedImg = await cropRecorder.endRecording().toImage(outW, outH);
    final byteData = await croppedImg.toByteData(
      format: ui.ImageByteFormat.png,
    );

    if (byteData != null) {
      _workingBytes = byteData.buffer.asUint8List();
      _quarterTurns = 0;
      _cropRect = const Rect.fromLTRB(0.05, 0.05, 0.95, 0.95);
      _strokes.clear();
      _annotations.clear();
      _tool = _EditorTool.draw;
      await _decodeWorkingBytes();
    } else if (mounted) {
      setState(() => _loadingImage = false);
    }
  }

  Future<void> _addTextNote() async {
    final ctrl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tRead('social_posts.editor_add_note_title')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
          decoration: InputDecoration(
            hintText: ctx.tRead('social_posts.editor_add_note_hint'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.tRead('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(ctx.tRead('social_posts.editor_add_action')),
          ),
        ],
      ),
    );
    ctrl.dispose();

    if (result != null && result.isNotEmpty && mounted) {
      setState(() {
        _annotations.add(
          _TextAnnotation(
            text: result,
            position: const Offset(40, 40),
            color: _selectedColor,
          ),
        );
        _tool = _EditorTool.text;
      });
    }
  }

  Future<void> _editOrDeleteAnnotation(_TextAnnotation note) async {
    final ctrl = TextEditingController(text: note.text);
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tRead('social_posts.editor_edit_note_title')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 3,
          minLines: 1,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'delete'),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(ctx.tRead('common.delete')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.tRead('common.cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'save'),
            child: Text(ctx.tRead('common.save')),
          ),
        ],
      ),
    );
    final updated = ctrl.text.trim();
    ctrl.dispose();

    if (!mounted) return;
    if (action == 'delete') {
      setState(() => _annotations.remove(note));
    } else if (action == 'save' && updated.isNotEmpty) {
      setState(() => note.text = updated);
    }
  }

  Future<void> _exportAndPop() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      // Si l'utilisateur était encore en mode recadrage, revenir en vue normale
      if (_tool == _EditorTool.crop) {
        setState(() => _tool = _EditorTool.draw);
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }

      final boundary =
          _canvasBoundaryKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) {
        if (mounted) Navigator.pop(context, _workingBytes);
        return;
      }

      final ui.Image rendered = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await rendered.toByteData(
        format: ui.ImageByteFormat.png,
      );
      if (byteData == null) {
        if (mounted) Navigator.pop(context, _workingBytes);
        return;
      }

      final rawPng = byteData.buffer.asUint8List();
      final compressed = await ImageCompressionHelper.compressImageBytes(
        rawPng,
        maxDimension: 1280,
        maxBytes: 450 * 1024,
      );

      if (mounted) {
        Navigator.pop(context, compressed.bytes);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tRead('social_posts.editor_export_error')),
          ),
        );
      }
    }
  }

  void _setAspectRatio(double? ratio) {
    setState(() {
      _cropAspectRatio = ratio;
      if (ratio == null) {
        _cropRect = const Rect.fromLTRB(0.05, 0.05, 0.95, 0.95);
        return;
      }
      final img = _decodedImage;
      final imgW = img == null
          ? 1.0
          : ((_quarterTurns % 2 == 1) ? img.height : img.width).toDouble();
      final imgH = img == null
          ? 1.0
          : ((_quarterTurns % 2 == 1) ? img.width : img.height).toDouble();
      final imgRatio = imgW / imgH;
      double w = 0.85;
      double h = (w * imgRatio) / ratio;
      if (h > 0.85) {
        h = 0.85;
        w = (h * ratio) / imgRatio;
      }
      final left = (1 - w) / 2;
      final top = (1 - h) / 2;
      _cropRect = Rect.fromLTWH(left, top, w, h);
    });
  }

  void _updateCropDrag(Offset normalizedDelta) {
    setState(() {
      const minSize = 0.15;
      double l = _cropRect.left;
      double t = _cropRect.top;
      double r = _cropRect.right;
      double b = _cropRect.bottom;

      if (_activeHandle == 'move') {
        final w = r - l;
        final h = b - t;
        l = (l + normalizedDelta.dx).clamp(0.0, 1.0 - w);
        t = (t + normalizedDelta.dy).clamp(0.0, 1.0 - h);
        _cropRect = Rect.fromLTWH(l, t, w, h);
        return;
      }

      if (_activeHandle?.contains('l') ?? false) {
        l = (l + normalizedDelta.dx).clamp(0.0, r - minSize);
      }
      if (_activeHandle?.contains('r') ?? false) {
        r = (r + normalizedDelta.dx).clamp(l + minSize, 1.0);
      }
      if (_activeHandle?.contains('t') ?? false) {
        t = (t + normalizedDelta.dy).clamp(0.0, b - minSize);
      }
      if (_activeHandle?.contains('b') ?? false) {
        b = (b + normalizedDelta.dy).clamp(t + minSize, 1.0);
      }
      _cropRect = Rect.fromLTRB(l, t, r, b);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0E1015),
      appBar: AppBar(
        backgroundColor: const Color(0xFF151821),
        foregroundColor: Colors.white,
        title: Text(
          context.t('social_posts.editor_title'),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        actions: [
          if (_strokes.isNotEmpty)
            IconButton(
              tooltip: context.t('social_posts.editor_undo_tooltip'),
              onPressed: () => setState(() => _strokes.removeLast()),
              icon: const Icon(Icons.undo_rounded),
            ),
          IconButton(
            tooltip: context.t('social_posts.editor_rotate_tooltip'),
            onPressed: _rotate90,
            icon: const Icon(Icons.rotate_right_rounded),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(
              onPressed: _saving || _loadingImage ? null : _exportAndPop,
              child: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(context.t('social_posts.editor_validate')),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: _loadingImage || _decodedImage == null
                  ? const CircularProgressIndicator(color: Colors.white)
                  : Padding(
                      padding: const EdgeInsets.all(16),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final img = _decodedImage!;
                          final rawW = (_quarterTurns % 2 == 1)
                              ? img.height.toDouble()
                              : img.width.toDouble();
                          final rawH = (_quarterTurns % 2 == 1)
                              ? img.width.toDouble()
                              : img.height.toDouble();
                          final aspect = rawW / rawH;

                          double boxW = constraints.maxWidth;
                          double boxH = boxW / aspect;
                          if (boxH > constraints.maxHeight) {
                            boxH = constraints.maxHeight;
                            boxW = boxH * aspect;
                          }

                          return SizedBox(
                            width: boxW,
                            height: boxH,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                RepaintBoundary(
                                  key: _canvasBoundaryKey,
                                  child: ClipRect(
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        RotatedBox(
                                          quarterTurns: _quarterTurns,
                                          child: Image.memory(
                                            _workingBytes,
                                            fit: BoxFit.fill,
                                            gaplessPlayback: true,
                                          ),
                                        ),
                                        CustomPaint(
                                          painter: _StrokePainter(
                                            strokes: _strokes,
                                            activeStroke: _activeStroke,
                                          ),
                                        ),
                                        ..._annotations.map(
                                          (note) => Positioned(
                                            left: note.position.dx,
                                            top: note.position.dy,
                                            child: GestureDetector(
                                              onPanUpdate: (d) {
                                                setState(() {
                                                  note.position = Offset(
                                                    (note.position.dx +
                                                            d.delta.dx)
                                                        .clamp(0.0, boxW - 40),
                                                    (note.position.dy +
                                                            d.delta.dy)
                                                        .clamp(0.0, boxH - 24),
                                                  );
                                                });
                                              },
                                              onTap: () =>
                                                  _editOrDeleteAnnotation(note),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Container(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 10,
                                                          vertical: 6,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color: Colors.black
                                                          .withValues(alpha: 0.62),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            8,
                                                          ),
                                                      border: Border.all(
                                                        color: note.color
                                                            .withValues(
                                                              alpha: 0.85,
                                                            ),
                                                        width: 1.2,
                                                      ),
                                                    ),
                                                    child: Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Text(
                                                          note.text,
                                                          style: TextStyle(
                                                            color: note.color,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            fontSize: 15,
                                                          ),
                                                        ),
                                                        const SizedBox(width: 6),
                                                        GestureDetector(
                                                          onTap: () => setState(
                                                            () => _annotations
                                                                .remove(note),
                                                          ),
                                                          child: Container(
                                                            padding:
                                                                const EdgeInsets.all(
                                                                  2,
                                                                ),
                                                            decoration:
                                                                const BoxDecoration(
                                                                  color: Color(
                                                                    0xFFE11D48,
                                                                  ),
                                                                  shape: BoxShape
                                                                      .circle,
                                                                ),
                                                            child: const Icon(
                                                              Icons.close_rounded,
                                                              size: 13,
                                                              color:
                                                                  Colors.white,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),

                                // Couche interaction dessin
                                if (_tool == _EditorTool.draw)
                                  Positioned.fill(
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.translucent,
                                      onPanStart: (d) {
                                        setState(() {
                                          _activeStroke = _DrawStroke(
                                            points: [d.localPosition],
                                            color: _selectedColor,
                                            strokeWidth: _strokeWidth,
                                          );
                                        });
                                      },
                                      onPanUpdate: (d) {
                                        setState(() {
                                          _activeStroke?.points.add(
                                            d.localPosition,
                                          );
                                        });
                                      },
                                      onPanEnd: (_) {
                                        if (_activeStroke != null) {
                                          setState(() {
                                            _strokes.add(_activeStroke!);
                                            _activeStroke = null;
                                          });
                                        }
                                      },
                                    ),
                                  ),

                                // Couche recadrage interactif
                                if (_tool == _EditorTool.crop)
                                  Positioned.fill(
                                    child: _CropOverlay(
                                      cropRect: _cropRect,
                                      boxSize: Size(boxW, boxH),
                                      onHandleStart: (h) => _activeHandle = h,
                                      onDrag: (deltaPx) => _updateCropDrag(
                                        Offset(
                                          deltaPx.dx / boxW,
                                          deltaPx.dy / boxH,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ),

          // Barre d'outils inférieure
          Container(
            color: const Color(0xFF151821),
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_tool == _EditorTool.crop) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _RatioChip(
                          label: context.t('social_posts.editor_ratio_free'),
                          selected: _cropAspectRatio == null,
                          onTap: () => _setAspectRatio(null),
                        ),
                        const SizedBox(width: 6),
                        _RatioChip(
                          label: '1:1',
                          selected: _cropAspectRatio == 1.0,
                          onTap: () => _setAspectRatio(1.0),
                        ),
                        const SizedBox(width: 6),
                        _RatioChip(
                          label: '4:3',
                          selected: _cropAspectRatio == 4 / 3,
                          onTap: () => _setAspectRatio(4 / 3),
                        ),
                        const SizedBox(width: 6),
                        _RatioChip(
                          label: '16:9',
                          selected: _cropAspectRatio == 16 / 9,
                          onTap: () => _setAspectRatio(16 / 9),
                        ),
                        const Spacer(),
                        FilledButton.icon(
                          onPressed: _applyCropAndRotation,
                          icon: const Icon(Icons.check_rounded, size: 16),
                          label: Text(
                            context.t('social_posts.editor_crop_action'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ] else ...[
                    Row(
                      children: [
                        ..._palette.map((c) {
                          final selected = _selectedColor == c;
                          return GestureDetector(
                            onTap: () => setState(() => _selectedColor = c),
                            child: Container(
                              margin: const EdgeInsets.only(right: 8),
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: c,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: selected
                                      ? const Color(0xFF1877F2)
                                      : Colors.white38,
                                  width: selected ? 3 : 1.5,
                                ),
                              ),
                            ),
                          );
                        }),
                        const Spacer(),
                        if (_tool == _EditorTool.draw)
                          DropdownButton<double>(
                            value: _strokeWidth,
                            dropdownColor: const Color(0xFF1E2230),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                            underline: const SizedBox.shrink(),
                            items: [
                              DropdownMenuItem(
                                value: 2.5,
                                child: Text(
                                  context.t('social_posts.editor_stroke_thin'),
                                ),
                              ),
                              DropdownMenuItem(
                                value: 4.0,
                                child: Text(
                                  context.t('social_posts.editor_stroke_medium'),
                                ),
                              ),
                              DropdownMenuItem(
                                value: 8.0,
                                child: Text(
                                  context.t('social_posts.editor_stroke_thick'),
                                ),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _strokeWidth = v);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _ToolTab(
                        icon: Icons.brush_rounded,
                        label: context.t('social_posts.editor_tool_draw'),
                        selected: _tool == _EditorTool.draw,
                        onTap: () => setState(() => _tool = _EditorTool.draw),
                      ),
                      _ToolTab(
                        icon: Icons.text_fields_rounded,
                        label: context.t('social_posts.editor_tool_note'),
                        selected: _tool == _EditorTool.text,
                        onTap: _addTextNote,
                      ),
                      _ToolTab(
                        icon: Icons.crop_rounded,
                        label: context.t('social_posts.editor_tool_crop'),
                        selected: _tool == _EditorTool.crop,
                        onTap: () => setState(() => _tool = _EditorTool.crop),
                      ),
                      _ToolTab(
                        icon: Icons.rotate_right_rounded,
                        label: context.t('social_posts.editor_tool_rotate'),
                        selected: false,
                        onTap: _rotate90,
                      ),
                    ],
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

class _StrokePainter extends CustomPainter {
  final List<_DrawStroke> strokes;
  final _DrawStroke? activeStroke;

  _StrokePainter({required this.strokes, this.activeStroke});

  @override
  void paint(Canvas canvas, Size size) {
    void drawStroke(_DrawStroke s) {
      if (s.points.isEmpty) return;
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = s.strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;

      if (s.points.length == 1) {
        canvas.drawCircle(s.points.first, s.strokeWidth / 2, paint);
        return;
      }
      final path = Path()..moveTo(s.points.first.dx, s.points.first.dy);
      for (int i = 1; i < s.points.length; i++) {
        path.lineTo(s.points[i].dx, s.points[i].dy);
      }
      canvas.drawPath(path, paint);
    }

    for (final s in strokes) {
      drawStroke(s);
    }
    if (activeStroke != null) {
      drawStroke(activeStroke!);
    }
  }

  @override
  bool shouldRepaint(covariant _StrokePainter oldDelegate) => true;
}

class _CropOverlay extends StatelessWidget {
  final Rect cropRect;
  final Size boxSize;
  final ValueChanged<String> onHandleStart;
  final ValueChanged<Offset> onDrag;

  const _CropOverlay({
    required this.cropRect,
    required this.boxSize,
    required this.onHandleStart,
    required this.onDrag,
  });

  @override
  Widget build(BuildContext context) {
    final l = cropRect.left * boxSize.width;
    final t = cropRect.top * boxSize.height;
    final w = cropRect.width * boxSize.width;
    final h = cropRect.height * boxSize.height;

    Widget handle(String id, double x, double y) {
      return Positioned(
        left: x - 12,
        top: y - 12,
        child: GestureDetector(
          onPanStart: (_) => onHandleStart(id),
          onPanUpdate: (d) => onDrag(d.delta),
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF1877F2), width: 2.5),
            ),
          ),
        ),
      );
    }

    return Stack(
      children: [
        // Assombrissement extérieur
        CustomPaint(
          size: boxSize,
          painter: _CropMaskPainter(Rect.fromLTWH(l, t, w, h)),
        ),
        Positioned(
          left: l,
          top: t,
          width: w,
          height: h,
          child: GestureDetector(
            onPanStart: (_) => onHandleStart('move'),
            onPanUpdate: (d) => onDrag(d.delta),
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
        ),
        handle('tl', l, t),
        handle('tr', l + w, t),
        handle('bl', l, t + h),
        handle('br', l + w, t + h),
      ],
    );
  }
}

class _CropMaskPainter extends CustomPainter {
  final Rect hole;
  _CropMaskPainter(this.hole);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addRect(hole)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      path,
      Paint()..color = Colors.black.withValues(alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(covariant _CropMaskPainter oldDelegate) =>
      oldDelegate.hole != hole;
}

class _ToolTab extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ToolTab({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? const Color(0xFF4C9AFF) : Colors.white70;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RatioChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _RatioChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF1877F2) : Colors.white12,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
