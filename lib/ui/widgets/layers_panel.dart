import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/theme/palette.dart';
import '../../models/design_element.dart';
import '../../state/editor_cubit.dart';
import 'design_canvas.dart';
import 'kit.dart';
import 'synced_fields.dart';

String _formatSec(double s) {
  final whole = s.truncate();
  final tenth = ((s - whole) * 10).round();
  if (tenth == 0) return '${whole}s';
  if (tenth == 10) return '${whole + 1}s';
  return '$whole.${tenth}s';
}

String _formatPlain(double s) {
  final rounded = (s * 10).round() / 10;
  return rounded == rounded.roundToDouble()
      ? rounded.round().toString()
      : rounded.toStringAsFixed(1);
}

String _revealLabel(TextReveal r) => switch (r) {
      TextReveal.none => 'All at once',
      TextReveal.typewriter => 'Typewriter',
      TextReveal.words => 'Word by word',
      TextReveal.fade => 'Fade in',
    };

String _layerTitle(DesignElement e, int index) {
  if (e.isText) {
    final first = e.text.replaceAll('\n', ' ').trim();
    return first.isEmpty ? 'Text ${index + 1}' : first;
  }
  if (e.isShape) {
    return switch (e.shape) {
      ShapeStyle.ellipse => 'Circle',
      ShapeStyle.pill => 'Pill',
      ShapeStyle.rect => 'Rectangle',
    };
  }
  return e.emoji.isNotEmpty && e.image == null ? 'Sticker ${e.emoji}' : 'Image';
}

String _layerKind(DesignElement e) {
  if (e.isText) return 'Text';
  if (e.isShape) return 'Shape';
  return 'Image';
}

String _layerGlyph(DesignElement e) {
  if (e.isText) return 'T';
  if (e.isShape) {
    return switch (e.shape) {
      ShapeStyle.ellipse => '●',
      ShapeStyle.pill => '▬',
      ShapeStyle.rect => '■',
    };
  }
  return e.emoji.isNotEmpty && e.image == null ? e.emoji : '🖼';
}

/// "Layers" tab in the editor: every layer of the design, top to bottom in
/// the order they were stacked. Tap a layer to select and edit it.
class LayersPanel extends StatelessWidget {
  const LayersPanel({
    super.key,
    required this.st,
    required this.playhead,
    required this.maxHeight,
  });

