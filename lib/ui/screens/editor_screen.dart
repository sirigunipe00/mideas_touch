import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import '../../app/app_controller.dart';
import '../../core/theme/palette.dart';
import '../../models/design_element.dart';
import '../../state/catalog_cubit.dart';
import '../../state/editor_cubit.dart';
import '../../state/nav_cubit.dart';
import '../widgets/color_picker.dart';
import '../widgets/common.dart';
import '../widgets/design_canvas.dart';
import '../widgets/font_picker.dart';
import '../widgets/kit.dart';
import '../widgets/stage.dart';
import '../widgets/synced_fields.dart';
import '../widgets/layers_panel.dart';

Future<void> _pickGalleryImage(
    BuildContext context, void Function(Uint8List bytes) onPicked) async {
  try {
    final f = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 85);
    if (f == null) return;
    onPicked(await f.readAsBytes());
  } catch (_) {
    if (context.mounted) context.app.toast('Could not open the gallery');
  }
}

/// `ED()`: the design editor.
class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key});

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  final VideoPlayhead _playhead = VideoPlayhead();

  @override
  void dispose() {
    _playhead.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<EditorCubit, EditorState>(builder: (context, st) {
      if (st.design == null) return const SizedBox();
      return LayoutBuilder(
        builder: (context, c) =>
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _EditorHeader(st),
          Expanded(child: _EditorStage(st, playhead: _playhead)),
          if (st.selected >= 0)
            _PropertyPanel(st,
                playhead: _playhead, maxHeight: c.maxHeight * .44)
          else if (st.tool != null)
            _ToolPanel(st, playhead: _playhead, maxHeight: c.maxHeight * .44),
          _ToolBar(st),
        ]),
      );
    });
  }
}

class _EditorHeader extends StatelessWidget {
  const _EditorHeader(this.st);

  final EditorState st;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<EditorCubit>();
    final video = st.design?.hasVideo == true;
    return ScreenHeader(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      gap: video ? 4 : 6,
      children: [
        IconBox(
            compact: video,
            label: 'Back',
            onTap: context.read<NavCubit>().back,
            child: const Text('←')),
        const Spacer(),
        IconBox(
            compact: video,
            label: 'Undo',
            dim: !st.canUndo,
            onTap: cubit.undo,
            child: const Text('↶')),
        IconBox(
            compact: video,
            label: 'Redo',
            dim: !st.canRedo,
            onTap: cubit.redo,
            child: const Text('↷')),
        if (video) ...[
          IconBox(
            compact: true,
            label: st.videoPaused ? 'Play video' : 'Pause video',
            onTap: cubit.toggleVideoPlayback,
            child: Icon(
              st.videoPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              size: 18,
            ),
          ),
          IconBox(
            compact: true,
            label: st.videoMuted ? 'Unmute video' : 'Mute video',
            onTap: cubit.toggleVideoMute,
            child: Icon(
              st.videoMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
              size: 18,
            ),
          ),
        ],
        IconBox(
            compact: video,
            label: 'Preview',
            onTap: () => context.read<NavCubit>().go(AppView.preview),
            child: const Text('👁')),
        AppButton('Save', small: true, onTap: context.app.save),
        AppButton('Export', small: true, onTap: context.app.openExport),
      ],
    );
  }
}

class _EditorStage extends StatefulWidget {
  const _EditorStage(this.st, {required this.playhead});

  final EditorState st;
  final VideoPlayhead playhead;

  @override
  State<_EditorStage> createState() => _EditorStageState();
}

class _EditorStageState extends State<_EditorStage> {
  double _side = 1;
  Offset _origin = Offset.zero;
  int? _pointer;

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final cubit = context.read<EditorCubit>();
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_pointer != null) return;
        _pointer = e.pointer;
        final local = e.localPosition - _origin;
        final inside = local.dx >= 0 &&
            local.dy >= 0 &&
            local.dx <= _side &&
            local.dy <= _side;
        cubit.pointerDown(local, e.position, _side, inside: inside);
      },
      onPointerMove: (e) {
        if (e.pointer == _pointer) cubit.pointerMove(e.position);
      },
      onPointerUp: (e) {
        if (e.pointer == _pointer) {
          _pointer = null;
          cubit.pointerUp();
        }
      },
      onPointerCancel: (e) {
        if (e.pointer == _pointer) {
          _pointer = null;
          cubit.pointerUp();
        }
      },
      child: Stage(
        onLayout: (side, origin) {
          _side = side;
          _origin = origin;
        },
        builder: (context, side) => Stack(clipBehavior: Clip.none, children: [
          DesignCanvas(
              design: st.design!,
              selected: st.selected,
              guide: st.guide,
              clip: false,
              playVideo: true,
              videoPaused: st.videoPaused,
              videoMuted: st.videoMuted,
              playhead: widget.playhead,
              showAllLayers: true),
          if (st.removingBackground)
            Positioned.fill(
              child: Container(
                alignment: Alignment.center,
                color: const Color.fromRGBO(20, 15, 0, .65),
                child: const Text('Removing background...',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontWeight: kSemi)),
              ),
            ),
        ]),
      ),
    );
  }
}

