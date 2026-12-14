import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'onboarding_theme.dart';

class _SkyStar {
  const _SkyStar({
    required this.xFrac,
    required this.yFrac,
    required this.radius,
    required this.phase,
    required this.speed,
    required this.baseAlpha,
    required this.accentTinted,
  });

  final double xFrac;
  final double yFrac;
  final double radius;
  final double phase;
  final double speed;
  final double baseAlpha;
  final bool accentTinted;
}

class _OrbVertex {
  const _OrbVertex({
    required this.angle,
    required this.ring,
    required this.radiusFrac,
    required this.speed,
    required this.size,
    required this.isGold,
    required this.isAccentSoft,
  });

  final double angle;
  final int ring;
  final double radiusFrac;
  final double speed;
  final double size;
  final bool isGold;
  final bool isAccentSoft;
}

List<_SkyStar> _buildSkyStars() {
  final rng = math.Random(202607);
  return List<_SkyStar>.generate(96, (int i) {
    final big = i % 9 == 0;
    return _SkyStar(
      xFrac: rng.nextDouble(),
      yFrac: rng.nextDouble(),
      radius: big ? 1.55 + rng.nextDouble() * 0.9 : 0.55 + rng.nextDouble() * 0.85,
      phase: rng.nextDouble() * math.pi * 2,
      speed: 0.7 + rng.nextDouble() * 1.4,
      baseAlpha: big ? 0.45 + rng.nextDouble() * 0.35 : 0.16 + rng.nextDouble() * 0.34,
      accentTinted: i % 4 == 0,
    );
  }, growable: false);
}

List<_OrbVertex> _buildOrbVertices() {
  final rng = math.Random(1013);
  final list = <_OrbVertex>[];
  const counts = <int>[10, 16, 22];
  const radii = <double>[0.42, 0.70, 0.98];
  const speeds = <double>[0.18, -0.11, 0.065];
  for (int r = 0; r < counts.length; r++) {
    final c = counts[r];
    for (int i = 0; i < c; i++) {
      final frac = i / c + (rng.nextDouble() - 0.5) * 0.03;
      list.add(
        _OrbVertex(
          angle: frac * math.pi * 2,
          ring: r,
          radiusFrac: radii[r] + (rng.nextDouble() - 0.5) * 0.07,
          speed: speeds[r],
          size: r == 0
              ? 2.2 + rng.nextDouble() * 1.0
              : (r == 1 ? 1.7 + rng.nextDouble() * 0.8 : 1.3 + rng.nextDouble() * 0.7),
          isGold: (r == 0 && i % 4 == 0) || (r == 1 && i % 7 == 0),
          isAccentSoft: i % 2 == 0,
        ),
      );
    }
  }
  return List<_OrbVertex>.unmodifiable(list);
}

final List<_SkyStar> _skyStars = _buildSkyStars();
final List<_OrbVertex> _orbVertices = _buildOrbVertices();

/// Smooth, grain-free cosmic backdrop with stage-reactive palettes, starfield,
/// nebula aurora glows, and luminous Voice Orb constellation.
class VoiceOrbBackdrop extends StatefulWidget {
  const VoiceOrbBackdrop({
    super.key,
    required this.stage,
    this.speaking = false,
    this.amp = 0.0,
    this.orbDim = 0.55,
    this.centerYFactor = 0.44,
    this.auraRadiusFactor = 0.36,
  });

  final OnbStage stage;
  final bool speaking;
  final double amp;
  final double orbDim;
  final double centerYFactor;
  final double auraRadiusFactor;

  @override
  State<VoiceOrbBackdrop> createState() => _VoiceOrbBackdropState();
}

