part of '../main.dart';

class XwToolApp extends StatelessWidget {
  const XwToolApp({super.key});

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF1A73E8);

    return MaterialApp(
      title: 'XW Tool',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        splashFactory: InkRipple.splashFactory,
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF8FAFD),
        cardTheme: CardThemeData(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: const BorderSide(color: Color(0xFFE3E7EE)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFFDADCE0)),
          ),
        ),
      ),
      home: const StartupGate(),
    );
  }
}

class _ReadableFlutterError extends StatelessWidget {
  const _ReadableFlutterError({required this.details});

  final FlutterErrorDetails details;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4F2),
        border: Border.all(color: const Color(0xFFD93025)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        details.exceptionAsString(),
        maxLines: 8,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: const Color(0xFFD93025),
          fontFamily: 'Menlo',
        ),
      ),
    );
  }
}

class StartupGate extends StatefulWidget {
  const StartupGate({super.key});

  static const splashDuration = Duration(seconds: 3);

  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate>
    with SingleTickerProviderStateMixin {
  late final AnimationController _splashTransition;
  Timer? _splashTimer;
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    _splashTransition = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
      value: 1,
    );
    _splashTimer = Timer(StartupGate.splashDuration, () async {
      await _splashTransition.reverse();
      if (mounted) {
        setState(() => _showSplash = false);
      }
    });
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    _splashTransition.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const HomePage(key: Key('home_page')),
        if (_showSplash) StartupPage(transition: _splashTransition),
      ],
    );
  }
}

class StartupPage extends StatelessWidget {
  const StartupPage({required this.transition, super.key});

  final Animation<double> transition;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('startup_page'),
      body: Stack(
        fit: StackFit.expand,
        children: [
          _StartupBackground(transition: transition),
          Center(child: _StartupLogoTransition(transition: transition)),
        ],
      ),
    );
  }
}

class _StartupBackground extends StatelessWidget {
  const _StartupBackground({required this.transition});

  final Animation<double> transition;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: transition,
      builder: (context, child) {
        final opacity = Curves.easeOutCubic.transform(transition.value);
        return Opacity(opacity: opacity, child: child);
      },
      child: const Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xFFFAF7F7),
                  Color(0xFFEFF4FF),
                  Color(0xFFFBFCFF),
                  Color(0xFFF7F8FA),
                ],
                stops: [0, 0.34, 0.68, 1],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(-0.5, -0.44),
                radius: 0.8,
                colors: [Color(0x5CF3DCE5), Color(0x00F3DCE5)],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0.54, -0.56),
                radius: 0.78,
                colors: [Color(0x70DDE8FF), Color(0x00DDE8FF)],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x00FFFFFF), Color(0xDFFFFFFF)],
                stops: [0.28, 1],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StartupLogoTransition extends StatelessWidget {
  const _StartupLogoTransition({required this.transition});

  final Animation<double> transition;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      key: const Key('startup_logo_alpha_wipe'),
      animation: transition,
      builder: (context, child) {
        final value = transition.value.clamp(0.0, 1.0);
        final opacity = Curves.easeInOutCubic.transform(value);
        final wipe = Curves.easeInOutCubic.transform(1 - value);
        final feather = 0.22;
        final edge = wipe * (1 + feather * 2) - feather;
        final start = (edge - feather).clamp(0.0, 1.0);
        final end = (edge + feather).clamp(0.0, 1.0);

        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) {
            if (value >= 0.999) {
              return const LinearGradient(
                colors: [Colors.white, Colors.white],
              ).createShader(bounds);
            }
            if (value <= 0.001) {
              return const LinearGradient(
                colors: [Colors.transparent, Colors.transparent],
              ).createShader(bounds);
            }

            return LinearGradient(
              begin: Alignment.bottomLeft,
              end: Alignment.topRight,
              colors: const [
                Colors.transparent,
                Colors.transparent,
                Colors.white,
                Colors.white,
              ],
              stops: [0, start, end, 1],
            ).createShader(bounds);
          },
          child: Opacity(opacity: opacity, child: child),
        );
      },
      child: const _StartupLogo(),
    );
  }
}

class _StartupLogo extends StatelessWidget {
  const _StartupLogo();

  @override
  Widget build(BuildContext context) {
    final style = _logoStyle(context);
    return Stack(
      alignment: Alignment.center,
      children: [
        ImageFiltered(
          key: const Key('startup_logo_blur'),
          imageFilter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Opacity(
            opacity: 0.42,
            child: RichText(
              text: TextSpan(
                text: 'xw',
                style: style.copyWith(color: const Color(0xFF1A73E8)),
              ),
            ),
          ),
        ),
        Semantics(
          label: 'XW Tool',
          child: Text('xw', style: style),
        ),
      ],
    );
  }
}

TextStyle _logoStyle(BuildContext context) {
  return Theme.of(context).textTheme.displayLarge?.copyWith(
        fontSize: 76,
        height: 0.88,
        fontWeight: FontWeight.w800,
        fontStyle: FontStyle.italic,
        letterSpacing: 0,
        color: const Color(0xFF202124),
        shadows: const [
          Shadow(
            color: Color(0x1A1A73E8),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ) ??
      const TextStyle(
        fontSize: 76,
        height: 0.88,
        fontWeight: FontWeight.w800,
        fontStyle: FontStyle.italic,
        letterSpacing: 0,
        color: Color(0xFF202124),
      );
}
