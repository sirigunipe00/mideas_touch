import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../core/canvas/design_renderer.dart';
import '../../core/canvas/image_store.dart';
import '../../core/fonts/google_fonts_service.dart';
import '../../models/design_model.dart';
import '../../services/video_store.dart';

/// Live clock of the background video, shared between the video surface and
/// the editor's timing controls.
class VideoPlayhead {
  /// Current playback position in seconds.
  final ValueNotifier<double> time = ValueNotifier<double>(0);

  /// Total video length in seconds (0 until metadata loads).
  final ValueNotifier<double> duration = ValueNotifier<double>(0);

  /// Set to a position in seconds to seek the video there.
  final ValueNotifier<double?> seek = ValueNotifier<double?>(null);

  void seekTo(double seconds) {
    seek.value = seconds.clamp(0.0, duration.value > 0 ? duration.value : 3600.0);
  }

  void dispose() {
    time.dispose();
    duration.dispose();
    seek.dispose();
  }
}

/// Draws a design (the artifact's `.cv` square). Used for thumbnails,
/// previews and — with [selected] — the editor canvas.
class DesignCanvas extends StatefulWidget {
  const DesignCanvas({
    super.key,
    required this.design,
    this.selected = -1,
    this.guide = false,
    this.clip = true,
    this.playVideo = false,
    this.videoPaused = false,
    this.videoMuted = false,
    this.showVideoControls = false,
    this.playhead,
    this.showAllLayers = false,
  });

  /// Editor: every layer stays visible while editing. Timed layers that are
  /// not active at the current playhead are drawn faded.
  final bool showAllLayers;

  final DesignModel design;
  final int selected;
  final bool guide;

  /// The editor canvas lets handles overflow (`overflow: visible`).
  final bool clip;

  /// Plays [design.videoPath] as a looping background video when present.
  final bool playVideo;

  /// Pauses the background video when controlled externally (e.g. Editor).
  final bool videoPaused;

  /// Mutes the background video when controlled externally (e.g. Editor).
  final bool videoMuted;

  /// Shows built-in Play/Pause and Mute buttons on the video (Detail / Preview).
  final bool showVideoControls;

  /// Optional external clock so the editor can read/seek video time.
  final VideoPlayhead? playhead;

  @override
  State<DesignCanvas> createState() => _DesignCanvasState();
}

class _DesignCanvasState extends State<DesignCanvas> {
  int _version = 0;
  bool _localPaused = false;
  bool _localMuted = false;
  VideoPlayhead? _ownedPlayhead;

  VideoPlayhead get _playhead =>
      widget.playhead ?? (_ownedPlayhead ??= VideoPlayhead());

  @override
  void initState() {
    super.initState();
    GoogleFontsService.revision.addListener(_onFontLoaded);
    _decodeImages();
  }

  @override
  void dispose() {
    GoogleFontsService.revision.removeListener(_onFontLoaded);
    _ownedPlayhead?.dispose();
    super.dispose();
  }

  void _onFontLoaded() {
    if (mounted) setState(() => _version++);
  }

