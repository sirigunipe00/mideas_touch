import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/painting.dart';
import '../../models/design_element.dart';
import '../../models/design_model.dart';
import '../fonts/google_fonts_service.dart';
import '../theme/css_gradient.dart';
import 'geometry.dart';

typedef ImageLookup = ui.Image? Function(Uint8List? bytes);

const _devanagari = ['Noto Sans Devanagari'];

/// Paints a [DesignModel] onto [canvas] in a square of side [n].
///
/// This reproduces the artifact's `.cv` markup: the two-circle gradient
/// background (`bgc`) and every element (`eh`), using the same percent based
/// geometry and the `cqw` font scaling (`size / 400 × canvas width`).
void paintDesign(
  Canvas canvas,
  double n,
  DesignModel design,
  ImageLookup images, {
  FilterQuality imageQuality = FilterQuality.medium,
}) {
  paintDesignBackground(canvas, n, design, images, imageQuality: imageQuality);
  paintDesignElements(canvas, n, design, images, imageQuality: imageQuality);
}

/// Paints only the background (gradient or poster image) of [design].
void paintDesignBackground(
  Canvas canvas,
  double n,
  DesignModel design,
  ImageLookup images, {
  FilterQuality imageQuality = FilterQuality.medium,
}) {
  _paintBackground(canvas, n, design, images, imageQuality);
}

/// Paints only the foreground layers (text, shapes, customer images) of [design].
///
/// When [videoSeconds] is non-null, timed text layers appear and animate
/// according to their `startSeconds` / `endSeconds` / `reveal` settings,
/// matching the Creator app's video timeline. [alwaysShowIndex] keeps the
/// currently selected element visible while editing.
void paintDesignElements(
  Canvas canvas,
  double n,
  DesignModel design,
  ImageLookup images, {
  FilterQuality imageQuality = FilterQuality.medium,
  double? videoSeconds,
  int alwaysShowIndex = -1,
  /// Editor mode: draw every layer. Layers that are not active at
  /// [videoSeconds] are drawn faded instead of being hidden.
  bool showAllLayers = false,
}) {
  // For static image templates, non-text template layers (shapes/images) are
  // already baked into the background picture, so skip them to avoid drawing
  // them twice. For video templates, layers are NOT baked into the video, so
  // draw all layers (text, shapes, images) live on top.
  final hasStaticPicture = !design.hasVideo && images(design.bi) != null;
  for (var i = 0; i < design.els.length; i++) {
    final e = design.els[i];
    if (hasStaticPicture && e.fromTemplate && !e.isText) continue;
    if (videoSeconds != null && e.isTimed && i != alwaysShowIndex) {
      final frame = _elementFrameAt(e, videoSeconds);
      if (!frame.visible) {
        if (!showAllLayers) continue;
        canvas.saveLayer(null,
            Paint()..color = const Color.fromRGBO(255, 255, 255, .35));
        _paintElement(canvas, n, e, images, imageQuality);
        canvas.restore();
        continue;
      }
      _paintElement(canvas, n, e, images, imageQuality,
          textOpacity: frame.opacity, revealedChars: frame.revealedChars);
    } else {
      _paintElement(canvas, n, e, images, imageQuality);
    }
  }
}

const double _kRevealSeconds = 1.2;

class _TextFrame {
  const _TextFrame({required this.visible, this.opacity = 1, this.revealedChars});
  final bool visible;
  final double opacity;
  final int? revealedChars;
}

_TextFrame _elementFrameAt(DesignElement e, double seconds) {
  if (seconds < e.startSeconds) return const _TextFrame(visible: false);
  if (e.endSeconds > 0 && seconds >= e.endSeconds) {
    return const _TextFrame(visible: false);
  }
  if (!e.isText || e.reveal == TextReveal.none) {
    return const _TextFrame(visible: true);
  }
  final progress =
      ((seconds - e.startSeconds) / _kRevealSeconds).clamp(0.0, 1.0).toDouble();
  switch (e.reveal) {
    case TextReveal.none:
      return const _TextFrame(visible: true);
    case TextReveal.fade:
      return _TextFrame(visible: true, opacity: progress);
    case TextReveal.typewriter:
      return _TextFrame(
          visible: true, revealedChars: (progress * e.text.length).ceil());
    case TextReveal.words:
      final words = RegExp(r'\S+').allMatches(e.text).toList();
      if (words.isEmpty) return const _TextFrame(visible: true, revealedChars: 0);
      final shown = math.max(1, (progress * words.length).ceil());
      return _TextFrame(
          visible: true,
          revealedChars: words[math.min(shown, words.length) - 1].end);
  }
}

