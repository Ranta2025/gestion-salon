import 'package:flutter/material.dart';

import '../home_shell.dart';
import 'splash_screen.dart';

/// Root of the app: the branded splash, which then fades out over Inicio.
class SplashGate extends StatefulWidget {
  const SplashGate({super.key});

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  bool _done = false;
  bool _gone = false;

  @override
  Widget build(BuildContext context) {
    // Only the splash fades. Fading both would let the black window show
    // through while Inicio builds for the first time.
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_done) const HomeShell(key: ValueKey('home')),
        if (!_gone)
          IgnorePointer(
            key: const ValueKey('splash'),
            child: AnimatedOpacity(
              opacity: _done ? 0 : 1,
              duration: const Duration(milliseconds: 350),
              onEnd: () => setState(() => _gone = true),
              child: SplashScreen(onDone: () => setState(() => _done = true)),
            ),
          ),
      ],
    );
  }
}
