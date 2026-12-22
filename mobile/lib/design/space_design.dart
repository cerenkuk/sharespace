import 'dart:math' as math;
import 'package:flutter/material.dart';

const spaceInk = Color(0xff202843);
const spaceBlue = Color(0xff5365dd);

ThemeData spaceTheme() {
  final scheme =
      ColorScheme.fromSeed(seedColor: spaceBlue, brightness: Brightness.light);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: SpacePageTransitions(),
      TargetPlatform.iOS: SpacePageTransitions(),
      TargetPlatform.windows: SpacePageTransitions(),
      TargetPlatform.macOS: SpacePageTransitions(),
      TargetPlatform.linux: SpacePageTransitions(),
    }),
    scaffoldBackgroundColor: Colors.transparent,
    fontFamily: 'sans-serif',
    textTheme: const TextTheme(
      headlineLarge: TextStyle(
          fontSize: 38,
          height: 1.12,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.5,
          color: spaceInk),
      headlineMedium: TextStyle(
          fontSize: 30,
          height: 1.18,
          fontWeight: FontWeight.w800,
          letterSpacing: -1,
          color: spaceInk),
      headlineSmall: TextStyle(
          fontSize: 24,
          height: 1.2,
          fontWeight: FontWeight.w700,
          letterSpacing: -.6,
          color: spaceInk),
      titleLarge:
          TextStyle(fontSize: 21, fontWeight: FontWeight.w700, color: spaceInk),
      bodyLarge: TextStyle(fontSize: 16, height: 1.5, color: spaceInk),
      bodyMedium:
          TextStyle(fontSize: 14, height: 1.45, color: Color(0xff59627b)),
    ),
    appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: spaceInk,
        elevation: 0,
        centerTitle: false),
    cardTheme: CardThemeData(
        color: Colors.white.withValues(alpha: .85),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
    drawerTheme: const DrawerThemeData(
        backgroundColor: Color(0xfff4f3fc),
        surfaceTintColor: Colors.transparent),
    navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white.withValues(alpha: .9),
        indicatorColor: const Color(0xffe1e3ff)),
    inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withValues(alpha: .85),
        contentPadding: const EdgeInsets.all(18),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: const BorderSide(color: Color(0xffe4e5ef)))),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
            minimumSize: const Size(0, 54),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            textStyle: const TextStyle(
                fontFamily: 'sans-serif',
                fontSize: 15,
                fontWeight: FontWeight.w700))),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 50),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18)))),
  );
}

class SpaceBackground extends StatefulWidget {
  const SpaceBackground({required this.child, this.animate = true, super.key});
  final Widget child;
  final bool animate;
  @override
  State<SpaceBackground> createState() => _SpaceBackgroundState();
}

class _SpaceBackgroundState extends State<SpaceBackground>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _motion =
      AnimationController(vsync: this, duration: const Duration(seconds: 22));
  bool _foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(SpaceBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.animate &&
        _foreground &&
        !MediaQuery.disableAnimationsOf(context)) {
      if (!_motion.isAnimating) _motion.repeat();
    } else {
      _motion.stop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _SpaceMotion(
      motion: _motion,
      child: Stack(children: [
        Positioned.fill(
            child:
                RepaintBoundary(child: CustomPaint(painter: _Aurora(_motion)))),
        widget.child,
      ]));
}

class _SpaceMotion extends InheritedWidget {
  const _SpaceMotion({required this.motion, required super.child});
  final Animation<double> motion;
  static Animation<double> of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SpaceMotion>()?.motion ??
      const AlwaysStoppedAnimation(0);
  @override
  bool updateShouldNotify(_SpaceMotion oldWidget) => oldWidget.motion != motion;
}