  final EditorState st;
  final VideoPlayhead playhead;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final cubit = context.read<EditorCubit>();
    final els = st.design?.els ?? const <DesignElement>[];
    final hasVideo = st.design?.hasVideo ?? false;
    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Layers',
                  style: TextStyle(
                      fontSize: 16, fontWeight: kBold, color: pal.tx)),
              Text('${els.length}',
                  style: TextStyle(
                      fontSize: 14, fontWeight: kSemi, color: pal.mu)),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            hasVideo
                ? 'Tap a layer to edit it. Timed layers appear on the video at their start time.'
                : 'Tap a layer to edit it. Locked layers belong to the template.',
            style: TextStyle(fontSize: 12, color: pal.mu),
          ),
          const SizedBox(height: 10),
          if (els.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No layers yet. Add text, shapes or images.',
                style: TextStyle(fontSize: 13, color: pal.mu),
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 4),
                itemCount: els.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final e = els[i];
                  return _LayerRow(
                    element: e,
                    title: _layerTitle(e, i),
                    selected: st.selected == i,
                    showTiming: hasVideo,
                    onTap: e.locked
                        ? null
                        : () {
                            cubit.selectElement(i);
                            if (hasVideo && e.startSeconds > 0) {
                              playhead.seekTo(e.startSeconds);
                            }
                          },
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _LayerRow extends StatelessWidget {
  const _LayerRow({
    required this.element,
    required this.title,
    required this.selected,
    required this.showTiming,
    required this.onTap,
  });

  final DesignElement element;
  final String title;
  final bool selected;
  final bool showTiming;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final locked = element.locked;
    final range = showTiming
        ? '${_formatSec(element.startSeconds)} → ${element.endSeconds > 0 ? _formatSec(element.endSeconds) : 'End'}'
        : '';
    return Opacity(
      opacity: locked ? .6 : 1,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? pal.pl2 : pal.bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? pal.p : pal.ln),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: pal.c,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: pal.ln),
                ),
                child: Text(_layerGlyph(element),
                    style: TextStyle(fontSize: 15, color: pal.tx)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 14, fontWeight: kSemi, color: pal.tx),
                    ),
                    Text(
                      locked
                          ? '${_layerKind(element)} · Template, locked'
                          : _layerKind(element),
                      style: TextStyle(fontSize: 11.5, color: pal.mu),
                    ),
                  ],
                ),
              ),
              if (range.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(range, style: TextStyle(fontSize: 12, color: pal.mu)),
              ],
              if (locked) ...[
                const SizedBox(width: 8),
                Icon(Icons.lock_outline, size: 15, color: pal.mu),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Timing bar + Appears/Disappears + reveal controls. Shown in the property
/// panel for a selected layer on video designs.
class ElementTimingFields extends StatelessWidget {
  const ElementTimingFields({
    super.key,
    required this.element,
    required this.playhead,
    required this.onUpdate,
  });

  final DesignElement element;
  final VideoPlayhead playhead;
  final void Function(DesignElement Function(DesignElement)) onUpdate;

  double _stamp() => (playhead.time.value * 10).round() / 10;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _TimelineBar(
          start: element.startSeconds,
          end: element.endSeconds,
          playhead: playhead,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _SecondsField(
                label: 'Appears (s)',
                value: _formatPlain(element.startSeconds),
                hint: '0',
                onCommit: (raw) {
                  final parsed = double.tryParse(raw.trim());
                  final v = parsed == null || parsed < 0 ? 0.0 : parsed;
                  onUpdate((x) => x.copyWith(startSeconds: v));
                },
                onStamp: () {
                  final now = _stamp();
                  onUpdate((x) => x.copyWith(startSeconds: now));
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _SecondsField(
                label: 'Disappears (s)',
                value: element.endSeconds > 0
                    ? _formatPlain(element.endSeconds)
                    : '',
                hint: 'End',
                onCommit: (raw) {
                  final trimmed = raw.trim();
                  if (trimmed.isEmpty || trimmed.toLowerCase() == 'end') {
                    onUpdate((x) => x.copyWith(endSeconds: 0));
                    return;
                  }
                  final parsed = double.tryParse(trimmed);
                  final v = parsed == null || parsed <= 0 ? 0.0 : parsed;
                  onUpdate((x) => x.copyWith(endSeconds: v));
                },
                onStamp: () {
                  final now = _stamp();
                  onUpdate((x) => x.copyWith(endSeconds: now));
                },
              ),
            ),
          ],
        ),
        if (element.isText) ...[
          const SizedBox(height: 10),
          Text('How it appears', style: TextStyle(fontSize: 12, color: pal.mu)),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: pal.c,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: pal.ln),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<TextReveal>(
                value: element.reveal,
                isExpanded: true,
                dropdownColor: pal.c,
                style: TextStyle(
                    fontSize: 13, fontWeight: kSemi, color: pal.tx),
                items: [
                  for (final r in TextReveal.values)
                    DropdownMenuItem(value: r, child: Text(_revealLabel(r))),
                ],
                onChanged: (r) {
                  if (r != null) {
                    onUpdate((x) => x.copyWith(reveal: r));
                  }
                },
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SecondsField extends StatelessWidget {
  const _SecondsField({
    required this.label,
    required this.value,
    required this.hint,
    required this.onCommit,
    required this.onStamp,
  });

  final String label;
  final String value;
  final String hint;
  final ValueChanged<String> onCommit;
  final VoidCallback onStamp;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 11.5, color: pal.mu)),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: CommitField(
                value: value,
                hint: hint,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onCommit: onCommit,
              ),
            ),
            const SizedBox(width: 6),
            IconBox(
              label: 'Use current video time',
              onTap: onStamp,
              child: const Icon(Icons.timer_outlined, size: 17),
            ),
          ],
        ),
      ],
    );
  }
}

class _TimelineBar extends StatelessWidget {
  const _TimelineBar({
    required this.start,
    required this.end,
    required this.playhead,
  });

  final double start;
  final double end;
  final VideoPlayhead playhead;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return AnimatedBuilder(
      animation: Listenable.merge([playhead.time, playhead.duration]),
      builder: (context, _) {
        final dur = playhead.duration.value > 0 ? playhead.duration.value : 10.0;
        final sFrac = (start / dur).clamp(0.0, 1.0);
        final eFrac = end > 0 ? (end / dur).clamp(sFrac, 1.0) : 1.0;
        final tFrac = (playhead.time.value / dur).clamp(0.0, 1.0);
        return LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) {
                if (w > 0) {
                  playhead.seekTo((d.localPosition.dx / w).clamp(0.0, 1.0) * dur);
                }
              },
              child: SizedBox(
                height: 16,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Container(
                      height: 7,
                      width: w,
                      decoration: BoxDecoration(
                        color: pal.ln,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    Positioned(
                      left: sFrac * w,
                      width: ((eFrac - sFrac) * w).clamp(4.0, w),
                      child: Container(
                        height: 7,
                        decoration: BoxDecoration(
                          color: pal.p,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    Positioned(
                      left: (tFrac * w - 1.5).clamp(0.0, w - 3),
                      child: Container(
                        width: 3,
                        height: 14,
                        decoration: BoxDecoration(
                          color: pal.tx,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
