import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:video_player/video_player.dart';
import '../../app/app_controller.dart';
import '../../core/theme/palette.dart';
import '../../state/nav_cubit.dart';
import '../widgets/coin.dart';

/// Full-screen video splash (`assets/videos/splash.mp4`).
class SplashOverlay extends StatefulWidget {
  const SplashOverlay({super.key});

  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<SplashOverlay> {
  static const _bg = Color(0xFF000000);
  static const _asset = 'assets/videos/splash.mp4';

  VideoPlayerController? _controller;
  Timer? _fallbackTimer;
  bool _ready = false;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    // Safety fallback in case video playback cannot start on a device.
    _fallbackTimer = Timer(const Duration(seconds: 8), _dismiss);
    _initVideo();
  }

  Future<void> _initVideo() async {
    final controller = VideoPlayerController.asset(_asset);
    _controller = controller;
    try {
      await controller.initialize();
      if (!mounted) return;
      await controller.setLooping(false);
      await controller.setVolume(0);
      controller.addListener(_onTick);
      setState(() => _ready = true);
      await controller.play();
    } catch (_) {
      // If video fails to initialize (e.g. headless test), dismiss shortly.
      _fallbackTimer?.cancel();
      _fallbackTimer = Timer(const Duration(milliseconds: 1200), _dismiss);
    }
  }

  void _onTick() {
    final c = _controller;
    if (c == null || _dismissed) return;
    final v = c.value;
    if (v.hasError) {
      _dismiss();
      return;
    }
    if (v.isInitialized &&
        v.duration > Duration.zero &&
        (v.isCompleted ||
            v.position >= v.duration - const Duration(milliseconds: 80))) {
      _dismiss();
    }
  }

  void _dismiss() {
    if (_dismissed || !mounted) return;
    _dismissed = true;
    _fallbackTimer?.cancel();
    context.read<NavCubit>().dismissSplash();
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    final c = _controller;
    if (c != null) {
      c.removeListener(_onTick);
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    final size = c?.value.size;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _dismiss,
      child: ColoredBox(
        color: _bg,
        child: _ready && c != null && size != null && !size.isEmpty
            ? ClipRect(
                child: SizedBox.expand(
                  child: FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: size.width,
                      height: size.height,
                      child: VideoPlayer(c),
                    ),
                  ),
                ),
              )
            : const SizedBox.expand(),
      ),
    );
  }
}

/// A coin that spins around its vertical axis (`.cn`).
class FlippingCoin extends StatefulWidget {
  const FlippingCoin({super.key, required this.size});

  final double size;

  @override
  State<FlippingCoin> createState() => _FlippingCoinState();
}

class _FlippingCoinState extends State<FlippingCoin>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, child) => Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()..scale(math.cos(2 * math.pi * _c.value), 1.0),
            child: child),
        child: CoinIcon(size: widget.size),
      );
}

/// `PIL()`: the small "Loading…" pill shown while a tab loads.
class LoadingPill extends StatelessWidget {
  const LoadingPill({super.key});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Positioned(
      top: 64,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: pal.c,
              border: Border.all(color: pal.p),
              borderRadius: BorderRadius.circular(99),
              boxShadow: pal.sh,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const FlippingCoin(size: 16),
              const SizedBox(width: 6),
              Text('Loading…',
                  style: TextStyle(fontSize: 12, color: pal.tx)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// `FL()`: the full-screen slow-connection state.
class SlowNetworkOverlay extends StatelessWidget {
  const SlowNetworkOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Material(
      color: pal.bg,
      child: Container(
        width: double.infinity,
        height: double.infinity,
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const FlippingCoin(size: 56),
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text('Slow connection detected',
                style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4.2),
            child: Text('Still loading… please wait a moment.',
                textAlign: TextAlign.center,
                style: TextStyle(color: pal.mu)),
          ),
          const _SlidingBar(),
        ]),
      ),
    );
  }
}

class _SlidingBar extends StatefulWidget {
  const _SlidingBar();

  @override
  State<_SlidingBar> createState() => _SlidingBarState();
}

class _SlidingBarState extends State<_SlidingBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return Container(
      width: 180,
      height: 6,
      margin: const EdgeInsets.only(top: 10),
      decoration: BoxDecoration(
          color: pal.pl2, borderRadius: BorderRadius.circular(9)),
      clipBehavior: Clip.antiAlias,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final p = Curves.easeInOut.transform(_c.value);
          return Stack(children: [
            Positioned(
              left: -72 + (180 + 72) * p,
              width: 72,
              top: 0,
              bottom: 0,
              child: DecoratedBox(
                  decoration: BoxDecoration(
                      color: pal.p, borderRadius: BorderRadius.circular(9))),
            ),
          ]);
        },
      ),
    );
  }
}

/// `#toast`: transient message above the bottom tabs.
class ToastHost extends StatefulWidget {
  const ToastHost({super.key});

  @override
  State<ToastHost> createState() => _ToastHostState();
}

class _ToastHostState extends State<ToastHost> {
  String _message = '';
  bool _visible = false;
  Timer? _timer;
  late final ValueNotifier<ToastEvent?> _source;

  @override
  void initState() {
    super.initState();
    _source = context.read<AppController>().toasts;
    _source.addListener(_onToast);
  }

  void _onToast() {
    final e = _source.value;
    if (e == null) return;
    _timer?.cancel();
    setState(() {
      _message = e.message;
      _visible = true;
    });
    _timer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => _visible = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _source.removeListener(_onToast);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 84,
      child: IgnorePointer(
        child: AnimatedSlide(
          duration: const Duration(milliseconds: 250),
          offset: _visible ? Offset.zero : const Offset(0, .6),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 250),
            opacity: _visible ? 1 : 0,
            child: Center(
              child: Material(
                type: MaterialType.transparency,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                      color: Brand.toastBg,
                      borderRadius: BorderRadius.circular(12)),
                  child: Text(_message,
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                          color: Color(0xFFFCF4D3),
                          fontSize: 13,
                          height: 1.45)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