class _Aurora extends CustomPainter {
  _Aurora(this.motion) : super(repaint: motion);
  final Animation<double> motion;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
        Offset.zero & size, Paint()..color = const Color(0xffdde3f4));
    final t = motion.value * math.pi * 2;
    final blobs = [
      (
        Offset(size.width * (.15 + .25 * math.sin(t)), size.height * .15),
        const Color(0xff6399ed)
      ),
      (
        Offset(size.width * (.85 + .15 * math.cos(t)),
            size.height * (.4 + .15 * math.sin(t))),
        const Color(0xffad81d9)
      ),
      (
        Offset(size.width * .25, size.height * (.88 + .08 * math.cos(t))),
        const Color(0xff9897ac)
      ),
    ];
    for (final blob in blobs) {
      final radius = size.longestSide * .68;
      canvas.drawCircle(
          blob.$1,
          radius,
          Paint()
            ..shader = RadialGradient(colors: [
              blob.$2.withValues(alpha: .68),
              blob.$2.withValues(alpha: 0)
            ]).createShader(Rect.fromCircle(center: blob.$1, radius: radius)));
    }
  }

  @override
  bool shouldRepaint(_Aurora oldDelegate) => oldDelegate.motion != motion;
}

class SpaceArtwork extends StatelessWidget {
  const SpaceArtwork({this.height = 190, super.key});
  final double height;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: SizedBox(
          height: height,
          child: LayoutBuilder(
              builder: (_, box) =>
                  Stack(alignment: Alignment.center, children: [
                    Container(
                        width: height * .9,
                        height: height * .9,
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: Colors.white.withValues(alpha: .6),
                                width: 1.5))),
                    Transform.translate(
                        offset: Offset(-box.maxWidth * .24, 12),
                        child: Transform.rotate(
                            angle: -.18,
                            child: _object(Icons.headphones_rounded,
                                const Color(0xffdce9ff), 88))),
                    Transform.translate(
                        offset: Offset(box.maxWidth * .24, -8),
                        child: Transform.rotate(
                            angle: .16,
                            child: _object(Icons.camera_alt_rounded,
                                const Color(0xffe5dafb), 92))),
                    Transform.rotate(
                        angle: -.04,
                        child: _object(
                            Icons.chair_rounded, const Color(0xfff5f6ff), 116)),
                    Positioned(
                        top: 6,
                        right: box.maxWidth * .2,
                        child: const Icon(Icons.auto_awesome,
                            color: Color(0xff7762c8), size: 22)),
                  ]))));
  Widget _object(IconData icon, Color color, double size) => Container(
      width: size,
      height: size * 1.05,
      decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: [
            BoxShadow(
                color: const Color(0xff343e80).withValues(alpha: .12),
                blurRadius: 22,
                offset: const Offset(0, 12))
          ]),
      child: Icon(icon, size: size * .53, color: const Color(0xff5c60a1)));
}

class PressableCard extends StatefulWidget {
  const PressableCard(
      {required this.child,
      required this.onTap,
      this.color = Colors.white,
      super.key});
  final Widget child;
  final VoidCallback onTap;
  final Color color;
  @override
  State<PressableCard> createState() => _PressableCardState();
}

class _PressableCardState extends State<PressableCard> {
  bool _pressed = false;
  @override
  Widget build(BuildContext context) => AnimatedScale(
        scale: _pressed ? .97 : 1,
        duration: Duration(
            milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 120),
        curve: Curves.easeOut,
        child: Material(
            color: widget.color,
            borderRadius: BorderRadius.circular(22),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onHighlightChanged: (value) => setState(() => _pressed = value),
              onTap: widget.onTap,
              splashColor: spaceBlue.withValues(alpha: .18),
              highlightColor: spaceBlue.withValues(alpha: .08),
              child: widget.child,
            )),
      );
}

// Keep the shared background visible from the first transition frame.
class SpacePageTransitions extends PageTransitionsBuilder {
  const SpacePageTransitions();
  @override
  Widget buildTransitions<T>(
      PageRoute<T> route,
      BuildContext context,
      Animation<double> animation,
      Animation<double> secondaryAnimation,
      Widget child) {
    final page = Stack(fit: StackFit.expand, children: [
      RepaintBoundary(
          child: CustomPaint(painter: _Aurora(_SpaceMotion.of(context)))),
      child,
    ]);
    if (MediaQuery.disableAnimationsOf(context)) return page;
    return SlideTransition(
        position: Tween<Offset>(begin: const Offset(.08, 0), end: Offset.zero)
            .animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
        child: ScaleTransition(
            scale: Tween<double>(begin: .985, end: 1).animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
            child: page));
  }
}