void _paintBackground(
  Canvas canvas,
  double n,
  DesignModel d,
  ImageLookup images,
  FilterQuality imageQuality,
) {
  final rect = Rect.fromLTWH(0, 0, n, n);
  canvas.save();
  canvas.clipRect(rect);
  final bi = images(d.bi);
  if (bi != null) {
    _drawCover(canvas, bi, rect, imageQuality);
  } else {
    final paint = Paint()
      ..shader = CssLinearGradient(145, d.bg).createShader(rect);
    canvas.drawRect(rect, paint);
    canvas.drawCircle(Offset(n * .9, n * .05), n * .32,
        Paint()..color = const Color.fromRGBO(255, 255, 255, .16));
    canvas.drawCircle(Offset(n * .05, n * .95), n * .24,
        Paint()..color = const Color.fromRGBO(255, 255, 255, .10));
  }
  canvas.restore();
}

void _drawCover(
    Canvas canvas, ui.Image img, Rect dst, FilterQuality imageQuality) {
  final scale =
      math.max(dst.width / img.width, dst.height / img.height).toDouble();
  final w = img.width * scale;
  final h = img.height * scale;
  final target = Rect.fromLTWH(
      dst.left + (dst.width - w) / 2, dst.top + (dst.height - h) / 2, w, h);
  canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      target,
      Paint()
        ..filterQuality = imageQuality
        ..isAntiAlias = true);
}

void _paintElement(
  Canvas canvas,
  double n,
  DesignElement e,
  ImageLookup images,
  FilterQuality imageQuality, {
  double textOpacity = 1,
  int? revealedChars,
}) {
  final box = ElementGeometry.boxOf(e, n);
  canvas.save();
  canvas.translate(box.center.dx, box.center.dy);
  canvas.rotate(e.r * math.pi / 180);
  canvas.translate(-box.width / 2, -box.height / 2);
  switch (e.kind) {
    case ElementKind.text:
      _paintText(canvas, n, e, box.width,
          opacity: textOpacity, revealedChars: revealedChars);
      break;
    case ElementKind.shape:
      _paintShape(canvas, e, box);
      break;
    case ElementKind.image:
      _paintImage(canvas, e, box, images, imageQuality);
      break;
  }
  canvas.restore();
}

