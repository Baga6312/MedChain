import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/features/auth/presentation/session_provider.dart';

class SplashPage extends ConsumerStatefulWidget {
  const SplashPage({super.key});

  @override
  ConsumerState<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends ConsumerState<SplashPage>
    with SingleTickerProviderStateMixin {
  bool _visible = false;
  late final AnimationController _bg;

  @override
  void initState() {
    super.initState();
    _bg = AnimationController(vsync: this, duration: const Duration(seconds: 8))
      ..repeat();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _visible = true);
    });
    _start();
  }

  @override
  void dispose() {
    _bg.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    // Lets the intro animation finish before the route decision.
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    final authenticated = ref.read(sessionProvider).valueOrNull != null;
    context.go(authenticated ? '/home' : '/login');
  }

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context)!;
    final color = Theme.of(context).colorScheme.primary;
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _bg,
              builder: (context, _) => CustomPaint(
                painter: _CheckerPainter(progress: _bg.value, color: color),
              ),
            ),
          ),
          Center(
            child: AnimatedOpacity(
              opacity: _visible ? 1 : 0,
              duration: const Duration(milliseconds: 700),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Hero(
                    tag: 'medchain-logo',
                    child: Opacity(
                      opacity: 0.9,
                      child: Image.asset(
                        'assets/images/logo.png',
                        width: 160,
                        height: 160,
                      ),
                    ),
                  ),
                  Text(
                    labels.appTitle,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(labels.splashTagline),
                  const SizedBox(height: 24),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 700),
                    width: _visible ? 160 : 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(4),
                    ),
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

class _CheckerPainter extends CustomPainter {
  const _CheckerPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const double tile = 28;
    final paint = Paint()..color = color.withValues(alpha: 0.06);
    final shift = progress * tile * 2;
    final startX = -tile * 2 + (shift % (tile * 2));
    final startY = -tile * 2 + (shift % (tile * 2));
    for (double y = startY; y < size.height + tile; y += tile) {
      for (double x = startX; x < size.width + tile; x += tile) {
        final ix = ((x - startX) / tile).round();
        final iy = ((y - startY) / tile).round();
        if ((ix + iy).isEven) {
          canvas.drawRect(Rect.fromLTWH(x, y, tile, tile), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CheckerPainter old) => old.progress != progress || old.color != color;
}
