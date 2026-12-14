import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'onboarding_theme.dart';

/// Deterministic 32-bit seed hash for procedural starfields and constellations.
double seededUnit(int seed) {
  var x = seed & 0xFFFFFFFF;
  x = ((x ^ (x >> 16)) * 0x45D9F3B) & 0xFFFFFFFF;
  x = ((x ^ (x >> 16)) * 0x45D9F3B) & 0xFFFFFFFF;
  x = (x ^ (x >> 16)) & 0xFFFFFFFF;
  return (x >> 8) / 16777216.0;
}

class _BgStar {
  const _BgStar(this.nx, this.ny, this.phase, this.twinkleSpeed, this.alphaSeed);
  final double nx;
  final double ny;
  final double phase;
  final double twinkleSpeed;
  final double alphaSeed;
}

class _OrbStar {
  const _OrbStar({
    required this.ring,
    required this.angle0,
    required this.speed,
    required this.jitter,
    required this.size,
    required this.phase,
    required this.isGold,
    required this.isAccentSoft,
  });

  final int ring;
  final double angle0;
  final double speed;
  final double jitter;
  final double size;
  final double phase;
  final bool isGold;
  final bool isAccentSoft;
}

class _OrbEdge {
  const _OrbEdge(this.a, this.b, this.weight);
  final int a;
  final int b;
  final double weight;
}

/// Precomputed cosmic star & constellation geometry so `paint()` allocates minimally.
class _CosmicGeometry {
  _CosmicGeometry() {
    const counts = [68, 36, 14];
    var s = 20261206;
    for (var layer = 0; layer < 3; layer++) {
      final list = <_BgStar>[];
      for (var i = 0; i < counts[layer]; i++) {
        list.add(_BgStar(
          seededUnit(s++),
          seededUnit(s++),
          seededUnit(s++) * math.pi * 2,
          0.9 + seededUnit(s++) * 2.0,
          0.45 + seededUnit(s++) * 0.55,
        ));
      }
      bgLayers.add(list);
    }

    const ringRadii = [0.17, 0.31, 0.46, 0.61, 0.78, 0.96];
    const ringCounts = [28, 48, 70, 90, 116, 150];
    final ringOffsets = <int>[];
    for (var r = 0; r < ringRadii.length; r++) {
      ringOffsets.add(orbStars.length);
      final n = ringCounts[r];
      final dir = r.isEven ? 1.0 : -1.0;
      final baseSpeed = dir * (0.11 - r * 0.012);
      for (var i = 0; i < n; i++) {
        final theta = (i / n) * math.pi * 2 + (seededUnit(s++) - 0.5) * 0.06;
        final kindRoll = seededUnit(s++);
        orbStars.add(_OrbStar(
          ring: r,
          angle0: theta,
          speed: baseSpeed + (seededUnit(s++) - 0.5) * 0.025,
          jitter: 0.94 + seededUnit(s++) * 0.12,
          size: (r == 0 ? 1.9 : 1.05) + seededUnit(s++) * 1.45,
          phase: seededUnit(s++) * math.pi * 2,
          isGold: kindRoll > 0.92,
          isAccentSoft: kindRoll <= 0.92 && kindRoll > 0.35,
        ));
      }
    }

    for (var r = 0; r < ringRadii.length; r++) {
      final start = ringOffsets[r];
      final count = ringCounts[r];
      for (var i = 0; i < count; i++) {
        final idxA = start + i;
        final idxNext = start + ((i + 1) % count);
        if (seededUnit(s++) > 0.44) {
          orbEdges.add(_OrbEdge(idxA, idxNext, 0.35 + seededUnit(s++) * 0.45));
        }
        if (r + 1 < ringRadii.length && seededUnit(s++) > 0.75) {
          final nextStart = ringOffsets[r + 1];
          final nextCount = ringCounts[r + 1];
          final mapped = ((i / count) * nextCount).round() % nextCount;
          orbEdges.add(_OrbEdge(idxA, nextStart + mapped, 0.25 + seededUnit(s++) * 0.4));
        }
      }
    }
  }