class _ToolBar extends StatelessWidget {
  const _ToolBar(this.st);

  final EditorState st;

  static const _tools = [
    (EditorTool.designs, '▦', 'Designs'),
    (EditorTool.text, 'T', 'Text'),
    (EditorTool.images, '🌄', 'Images'),
    (EditorTool.elements, '◆', 'Elements'),
  ];

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final tools = [
      ..._tools,
      (EditorTool.layers, '☰', 'Layers'),
    ];
    return Container(
      padding: const EdgeInsets.only(top: 6, bottom: 10),
      decoration: BoxDecoration(
          color: pal.c, border: Border(top: BorderSide(color: pal.ln))),
      child: Row(children: [
        for (final t in tools)
          Expanded(
            child: Tap(
              onTap: () => context.read<EditorCubit>().setTool(t.$1),
              label: t.$3,
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 3),
                padding: const EdgeInsets.symmetric(vertical: 3),
                decoration: BoxDecoration(
                  color: st.tool == t.$1 && st.selected < 0 ? pal.pl2 : null,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(t.$2,
                      style: TextStyle(
                          fontSize: 19,
                          color: st.tool == t.$1 && st.selected < 0
                              ? pal.tx
                              : pal.mu)),
                  Text(t.$3,
                      style: TextStyle(
                          fontSize: 10,
                          color: st.tool == t.$1 && st.selected < 0
                              ? pal.tx
                              : pal.mu)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

class _ToolPanel extends StatelessWidget {
  const _ToolPanel(this.st, {required this.playhead, required this.maxHeight});

  final EditorState st;
  final VideoPlayhead playhead;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    final cubit = context.read<EditorCubit>();
    Widget body;
    switch (st.tool!) {
      case EditorTool.text:
        body = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            AppButton('+ Heading',
                style: BtnStyle.ghost,
                onTap: () => cubit.addElement(NewElements.heading)),
            const SizedBox(width: 8),
            AppButton('+ Subtitle',
                style: BtnStyle.ghost,
                onTap: () => cubit.addElement(NewElements.subtitle)),
          ]),
        );
      case EditorTool.designs:
        final templates = context.watch<CatalogCubit>().state.templates;
        body = CardRow(children: [
          for (final d in templates)
            Tap(
                onTap: () => context.app.swapTemplate(d),
                child: DesignCard(d, width: 84, compact: true)),
        ]);
      case EditorTool.images:
        body = Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: AppButton(
            '⬆ Upload from gallery',
            style: BtnStyle.ghost,
            wide: true,
            onTap: () =>
                _pickGalleryImage(context, cubit.addGalleryImage),
          ),
        );
      case EditorTool.elements:
        body = ArtifactGrid(columns: 4, children: [
          AssetCell('●',
              fontSize: 24, onTap: () => cubit.addElement(NewElements.circle)),
          AssetCell('■',
              fontSize: 24, onTap: () => cubit.addElement(NewElements.square)),
          AssetCell('▬',
              fontSize: 24, onTap: () => cubit.addElement(NewElements.bar)),
        ]);
      case EditorTool.layers:
        body = LayersPanel(
          st: st,
          playhead: playhead,
          maxHeight: maxHeight,
        );
      case EditorTool.background:
        // Background tool removed from the toolbar.
        body = const SizedBox.shrink();
    }
    return Container(
      padding: st.tool == EditorTool.layers
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
          color: pal.c, border: Border(top: BorderSide(color: pal.ln))),
      child: body,
    );
  }
}

class _PropertyPanel extends StatelessWidget {
  const _PropertyPanel(
    this.st, {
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
    final e = st.selectedElement;
    if (e == null) return const SizedBox();
    final title = switch (e.kind) {
      ElementKind.text => 'Text',
      ElementKind.shape => 'Shape',
      ElementKind.image => 'Image',
    };
    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: pal.c,
        border: Border(top: BorderSide(color: pal.ln)),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(title, style: const TextStyle(fontWeight: kSemi)),
            Row(children: [
              IconBox(
                  label: 'Delete',
                  onTap: cubit.deleteSelected,
                  child: const Text('🗑')),
              const SizedBox(width: 8),
              IconBox(
                  label: 'Done', onTap: cubit.deselect, child: const Text('✓')),
            ]),
          ]),
          if (e.isText) ..._textControls(context, cubit, e),
          if (e.isShape) ...[
            const FieldLabel('Colour'),
            ColorInput(
              color: e.fill.alpha == 255 ? e.fill : const Color(0xFFFFFFFF),
              onChanged: (c) => cubit.updateSelected((x) => x.copyWith(fill: c)),
            ),
          ],
          if (e.isImage) ...[
            const SizedBox(height: 10),
            AppButton(
              st.removingBackground
                  ? 'Removing…'
                  : (e.photo
                      ? '✂ Remove Background'
                      : '✓ Background removed'),
              style: BtnStyle.ghost,
              wide: true,
              onTap: (e.photo && !st.removingBackground)
                  ? context.app.removeBackground
                  : null,
            ),
            const FieldLabel('Adjust Size'),
            ThemedSlider(
                value: e.w,
                min: 8,
                max: 90,
                onChanged: (v) {
                  final baseH = e.h > 0 ? e.h : e.w;
                  final ratio = e.w == 0 ? 1.0 : baseH / e.w;
                  cubit.slide(width: v, height: (v * ratio).clamp(8, 90));
                }),
          ],
          if (e.isShape) ...[
            const FieldLabel('Width'),
            ThemedSlider(
                value: e.w,
                min: 8,
                max: 90,
                onChanged: (v) => cubit.slide(width: v)),
            const FieldLabel('Height'),
            ThemedSlider(
                value: e.h > 0 ? e.h : e.w,
                min: 4,
                max: 90,
                onChanged: (v) => cubit.slide(height: v)),
            if (e.shape != ShapeStyle.ellipse) ...[
              const FieldLabel('Corners'),
              ThemedSlider(
                  value: e.corner > 0
                      ? e.corner
                      : (e.shape == ShapeStyle.pill ? 50 : 0),
                  min: 0,
                  max: 50,
                  onChanged: (v) => cubit.slide(corner: v)),
            ],
          ],
          if (st.design?.hasVideo == true) ...[
            const FieldLabel('Video Timing'),
            ElementTimingFields(
              element: e,
              playhead: playhead,
              onUpdate: cubit.updateSelected,
            ),
          ],
          const FieldLabel('Rotate'),
          ThemedSlider(
              value: e.r,
              min: -180,
              max: 180,
              onChanged: (v) => cubit.slide(rotation: v.roundToDouble())),
        ]),
      ),
    );
  }

  List<Widget> _textControls(
      BuildContext context, EditorCubit cubit, DesignElement e) {
    final pal = context.pal;
    Widget toggle(Widget label, bool on, VoidCallback onTap) => SizedBox(
          width: double.infinity,
          child: IconBox(on: on, onTap: onTap, child: label),
        );
    return [
      const FieldLabel('Text'),
      LiveTextField(
        value: e.text.replaceAll('\n', ' / '),
        onChanged: (v) => cubit.typeText(v.replaceAll(' / ', '\n')),
      ),
      const FieldLabel('Font'),
      CommitField(
        value: e.font,
        onCommit: (v) => cubit.updateSelected((x) => x.copyWith(font: v)),
        suffix: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => showFontPicker(
            context,
            current: e.font,
            catalogFonts: context.read<CatalogCubit>().state.fonts,
            onPick: (v) => cubit.updateSelected((x) => x.copyWith(font: v)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text('▾', style: TextStyle(color: pal.mu)),
          ),
        ),
      ),
      const FieldLabel('Size'),
      Row(children: [
        IconBox(
            label: 'Smaller',
            onTap: () => cubit.changeFontSize(-2),
            child: const Text('−')),
        const SizedBox(width: 8),
        SizedBox(
          width: 76,
          child: CommitField(
            value: e.size.round().toString(),
            keyboardType: TextInputType.number,
            onCommit: (v) {
              final n = double.tryParse(v.trim());
              if (n != null && n > 0) {
                cubit.updateSelected((x) => x.copyWith(size: n));
              }
            },
          ),
        ),
        const SizedBox(width: 8),
        IconBox(
            label: 'Larger',
            onTap: () => cubit.changeFontSize(2),
            child: const Text('+')),
        const SizedBox(width: 8),
        ColorInput(
          width: 46,
          color: e.color,
          onChanged: (c) => cubit.updateSelected((x) => x.copyWith(color: c)),
        ),
      ]),
      const FieldLabel('Style'),
      Row(children: [
        Expanded(
          child: toggle(
              const Text('B', style: TextStyle(fontWeight: kSemi)), e.bold,
              () => cubit.updateSelected((x) => x.copyWith(bold: !x.bold))),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: toggle(
              const Text('I', style: TextStyle(fontStyle: FontStyle.italic)),
              e.italic,
              () =>
                  cubit.updateSelected((x) => x.copyWith(italic: !x.italic))),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: toggle(
              const Text('U',
                  style: TextStyle(decoration: TextDecoration.underline)),
              e.underline,
              () => cubit.updateSelected(
                  (x) => x.copyWith(underline: !x.underline))),
        ),
      ]),
      const FieldLabel('Alignment'),
      Row(children: [
        for (final a in const [
          (TextAlign.left, 'Left'),
          (TextAlign.center, 'Center'),
          (TextAlign.right, 'Right'),
        ]) ...[
          if (a.$1 != TextAlign.left) const SizedBox(width: 8),
          Expanded(
            child: toggle(Text(a.$2), e.align == a.$1,
                () => cubit.updateSelected((x) => x.copyWith(align: a.$1))),
          ),
        ],
      ]),
    ];
  }
}