  @override
  void didUpdateWidget(DesignCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.design.videoPath != widget.design.videoPath) {
      _playhead.time.value = 0;
      _playhead.duration.value = 0;
      _localPaused = false;
      _localMuted = false;
    }
    if (!identical(oldWidget.design, widget.design)) _decodeImages();
  }

  void _decodeImages() {
    final d = widget.design;
    // Google Fonts used by this design are downloaded, then the canvas repaints.
    unawaited(GoogleFontsService.ensureFor(d.els));
    final all = <Uint8List>[
      if (d.bi != null) d.bi!,
      for (final e in d.els)
        if (e.image != null) e.image!,
    ];
    for (final bytes in all) {
      if (ImageStore.peek(bytes) == null) {
        ImageStore.load(bytes).then((_) {
          if (mounted) setState(() => _version++);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final showVideo = widget.playVideo && widget.design.hasVideo;
    final paint = AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, c) {
          final size = Size.square(c.maxWidth);
          if (!showVideo) {
            return CustomPaint(
              size: size,
              painter: _DesignPainter(
                  widget.design, widget.selected, widget.guide, _version),
            );
          }
          final paused = widget.videoPaused || _localPaused;
          final muted = widget.videoMuted || _localMuted;
          return Stack(
            fit: StackFit.expand,
            clipBehavior: widget.clip ? Clip.hardEdge : Clip.none,
            children: [
              CustomPaint(
                size: size,
                painter: _DesignBackgroundPainter(widget.design, _version),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: ClipRect(
                    child: _DesignVideoLayer(
                      key: ValueKey(widget.design.videoPath!),
                      videoPath: widget.design.videoPath!,
                      paused: paused,
                      muted: muted,
                      playhead: _playhead,
                    ),
                  ),
                ),
              ),
              CustomPaint(
                size: size,
                painter: _DesignElementsPainter(
                  widget.design,
                  widget.selected,
                  widget.guide,
                  _version,
                  _playhead.time,
                  widget.showAllLayers,
                ),
              ),
              if (widget.showVideoControls)
                Positioned(
                  right: 10,
                  bottom: 46,
                  child: GestureDetector(
                    onTap: () => setState(() => _localMuted = !_localMuted),
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: const Color.fromRGBO(0, 0, 0, .65),
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: const Color.fromRGBO(255, 255, 255, .28)),
                      ),
                      child: Icon(
                        muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
                ),
              if (widget.showVideoControls)
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: GestureDetector(
                    onTap: () => setState(() => _localPaused = !_localPaused),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color.fromRGBO(0, 0, 0, .65),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(
                            color: const Color.fromRGBO(255, 255, 255, .28)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            paused
                                ? Icons.play_arrow_rounded
                                : Icons.pause_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            paused ? 'Play' : 'Pause',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
    return widget.clip ? ClipRect(child: paint) : paint;
  }
}

class _DesignVideoLayer extends StatefulWidget {
  const _DesignVideoLayer({
    super.key,
    required this.videoPath,
    required this.paused,
    required this.muted,
    required this.playhead,
  });

  final String videoPath;
  final bool paused;
  final bool muted;
  final VideoPlayhead playhead;

  @override
  State<_DesignVideoLayer> createState() => _DesignVideoLayerState();
}

class _DesignVideoLayerState extends State<_DesignVideoLayer> {
  VideoPlayerController? _controller;
  Timer? _ticker;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    widget.playhead.seek.addListener(_onSeekRequest);
    _load();
  }

  @override
  void didUpdateWidget(_DesignVideoLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playhead != widget.playhead) {
      oldWidget.playhead.seek.removeListener(_onSeekRequest);
      widget.playhead.seek.addListener(_onSeekRequest);
    }
    if (oldWidget.paused != widget.paused) {
      _applyPlayback();
    }
    if (oldWidget.muted != widget.muted) {
      _applyVolume();
    }
  }

  void _applyVolume() {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    unawaited(c.setVolume(widget.muted ? 0 : 1));
  }

  void _onSeekRequest() {
    final target = widget.playhead.seek.value;
    final c = _controller;
    if (target == null || c == null || !c.value.isInitialized) return;
    widget.playhead.seek.value = null;
    widget.playhead.time.value = target;
    unawaited(c.seekTo(Duration(milliseconds: (target * 1000).round())));
  }

  void _applyPlayback() {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    if (widget.paused) {
      unawaited(c.pause());
    } else {
      unawaited(c.play());
    }
    _syncTime();
  }

  Future<void> _load() async {
    VideoPlayerController? controller;
    try {
      if (kIsWeb) {
        controller = VideoPlayerController.networkUrl(
            Uri.parse(VideoStore.publicUrl(widget.videoPath)));
      } else {
        final file = await VideoStore.fileFor(widget.videoPath);
        if (!mounted) return;
        if (file != null) {
          controller = VideoPlayerController.file(file);
        } else {
          controller = VideoPlayerController.networkUrl(
              Uri.parse(VideoStore.publicUrl(widget.videoPath)));
        }
      }
      _controller = controller;
      await controller.initialize();
      if (!mounted) {
        unawaited(controller.dispose());
        return;
      }
      final durSecs = controller.value.duration.inMilliseconds / 1000.0;
      if (durSecs > 0) widget.playhead.duration.value = durSecs;
      await controller.setLooping(true);
      // Template videos play with their sound unless the user mutes them.
      await controller.setVolume(widget.muted ? 0 : 1);
      controller.addListener(_syncTime);
      if (!widget.paused) {
        await controller.play();
      }
      _ticker = Timer.periodic(
          const Duration(milliseconds: 50), (_) => _syncTime());
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      // Keep the static background image visible if playback fails.
    }
  }

  void _syncTime() {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    final durSecs = c.value.duration.inMilliseconds / 1000.0;
    if (durSecs > 0 && (widget.playhead.duration.value - durSecs).abs() >= 0.05) {
      widget.playhead.duration.value = durSecs;
    }
    final secs = c.value.position.inMilliseconds / 1000.0;
    if ((widget.playhead.time.value - secs).abs() >= 0.01) {
      widget.playhead.time.value = secs;
    }
  }

  @override
  void dispose() {
    widget.playhead.seek.removeListener(_onSeekRequest);
    _ticker?.cancel();
    final c = _controller;
    _controller = null;
    if (c != null) {
      c.removeListener(_syncTime);
      unawaited(c.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    final size = c?.value.size;
    if (!_ready || c == null || size == null || size.isEmpty) {
      return const SizedBox.shrink();
    }
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: VideoPlayer(c),
      ),
    );
  }
}

class _DesignPainter extends CustomPainter {
  _DesignPainter(this.design, this.selected, this.guide, this.version);

  final DesignModel design;
  final int selected;
  final bool guide;
  final int version;

  @override
  void paint(Canvas canvas, Size size) {
    final n = size.width;
    paintDesign(canvas, n, design, ImageStore.peek);
    if (guide) paintGuide(canvas, n);
    if (selected >= 0 && selected < design.els.length) {
      paintSelection(canvas, n, design.els[selected]);
    }
  }

  @override
  bool shouldRepaint(_DesignPainter old) =>
      !identical(old.design, design) ||
      old.selected != selected ||
      old.guide != guide ||
      old.version != version;
}

class _DesignBackgroundPainter extends CustomPainter {
  _DesignBackgroundPainter(this.design, this.version);

  final DesignModel design;
  final int version;

  @override
  void paint(Canvas canvas, Size size) {
    paintDesignBackground(canvas, size.width, design, ImageStore.peek);
  }

  @override
  bool shouldRepaint(_DesignBackgroundPainter old) =>
      !identical(old.design, design) || old.version != version;
}

class _DesignElementsPainter extends CustomPainter {
  _DesignElementsPainter(
    this.design,
    this.selected,
    this.guide,
    this.version,
    this.playhead,
    this.showAllLayers,
  ) : super(repaint: playhead);

  final DesignModel design;
  final int selected;
  final bool guide;
  final int version;
  final ValueListenable<double> playhead;
  final bool showAllLayers;

  @override
  void paint(Canvas canvas, Size size) {
    final n = size.width;
    paintDesignElements(
      canvas,
      n,
      design,
      ImageStore.peek,
      videoSeconds: playhead.value,
      alwaysShowIndex: selected,
      showAllLayers: showAllLayers,
    );
    if (guide) paintGuide(canvas, n);
    if (selected >= 0 && selected < design.els.length) {
      paintSelection(canvas, n, design.els[selected]);
    }
  }

  @override
  bool shouldRepaint(_DesignElementsPainter old) =>
      !identical(old.design, design) ||
      old.selected != selected ||
      old.guide != guide ||
      old.version != version ||
      old.playhead != playhead;
}