  final List<List<_BgStar>> bgLayers = [];
  final List<_OrbStar> orbStars = [];
  final List<_OrbEdge> orbEdges = [];

  static const ringRadii = [0.17, 0.31, 0.46, 0.61, 0.78, 0.96];
}

/// Clean, smooth high-resolution cosmic Voice Orb canvas with stage-based color transitions.
class VoiceOrbBackdrop extends StatefulWidget {
  const VoiceOrbBackdrop({
    super.key,
    required this.stage,
    this.speaking = false,
    this.bright = false,
    this.orbVisibility = 1.0,
    this.orbScale = 1.0,
    this.centerYFactor,
    this.child,
  });

  final OrbStage stage;
  final bool speaking;
  final bool bright;
  final double orbVisibility;
  final double orbScale;
  final double? centerYFactor;
  final Widget? child;

  @override
  State<VoiceOrbBackdrop> createState() => _VoiceOrbBackdropState();
}

class _VoiceOrbBackdropState extends State<VoiceOrbBackdrop>
    with SingleTickerProviderStateMixin {
  static final _CosmicGeometry _geometry = _CosmicGeometry();

  late final Ticker _ticker;
  Duration? _lastElapsed;
  double _timeSec = 0.0;
  double _speakingSmooth = 0.0;
  double _brightSmooth = 0.0;

  late StagePalette _fromPalette;
  late StagePalette _toPalette;
  double _paletteElapsed = 1.6;
  static const double _paletteDuration = 1.6;

  @override
  void initState() {
    super.initState();
    _fromPalette = OnbPalettes.forStage(widget.stage);
    _toPalette = _fromPalette;
    _speakingSmooth = widget.speaking ? 1.0 : 0.0;
    _brightSmooth = widget.bright ? 1.0 : 0.0;
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void didUpdateWidget(covariant VoiceOrbBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stage != widget.stage) {
      final t = Curves.easeInOutCubic.transform(
        (_paletteElapsed / _paletteDuration).clamp(0.0, 1.0),
      );
      _fromPalette = StagePalette.lerp(_fromPalette, _toPalette, t);
      _toPalette = OnbPalettes.forStage(widget.stage);
      _paletteElapsed = 0.0;
    }
  }

  void _onTick(Duration elapsed) {
    final prev = _lastElapsed;
    _lastElapsed = elapsed;
    final dt = prev == null
        ? 0.016
        : ((elapsed - prev).inMicroseconds / 1000000.0).clamp(0.0, 0.05);

    _timeSec += dt;
    if (_paletteElapsed < _paletteDuration) {
      _paletteElapsed = (_paletteElapsed + dt).clamp(0.0, _paletteDuration);
    }

    final speakTarget = widget.speaking ? 1.0 : 0.0;
    final speakAlpha = 1.0 - math.exp(-dt / 0.28);
    _speakingSmooth += (speakTarget - _speakingSmooth) * speakAlpha;

    final brightTarget = widget.bright ? 1.0 : 0.0;
    final brightAlpha = 1.0 - math.exp(-dt / 0.45);
    _brightSmooth += (brightTarget - _brightSmooth) * brightAlpha;

    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Curves.easeInOutCubic.transform(
      (_paletteElapsed / _paletteDuration).clamp(0.0, 1.0),
    );
    final palette = StagePalette.lerp(_fromPalette, _toPalette, t);

    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: _VoiceOrbPainter(
              geometry: _geometry,
              palette: palette,
              timeSec: _timeSec,
              speakingLevel: _speakingSmooth,
              brightLevel: _brightSmooth,
              orbVisibility: widget.orbVisibility,
              orbScale: widget.orbScale,
              centerYFactor: widget.centerYFactor,
            ),
            child: const SizedBox.expand(),
          ),
          if (widget.child != null) widget.child!,
        ],
      ),
    );
  }
}