class _VoiceOrbBackdropState extends State<VoiceOrbBackdrop>
    with TickerProviderStateMixin {
  late final Ticker _ticker;
  late final AnimationController _paletteCtrl;
  late OnbStagePalette _fromPalette;
  late OnbStagePalette _toPalette;
  double _timeSec = 0.0;
  double _smoothAmp = 0.0;

  @override
  void initState() {
    super.initState();
    _fromPalette = OnbPalettes.forStage(widget.stage);
    _toPalette = _fromPalette;
    _paletteCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
      value: 1.0,
    );
    _ticker = createTicker((Duration elapsed) {
      if (!mounted) return;
      final t = elapsed.inMicroseconds / 1000000.0;
      final targetAmp =
          widget.speaking ? math.max(0.26, widget.amp.clamp(0.0, 1.0)) : 0.0;
      _smoothAmp += (targetAmp - _smoothAmp) * 0.16;
      setState(() => _timeSec = t);
    })
      ..start();
  }

  @override
  void didUpdateWidget(covariant VoiceOrbBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stage != widget.stage) {
      _fromPalette = OnbStagePalette.lerp(
        _fromPalette,
        _toPalette,
        _paletteCtrl.value,
      );
      _toPalette = OnbPalettes.forStage(widget.stage);
      _paletteCtrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _paletteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final eased = Curves.easeInOutCubic.transform(_paletteCtrl.value);
    final palette = OnbStagePalette.lerp(_fromPalette, _toPalette, eased);
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _CosmicBackdropPainter(
            palette: palette,
            timeSec: _timeSec,
            smoothAmp: _smoothAmp,
            orbDim: widget.orbDim,
            centerYFactor: widget.centerYFactor,
            auraRadiusFactor: widget.auraRadiusFactor,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _CosmicBackdropPainter extends CustomPainter {
  const _CosmicBackdropPainter({
    required this.palette,
    required this.timeSec,
    required this.smoothAmp,
    required this.orbDim,
    required this.centerYFactor,
    required this.auraRadiusFactor,
  });

  final OnbStagePalette palette;
  final double timeSec;
  final double smoothAmp;
  final double orbDim;
  final double centerYFactor;
  final double auraRadiusFactor;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;

    // 1. Rich multi-stop cosmic vertical background
    final bgPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          palette.bgTop,
          palette.bgMid,
          palette.bgBottom,
        ],
        stops: const <double>[0.0, 0.52, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, bgPaint);

    final cx = w * 0.5;
    final cy = h * centerYFactor;
    final minDim = math.min(w, h);

    // 2. Smooth ambient nebula / aurora radial glows (zero static/noise)
    final topGlowCenter = Offset(cx + math.sin(timeSec * 0.25) * w * 0.08, h * 0.16);
    canvas.drawCircle(
      topGlowCenter,
      minDim * 0.68,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            palette.auroraSecondary.withOpacity(0.14),
            palette.auroraPrimary.withOpacity(0.05),
            Colors.transparent,
          ],
          stops: const <double>[0.0, 0.48, 1.0],
        ).createShader(Rect.fromCircle(center: topGlowCenter, radius: minDim * 0.68)),
    );

    final orbCenter = Offset(cx, cy);
    final auraR = minDim * (auraRadiusFactor + 0.12 + smoothAmp * 0.06);
    canvas.drawCircle(
      orbCenter,
      auraR,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            palette.auroraPrimary.withOpacity(0.24 + smoothAmp * 0.12),
            palette.auroraSecondary.withOpacity(0.10),
            Colors.transparent,
          ],
          stops: const <double>[0.0, 0.55, 1.0],
        ).createShader(Rect.fromCircle(center: orbCenter, radius: auraR)),
    );

    final botGlowCenter = Offset(cx - math.cos(timeSec * 0.2) * w * 0.1, h * 0.90);
    canvas.drawCircle(
      botGlowCenter,
      minDim * 0.60,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            palette.auroraPrimary.withOpacity(0.12),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: botGlowCenter, radius: minDim * 0.60)),
    );

    // 3. Soft twinkling starfield
    final starPaint = Paint()..style = PaintingStyle.fill;
    for (final st in _skyStars) {
      final tw = 0.55 + 0.45 * math.sin(timeSec * st.speed + st.phase);
      final alpha = (st.baseAlpha * tw).clamp(0.0, 0.9);
      starPaint.color =
          (st.accentTinted
                  ? Color.lerp(OnbColors.white, palette.accentSoft, 0.45)!
                  : OnbColors.white)
              .withOpacity(alpha);
      canvas.drawCircle(
        Offset(st.xFrac * w, st.yFrac * h),
        st.radius,
        starPaint,
      );
    }

    // 4. Optional Voice Orb constellation (hidden cleanly during Intro Film when orbDim == 0)
    final effectiveOrb = orbDim.clamp(0.0, 1.0);
    if (effectiveOrb <= 0.01) return;

    final maxR = minDim * auraRadiusFactor;
    final breath = 1.0 + math.sin(timeSec * 1.9) * 0.03 + smoothAmp * 0.075;

    // Subtle concentric orbital ellipses
    final orbitPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    for (int k = 0; k < 3; k++) {
      final rr = maxR * (0.44 + k * 0.28) * breath;
      orbitPaint.color = (k == 0 ? palette.accentSoft : palette.accent)
          .withOpacity((0.14 - k * 0.03) * effectiveOrb);
      canvas.drawOval(
        Rect.fromCenter(center: orbCenter, width: rr * 2.1, height: rr * 1.72),
        orbitPaint,
      );
    }

    // Compute rotated constellation vertex points
    final pts = List<Offset>.generate(_orbVertices.length, (int i) {
      final v = _orbVertices[i];
      final a = v.angle + timeSec * v.speed;
      final r = maxR * v.radiusFrac * breath;
      return Offset(cx + math.cos(a) * r, cy + math.sin(a) * r * 0.88);
    }, growable: false);

    // Web lines connecting ring-to-ring neighbors
    final linePaint = Paint()..strokeWidth = 0.85;
    for (int i = 0; i < _orbVertices.length; i++) {
      final v = _orbVertices[i];
      if (v.ring == 0) {
        linePaint.color = palette.accentSoft
            .withOpacity((0.18 + smoothAmp * 0.14) * effectiveOrb);
        canvas.drawLine(orbCenter, pts[i], linePaint);
      }
      for (int j = i + 1; j < _orbVertices.length; j++) {
        final d = (pts[i] - pts[j]).distance;
        final threshold = maxR * 0.36;
        if (d < threshold) {
          final falloff = (1.0 - d / threshold);
          linePaint.color = palette.accent
              .withOpacity(0.16 * falloff * effectiveOrb);
          canvas.drawLine(pts[i], pts[j], linePaint);
        }
      }
    }

    // Vertex nodes
    final nodePaint = Paint()..style = PaintingStyle.fill;
    for (int i = 0; i < _orbVertices.length; i++) {
      final v = _orbVertices[i];
      final baseCol = v.isGold
          ? OnbColors.gold
          : (v.isAccentSoft ? palette.accentSoft : OnbColors.white);
      final tw = 0.65 + 0.35 * math.sin(timeSec * 2.2 + v.angle);
      nodePaint.color = baseCol.withOpacity(0.82 * tw * effectiveOrb);
      canvas.drawCircle(pts[i], v.size, nodePaint);
    }

    // Central luminous core sphere + soft wave halo
    final coreR = 13.0 + smoothAmp * 7.0;
    final haloR = coreR * (3.8 + smoothAmp * 1.6);
    canvas.drawCircle(
      orbCenter,
      haloR,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            OnbColors.white.withOpacity(0.68 * effectiveOrb),
            palette.accentSoft.withOpacity(0.40 * effectiveOrb),
            palette.accent.withOpacity(0.16 * effectiveOrb),
            Colors.transparent,
          ],
          stops: const <double>[0.0, 0.25, 0.58, 1.0],
        ).createShader(Rect.fromCircle(center: orbCenter, radius: haloR)),
    );
    canvas.drawCircle(
      orbCenter,
      coreR,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            OnbColors.white.withOpacity(0.96 * effectiveOrb),
            palette.accentSoft.withOpacity(0.88 * effectiveOrb),
            palette.accent.withOpacity(0.25 * effectiveOrb),
          ],
          stops: const <double>[0.0, 0.55, 1.0],
        ).createShader(Rect.fromCircle(center: orbCenter, radius: coreR)),
    );
  }

  @override
  bool shouldRepaint(covariant _CosmicBackdropPainter oldDelegate) => true;
}