void _paintText(
  Canvas canvas,
  double n,
  DesignElement e,
  double boxWidth, {
  double opacity = 1,
  int? revealedChars,
}) {
  final fs = e.size * n / 400;
  final color = opacity >= 1
      ? e.color
      : e.color.withOpacity((e.color.opacity * opacity).clamp(0.0, 1.0));
  final style = TextStyle(
    fontFamily: GoogleFontsService.resolve(e.font, bold: e.bold),
    fontFamilyFallback: _devanagari,
    fontSize: fs,
    fontWeight: e.bold ? FontWeight.w700 : FontWeight.w400,
    fontStyle: e.italic ? FontStyle.italic : FontStyle.normal,
    color: color,
    height: 1.15,
    leadingDistribution: TextLeadingDistribution.even,
    decoration: e.underline ? TextDecoration.underline : TextDecoration.none,
    decorationColor: color,
  );
  final shown = revealedChars == null
      ? e.text
      : e.text.substring(0, revealedChars.clamp(0, e.text.length));
  final lines = shown.split('\n');
  for (var j = 0; j < lines.length; j++) {
    final tp = TextPainter(
      text: TextSpan(text: lines[j].isEmpty ? ' ' : lines[j], style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    double dx;
    if (tp.width > boxWidth) {
      dx = 0; // CSS start-aligns lines that overflow the box.
    } else if (e.align == TextAlign.left) {
      dx = 0;
    } else if (e.align == TextAlign.right) {
      dx = boxWidth - tp.width;
    } else {
      dx = (boxWidth - tp.width) / 2;
    }
    tp.paint(canvas, Offset(dx, j * fs * 1.15));
  }
}

void _paintShape(Canvas canvas, DesignElement e, Rect box) {
  final local = Rect.fromLTWH(0, 0, box.width, box.height);
  final paint = Paint()..color = e.fill;
  switch (e.shape) {
    case ShapeStyle.ellipse:
      canvas.drawOval(local, paint);
      break;
    case ShapeStyle.rect:
    case ShapeStyle.pill:
      // `corner` is % of the shorter side (0 = sharp, 50 = fully round).
      // Pills default to fully round when corner was never set.
      final maxR = math.min(box.width, box.height) / 2;
      final cornerPct = e.corner > 0
          ? e.corner
          : (e.shape == ShapeStyle.pill ? 50.0 : 0.0);
      final radius = maxR * (cornerPct.clamp(0, 50) / 50);
      if (radius <= 0) {
        canvas.drawRect(local, paint);
      } else {
        canvas.drawRRect(
            RRect.fromRectAndRadius(local, Radius.circular(radius)), paint);
      }
      break;
  }
}

void _paintImage(
  Canvas canvas,
  DesignElement e,
  Rect box,
  ImageLookup images,
  FilterQuality imageQuality,
) {
  final local = Rect.fromLTWH(0, 0, box.width, box.height);
  final radius = math.min(box.width, box.height) * .06;
  final rr = RRect.fromRectAndRadius(local, Radius.circular(radius));
  final uploaded = images(e.image);
  final hasUpload = e.image != null;

  // Photo-card chrome only while the original backdrop is still present.
  // After background removal there must be no rectangular shadow/halo.
  if (e.photo) {
    canvas.drawRRect(
        rr.shift(const Offset(0, 4)),
        Paint()
          ..color = const Color.fromRGBO(0, 0, 0, .25)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7));
    if (!hasUpload) {
      canvas.drawRRect(
          rr,
          Paint()
            ..shader = const CssLinearGradient(
                135, [Color(0xFFFFFFFF), Color(0xFFFCF4D3)]).createShader(local));
    }
  }

  if (hasUpload) {
    if (uploaded != null) {
      canvas.save();
      // Keep rounded clip only for photo cards; cutouts need full transparency.
      if (e.photo) canvas.clipRRect(rr);
      _drawCover(canvas, uploaded, local, imageQuality);
      canvas.restore();
    }
    return;
  }

  final side = math.min(box.width, box.height);
  final tp = TextPainter(
    text: TextSpan(
      text: e.emoji,
      style: TextStyle(
        fontSize: side * .62,
        height: 1,
        leadingDistribution: TextLeadingDistribution.even,
        color: const Color(0xFF000000),
        shadows: e.photo
            ? null
            : const [
                Shadow(
                    color: Color.fromRGBO(0, 0, 0, .3),
                    offset: Offset(0, 6),
                    blurRadius: 8)
              ],
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(
      canvas,
      Offset((box.width - tp.width) / 2, (box.height - tp.height) / 2));
}

/// Editing chrome: selection outline, resize and rotate handles.
void paintSelection(Canvas canvas, double n, DesignElement e) {
  final box = ElementGeometry.boxOf(e, n);
  canvas.save();
  canvas.translate(box.center.dx, box.center.dy);
  canvas.rotate(e.r * math.pi / 180);
  canvas.translate(-box.width / 2, -box.height / 2);
  final local = Rect.fromLTWH(0, 0, box.width, box.height);
  canvas.drawRect(
      local.inflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFFEFBF05));
  void handle(Offset c) {
    const r = ElementGeometry.handleSize / 2;
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawCircle(
        c,
        r - 1.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFFEFBF05));
  }

  handle(Offset(box.width, box.height));
  handle(Offset(box.width / 2, -ElementGeometry.rotateHandleOffset));
  canvas.restore();
}

/// The red vertical centre guide (`.gd`).
void paintGuide(Canvas canvas, double n) {
  canvas.drawRect(Rect.fromLTWH(n / 2, 0, 1, n),
      Paint()..color = const Color(0xFFED0707));
}

/// Free-download watermark: very light text tucked into the four corners.
void paintWatermark(Canvas canvas, double n) {
  final s = n / 1080;
  final mark = TextPainter(
    text: TextSpan(
      text: 'Midas’s Touch',
      style: TextStyle(
        fontFamily: 'Poppins',
        fontSize: 28 * s,
        fontWeight: FontWeight.w600,
        color: const Color.fromRGBO(255, 255, 255, .30),
        height: 1,
        leadingDistribution: TextLeadingDistribution.even,
        shadows: [
          Shadow(
            color: const Color.fromRGBO(0, 0, 0, .14),
            blurRadius: 3 * s,
          ),
        ],
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  final pad = 32 * s;
  final corners = [
    Offset(pad, pad),
    Offset(n - pad - mark.width, pad),
    Offset(pad, n - pad - mark.height),
    Offset(n - pad - mark.width, n - pad - mark.height),
  ];
  for (final offset in corners) {
    mark.paint(canvas, offset);
  }
}