class _VoiceOrbPainter extends CustomPainter {
  _VoiceOrbPainter({
    required this.geometry,
    required this.palette,
    required this.timeSec,
    required this.speakingLevel,
    required this.brightLevel,
    required this.orbVisibility,
    required this.orbScale,
    required this.centerYFactor,
  });

  final _CosmicGeometry geometry;
  final StagePalette palette;
  final double timeSec;
  final double speakingLevel;
  final double brightLevel;
  final double orbVisibility;
  final double orbScale;
  final double? centerYFactor;

  static const _auroraPeriods = [44.0, 58.0, 50.0, 68.0];
  static const _auroraCx = [0.16, 0.85, 0.26, 0.78];
  static const _auroraCy = [0.18, 0.34, 0.66, 0.84];
  static const _auroraSizes = [0.42, 0.38, 0.44, 0.36];

  static const _layerSpeeds = [1.0, 2.2, 4.2];
  static const _layerWidths = [0.85, 1.25, 1.8];
  static const _layerAlphas = [0.40, 0.60, 0.85];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    final fullRect = Offset.zero & size;

    // 1. Multi-stop smooth deep cosmic gradient
    final skyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          palette.skyTop,
          Color.lerp(palette.skyTop, palette.skyMid, 0.55)!,
          palette.skyMid,
          palette.skyBot,
        ],
        stops: const [0.0, 0.32, 0.68, 1.0],
      ).createShader(fullRect);
    canvas.drawRect(fullRect, skyPaint);

    // 2. Smooth drifting nebula & aurora radial washes
    final aurDim = (palette.auroraDim * (0.88 + 0.14 * brightLevel)).clamp(0.0, 1.0);
    if (aurDim > 0.01) {
      for (var i = 0; i < 4; i++) {
        final period = _auroraPeriods[i];
        final dx = 0.04 * math.sin(2 * math.pi * timeSec / period + i);
        final dy = 0.03 * math.cos(2 * math.pi * timeSec / (period * 1.15) + i * 1.7);
        final ax = (_auroraCx[i] + dx) * w;
        final ay = (_auroraCy[i] + dy) * h;
        final ar = _auroraSizes[i] * math.max(w, h) * 1.2;
        final c = palette.auroras[i];
        final scaled = c.withOpacity((c.opacity * aurDim).clamp(0.0, 1.0));
        final rect = Rect.fromCenter(center: Offset(ax, ay), width: ar * 1.4, height: ar);
        final aurPaint = Paint()
          ..shader = RadialGradient(
            colors: [
              scaled,
              scaled.withOpacity(scaled.opacity * 0.45),
              scaled.withOpacity(0.0),
            ],
            stops: const [0.0, 0.5, 1.0],
          ).createShader(rect);
        canvas.drawOval(rect, aurPaint);
      }
    }

    // 3. Soft glowing parallax starfield (3 depth layers, clean halo on near stars)
    final starVis = (palette.starDim * (0.85 + 0.35 * brightLevel)).clamp(0.0, 1.0);
    if (starVis > 0.01) {
      final starPaint = Paint()..style = PaintingStyle.fill;
      final glowPaint = Paint()..style = PaintingStyle.fill;
      for (var l = 0; l < 3; l++) {
        final layer = geometry.bgLayers[l];
        final speed = _layerSpeeds[l];
        final radius = _layerWidths[l];
        final baseAlpha = _layerAlphas[l] * starVis;
        for (var i = 0; i < layer.length; i++) {
          final st = layer[i];
          final sx = st.nx * w;
          final driftY = (st.ny * h - timeSec * speed) % h;
          final sy = driftY < 0 ? driftY + h : driftY;
          final twinkle = 0.65 + 0.35 * math.sin(timeSec * st.twinkleSpeed + st.phase);
          final alpha = (baseAlpha * st.alphaSeed * twinkle).clamp(0.0, 1.0);
          final center = Offset(sx, sy);

          if (l == 2) {
            final haloR = radius * 3.8;
            glowPaint.shader = RadialGradient(
              colors: [
                palette.accentSoft.withOpacity(alpha * 0.35),
                palette.accentSoft.withOpacity(0.0),
              ],
            ).createShader(Rect.fromCircle(center: center, radius: haloR));
            canvas.drawCircle(center, haloR, glowPaint);
          }

          starPaint.color = Color.lerp(OnbColors.white, palette.accentSoft, 0.35)!
              .withOpacity(alpha);
          canvas.drawCircle(center, radius, starPaint);
        }
      }
    }

    // 4. Smooth bottom horizon aurora reflection
    final horizonRadius = w * 0.95;
    final horizonCenter = Offset(w * 0.5, h * 1.04);
    final horizonRect = Rect.fromCircle(center: horizonCenter, radius: horizonRadius);
    final hColor = palette.horizonColor;
    canvas.drawCircle(
      horizonCenter,
      horizonRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            hColor.withOpacity((hColor.opacity * (0.9 + 0.25 * speakingLevel)).clamp(0.0, 1.0)),
            hColor.withOpacity(hColor.opacity * 0.35),
            hColor.withOpacity(0.0),
          ],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(horizonRect),
    );

    // 5 & 6. Center luminous Voice Orb & orbital rings
    final cx = w * 0.5;
    final cy = (centerYFactor ?? (h >= w ? 0.40 : 0.38)) * h;
    final bigR = math.min(w * 0.46, (h * 0.35) / 0.82) * orbScale;

    final orbitScale = 0.45 + 0.55 * orbVisibility;
    final orbitAlpha = (palette.orbitDim * 0.22 * orbitScale).clamp(0.0, 1.0);
    if (orbitAlpha > 0.005) {
      final orbitStroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.95
        ..color = palette.accentSoft.withOpacity(orbitAlpha);
      final satPaint = Paint()..style = PaintingStyle.fill;

      for (var k = 0; k < 2; k++) {
        final tilt = (k == 0 ? 0.31 : -0.38) + timeSec * (k == 0 ? 0.045 : -0.036);
        final rx = bigR * (k == 0 ? 1.16 : 1.05);
        final ry = rx * (k == 0 ? 0.38 : 0.32);
        canvas.save();
        canvas.translate(cx, cy);
        canvas.rotate(tilt);
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2),
          orbitStroke,
        );

        final satAngle = timeSec * (k == 0 ? 0.52 : -0.44) + k * 2.2;
        final sx = rx * math.cos(satAngle);
        final sy = ry * math.sin(satAngle);
        satPaint.color = (k == 0 ? palette.accentSoft : OnbColors.gold)
            .withOpacity((0.75 * palette.orbitDim * orbitScale).clamp(0.0, 1.0));
        canvas.drawCircle(Offset(sx, sy), 2.4, satPaint);
        canvas.restore();
      }
    }

    final effectiveOrb = (palette.orbDim * orbVisibility).clamp(0.0, 1.0);
    if (effectiveOrb > 0.01) {
      final pts = List<Offset>.filled(geometry.orbStars.length, Offset.zero);
      final minDim = math.min(w, h);
      final speakPulseAmp = 0.05 * speakingLevel;

      for (var i = 0; i < geometry.orbStars.length; i++) {
        final st = geometry.orbStars[i];
        final rNorm = _CosmicGeometry.ringRadii[st.ring];
        final breath = 1.0 + 0.018 * math.sin(timeSec * 1.4 - st.ring * 0.6);
        final speakRipple = 1.0 + speakPulseAmp * math.sin(timeSec * 6.8 - st.ring * 0.75);
        final rx = bigR * rNorm * st.jitter * breath * speakRipple;
        final ry = rx * 0.82;
        final theta = st.angle0 + timeSec * st.speed;
        pts[i] = Offset(cx + rx * math.cos(theta), cy + ry * math.sin(theta));
      }

      final edgePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.65;
      for (final edge in geometry.orbEdges) {
        final a = (0.10 + 0.12 * speakingLevel) * edge.weight * effectiveOrb;
        edgePaint.color = palette.accentSoft.withOpacity(a.clamp(0.0, 1.0));
        canvas.drawLine(pts[edge.a], pts[edge.b], edgePaint);
      }

      final dotPaint = Paint()..style = PaintingStyle.fill;
      for (var i = 0; i < geometry.orbStars.length; i++) {
        final st = geometry.orbStars[i];
        final twinkle = 0.65 + 0.35 * math.sin(timeSec * 2.4 + st.phase);
        final alpha = ((0.35 + 0.55 * twinkle + 0.25 * speakingLevel) * effectiveOrb).clamp(0.0, 1.0);
        final color = st.isGold
            ? OnbColors.gold
            : (st.isAccentSoft ? palette.accentSoft : OnbColors.white);
        dotPaint.color = color.withOpacity(alpha);
        final rad = st.size *
            (0.65 + 0.25 * speakingLevel) *
            (minDim / 390.0).clamp(0.85, 1.3) *
            orbScale.clamp(0.68, 1.0);
        canvas.drawCircle(pts[i], rad, dotPaint);
      }

      // Luminous outer halo & clean inner core
      final haloR = bigR * (0.58 + 0.22 * speakingLevel + 0.03 * math.sin(timeSec * 3.1));
      final coreR = bigR * (0.16 + 0.08 * speakingLevel + 0.015 * math.sin(timeSec * 4.5));
      final center = Offset(cx, cy);
      final haloRect = Rect.fromCircle(center: center, radius: haloR);
      final haloColor = Color.lerp(palette.accentDeep, palette.accent, 0.55 + 0.25 * speakingLevel)!;

      canvas.drawCircle(
        center,
        haloR,
        Paint()
          ..shader = RadialGradient(
            colors: [
              haloColor.withOpacity(((0.46 + 0.32 * speakingLevel) * effectiveOrb).clamp(0.0, 1.0)),
              haloColor.withOpacity((0.16 * effectiveOrb).clamp(0.0, 1.0)),
              haloColor.withOpacity(0.0),
            ],
            stops: const [0.0, 0.48, 1.0],
          ).createShader(haloRect),
      );

      final coreRect = Rect.fromCircle(center: center, radius: coreR);
      canvas.drawCircle(
        center,
        coreR,
        Paint()
          ..shader = RadialGradient(
            colors: [
              OnbColors.white.withOpacity((0.94 * effectiveOrb).clamp(0.0, 1.0)),
              palette.accentSoft.withOpacity((0.76 * effectiveOrb).clamp(0.0, 1.0)),
              palette.accent.withOpacity(0.0),
            ],
            stops: const [0.0, 0.54, 1.0],
          ).createShader(coreRect),
      );
    }

    // 7. Smooth shooting star every 9.0 seconds
    final meteorSlot = (timeSec / 9.0).floor();
    final meteorPhase = timeSec - meteorSlot * 9.0;
    if (meteorPhase >= 0.0 && meteorPhase < 1.15) {
      final p = meteorPhase / 1.15;
      final sx = w * (0.18 + 0.58 * seededUnit(meteorSlot + 71));
      final sy = h * (0.08 + 0.22 * seededUnit(meteorSlot + 137));
      final travel = math.min(w, h) * 0.42;
      final head = Offset(sx + p * travel, sy + p * travel * 0.46);
      final tailLen = travel * 0.28 * (1.0 - p * 0.35);
      final tail = Offset(head.dx - tailLen, head.dy - tailLen * 0.46);
      final fade = math.sin(p * math.pi).clamp(0.0, 1.0);
      final meteorPaint = Paint()
        ..strokeWidth = 1.7
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          colors: [
            OnbColors.white.withOpacity(0.0),
            palette.accentSoft.withOpacity(0.80 * fade),
            OnbColors.white.withOpacity(0.95 * fade),
          ],
        ).createShader(Rect.fromPoints(tail, head));
      canvas.drawLine(tail, head, meteorPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _VoiceOrbPainter oldDelegate) => true;
}
