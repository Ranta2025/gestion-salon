import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';

/// Branded splash shown right after the native one. It starts exactly as the
/// native splash ends (same color, same mark, same size and place), so the
/// hand-off is not visible, and then the name and the bar come in.
///
/// Calls [onDone] when the animation ends. With the system animations turned
/// off Flutter shortens it to an instant.
class SplashScreen extends StatefulWidget {
  final VoidCallback onDone;

  const SplashScreen({super.key, required this.onDone});

  /// Decodes the mark of [palette], to be awaited before `runApp`. Images load in the
  /// background: without this the first frame lacks it and it blinks.
  static Future<void> preload(AppPalette palette) {
    final done = Completer<void>();
    final stream =
        AssetImage(palette.brandMark).resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    void finish() {
      if (!done.isCompleted) done.complete();
      stream.removeListener(listener);
    }

    listener = ImageStreamListener(
      (image, _) {
        image.dispose();
        finish();
      },
      onError: (_, _) => finish(),
    );
    stream.addListener(listener);
    return done.future;
  }

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  /// Same size as the native splash image: a 640 px canvas at 4x.
  static const double _markSize = 160;

  late final AnimationController _controller;
  late final Animation<double> _entrance;
  late final Animation<double> _progress;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) widget.onDone();
      });
    _entrance = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.05, 0.5, curve: Curves.easeOutCubic),
    );
    _progress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.2, 0.95, curve: Curves.easeInOut),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: colors.brand.computeLuminance() > 0.4
          ? SystemUiOverlayStyle.dark
          : SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: colors.brand,
        body: Stack(
          fit: StackFit.expand,
          children: [
            FadeTransition(
              opacity: _entrance,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: colors.brandGradient,
                  ),
                ),
              ),
            ),
            // The equal halves keep the mark centered, where the native one is.
            Column(
              children: [
                const Spacer(),
                Image(
                  image: AssetImage(colors.brandMark),
                  width: _markSize,
                  height: _markSize,
                ),
                Expanded(
                  child: FadeTransition(
                    opacity: _entrance,
                    child: SlideTransition(
                      position: Tween(
                        begin: const Offset(0, 0.06),
                        end: Offset.zero,
                      ).animate(_entrance),
                      child: _Caption(progress: _progress),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Caption extends StatelessWidget {
  final Animation<double> progress;

  const _Caption({required this.progress});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 16),
        Text(
          'Gestión Salón',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            color: context.colors.onBrand,
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: 120,
          child: AnimatedBuilder(
            animation: progress,
            builder: (_, _) => LinearProgressIndicator(
              value: progress.value,
              minHeight: 4,
              borderRadius: BorderRadius.circular(4),
              color: context.colors.goal,
              backgroundColor: context.colors.onBrand.withValues(alpha: 0.2),
              semanticsLabel: 'Cargando',
            ),
          ),
        ),
      ],
    );
  }
}
