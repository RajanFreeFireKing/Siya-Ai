import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'onboarding_theme.dart';

/// Deterministic 32-bit seed hash matching the celestial procedural starfields.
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
    required this.isIce,
  });

  final int ring;
  final double angle0;
  final double speed;
  final double jitter;
  final double size;
  final double phase;
  final bool isGold;
  final bool isIce;
}

class _OrbEdge {
  const _OrbEdge(this.a, this.b, this.weight);
  final int a;
  final int b;
  final double weight;
}

/// Precomputed cosmic star & constellation geometry so paint() allocates minimally.
class _CosmicGeometry {
  _CosmicGeometry() {
    // 3 background parallax star layers: counts [80, 40, 14]
    const counts = [80, 40, 14];
    var s = 20261206;
    for (var layer = 0; layer < 3; layer++) {
      final list = <_BgStar>[];
      for (var i = 0; i < counts[layer]; i++) {
        list.add(_BgStar(
          seededUnit(s++),
          seededUnit(s++),
          seededUnit(s++) * math.pi * 2,
          0.9 + seededUnit(s++) * 2.1,
          0.45 + seededUnit(s++) * 0.55,
        ));
      }
      bgLayers.add(list);
    }

    // 6 orb constellation rings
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
          isGold: kindRoll > 0.91,
          isIce: kindRoll <= 0.91 && kindRoll > 0.38,
        ));
      }
    }

    // Build intra-ring and radial constellation edges
    for (var r = 0; r < ringRadii.length; r++) {
      final start = ringOffsets[r];
      final count = ringCounts[r];
      for (var i = 0; i < count; i++) {
        final idxA = start + i;
        final idxNext = start + ((i + 1) % count);
        if (seededUnit(s++) > 0.42) {
          orbEdges.add(_OrbEdge(idxA, idxNext, 0.35 + seededUnit(s++) * 0.45));
        }
        if (r + 1 < ringRadii.length && seededUnit(s++) > 0.74) {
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

/// Persistent animated cosmic Voice Orb canvas shared across the Intro Film and Setup Wizard.
class VoiceOrbBackdrop extends StatefulWidget {
  const VoiceOrbBackdrop({
    super.key,
    required this.stage,
    this.speaking = false,
    this.bright = false,
    this.orbVisibility = 1.0,
    this.centerYFactor,
    this.child,
  });

  final OrbStage stage;
  final bool speaking;
  final bool bright;
  final double orbVisibility;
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
  double _paletteElapsed = 1.8;
  static const double _paletteDuration = 1.8;

  ui.Image? _grainImage;

  @override
  void initState() {
    super.initState();
    _fromPalette = OnbPalettes.forStage(widget.stage);
    _toPalette = _fromPalette;
    _speakingSmooth = widget.speaking ? 1.0 : 0.0;
    _brightSmooth = widget.bright ? 1.0 : 0.0;
    _ticker = createTicker(_onTick)..start();
    _buildGrainTexture();
  }

  Future<void> _buildGrainTexture() async {
    const dim = 96;
    final bytes = Uint8List(dim * dim * 4);
    var seed = 918273;
    for (var i = 0; i < dim * dim; i++) {
      final v = seededUnit(seed++);
      final idx = i * 4;
      final lum = v > 0.5 ? 255 : 18;
      final alpha = (seededUnit(seed++) * 18).round();
      bytes[idx] = lum;
      bytes[idx + 1] = lum;
      bytes[idx + 2] = lum;
      bytes[idx + 3] = alpha;
    }
    ui.decodeImageFromPixels(
      bytes,
      dim,
      dim,
      ui.PixelFormat.rgba8888,
      (img) {
        if (mounted) {
          setState(() => _grainImage = img);
        } else {
          img.dispose();
        }
      },
    );
  }

  @override
  void didUpdateWidget(covariant VoiceOrbBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stage != widget.stage) {
      final t = Curves.easeInOutCubic.transform((_paletteElapsed / _paletteDuration).clamp(0.0, 1.0));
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

    // Exponential smoothing matching Nk2 (tau = 0.30s speaking, 0.45s brightness)
    final speakTarget = widget.speaking ? 1.0 : 0.0;
    final speakAlpha = 1.0 - math.exp(-dt / 0.30);
    _speakingSmooth += (speakTarget - _speakingSmooth) * speakAlpha;

    final brightTarget = widget.bright ? 1.0 : 0.0;
    final brightAlpha = 1.0 - math.exp(-dt / 0.45);
    _brightSmooth += (brightTarget - _brightSmooth) * brightAlpha;

    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    _grainImage?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Curves.easeInOutCubic.transform((_paletteElapsed / _paletteDuration).clamp(0.0, 1.0));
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
              centerYFactor: widget.centerYFactor,
              grainImage: _grainImage,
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
    required this.centerYFactor,
    required this.grainImage,
  });

  final _CosmicGeometry geometry;
  final StagePalette palette;
  final double timeSec;
  final double speakingLevel;
  final double brightLevel;
  final double orbVisibility;
  final double? centerYFactor;
  final ui.Image? grainImage;

  static const _auroraPeriods = [47.0, 61.0, 53.0, 71.0];
  static const _auroraCx = [0.18, 0.86, 0.30, 0.78];
  static const _auroraCy = [0.20, 0.36, 0.64, 0.82];
  static const _auroraSizes = [0.34, 0.30, 0.36, 0.28];

  static const _layerSpeeds = [1.2, 2.6, 5.0];
  static const _layerWidths = [0.9, 1.4, 2.1];
  static const _layerAlphas = [0.42, 0.62, 0.85];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    final fullRect = Offset.zero & size;

    // 1. Deep-space vertical sky gradient
    final skyPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [palette.skyTop, palette.skyMid, palette.skyBot],
        stops: const [0.0, 0.52, 1.0],
      ).createShader(fullRect);
    canvas.drawRect(fullRect, skyPaint);

    // 2. 4 slow-drifting Aurora ellipses
    final aurDim = (palette.auroraDim * (0.85 + 0.15 * brightLevel)).clamp(0.0, 1.0);
    if (aurDim > 0.01) {
      for (var i = 0; i < 4; i++) {
        final period = _auroraPeriods[i];
        final dx = 0.045 * math.sin(2 * math.pi * timeSec / period + i);
        final dy = 0.035 * math.cos(2 * math.pi * timeSec / (period * 1.13) + i * 1.7);
        final ax = (_auroraCx[i] + dx) * w;
        final ay = (_auroraCy[i] + dy) * h;
        final ar = _auroraSizes[i] * math.max(w, h) * 1.25;
        final c = palette.auroras[i];
        final scaled = c.withOpacity((c.opacity * aurDim).clamp(0.0, 1.0));
        final rect = Rect.fromCenter(center: Offset(ax, ay), width: ar * 1.45, height: ar);
        final aurPaint = Paint()
          ..shader = RadialGradient(
            colors: [scaled, scaled.withOpacity(0.0)],
          ).createShader(rect);
        canvas.drawOval(rect, aurPaint);
      }
    }

    // 3. Background parallax starfield (3 layers)
    final starVis = (palette.starDim * (0.8 + 0.4 * brightLevel)).clamp(0.0, 1.0);
    if (starVis > 0.01) {
      final starPaint = Paint()..style = PaintingStyle.fill;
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
          final twinkle = 0.68 + 0.32 * math.sin(timeSec * st.twinkleSpeed + st.phase);
          final alpha = (baseAlpha * st.alphaSeed * twinkle).clamp(0.0, 1.0);
          starPaint.color = OnbColors.soft.withOpacity(alpha);
          canvas.drawCircle(Offset(sx, sy), radius, starPaint);
        }
      }
    }

    // 4. Bottom Horizon Glow
    final horizonRadius = w * 0.9;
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
            hColor.withOpacity(0.0),
          ],
        ).createShader(horizonRect),
    );

    // 5 & 6. Center orb geometry
    final cx = w * 0.5;
    final cy = (centerYFactor ?? (h >= w ? 0.40 : 0.38)) * h;
    final bigR = math.min(w * 0.47, (h * 0.36) / 0.82);

    // Counter-rotating orbital ellipses
    final orbitAlpha = (palette.orbitDim * 0.16 * orbVisibility).clamp(0.0, 1.0);
    if (orbitAlpha > 0.005) {
      final orbitStroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..color = OnbColors.ice.withOpacity(orbitAlpha);
      final satPaint = Paint()..style = PaintingStyle.fill;

      for (var k = 0; k < 2; k++) {
        final tilt = (k == 0 ? 0.31 : -0.38) + timeSec * (k == 0 ? 0.045 : -0.036);
        final rx = bigR * (k == 0 ? 1.14 : 1.04);
        final ry = rx * (k == 0 ? 0.38 : 0.32);
        canvas.save();
        canvas.translate(cx, cy);
        canvas.rotate(tilt);
        canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2), orbitStroke);

        // Orbiting satellite node
        final satAngle = timeSec * (k == 0 ? 0.52 : -0.44) + k * 2.2;
        final sx = rx * math.cos(satAngle);
        final sy = ry * math.sin(satAngle);
        satPaint.color = (k == 0 ? OnbColors.ice : OnbColors.gold)
            .withOpacity((0.65 * palette.orbitDim * orbVisibility).clamp(0.0, 1.0));
        canvas.drawCircle(Offset(sx, sy), 2.3, satPaint);
        canvas.restore();
      }
    }

    // Constellation orb mesh + speaking core
    final effectiveOrb = (palette.orbDim * orbVisibility).clamp(0.0, 1.0);
    if (effectiveOrb > 0.01) {
      final pts = List<Offset>.filled(geometry.orbStars.length, Offset.zero);
      final minDim = math.min(w, h);
      final speakPulseAmp = 0.045 * speakingLevel;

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

      // Constellation edges
      final edgePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.65;
      for (final edge in geometry.orbEdges) {
        final a = (0.09 + 0.11 * speakingLevel) * edge.weight * effectiveOrb;
        edgePaint.color = OnbColors.ice.withOpacity(a.clamp(0.0, 1.0));
        canvas.drawLine(pts[edge.a], pts[edge.b], edgePaint);
      }

      // Constellation stars
      final dotPaint = Paint()..style = PaintingStyle.fill;
      for (var i = 0; i < geometry.orbStars.length; i++) {
        final st = geometry.orbStars[i];
        final twinkle = 0.65 + 0.35 * math.sin(timeSec * 2.4 + st.phase);
        final alpha = ((0.34 + 0.55 * twinkle + 0.25 * speakingLevel) * effectiveOrb).clamp(0.0, 1.0);
        final color = st.isGold
            ? OnbColors.gold
            : (st.isIce ? OnbColors.ice : OnbColors.white);
        dotPaint.color = color.withOpacity(alpha);
        final rad = st.size * (0.72 + 0.28 * speakingLevel) * (minDim / 390.0).clamp(0.85, 1.35);
        canvas.drawCircle(pts[i], rad, dotPaint);
      }

      // Central speaking halo & radiant orb core
      final haloR = bigR * (0.56 + 0.22 * speakingLevel + 0.03 * math.sin(timeSec * 3.1));
      final coreR = bigR * (0.16 + 0.09 * speakingLevel + 0.015 * math.sin(timeSec * 4.5));
      final haloRect = Rect.fromCircle(center: Offset(cx, cy), radius: haloR);
      final haloColor = Color.lerp(OnbColors.primary, OnbColors.ice, 0.35 + 0.35 * speakingLevel)!;
      canvas.drawCircle(
        Offset(cx, cy),
        haloR,
        Paint()
          ..shader = RadialGradient(
            colors: [
              haloColor.withOpacity(((0.42 + 0.34 * speakingLevel) * effectiveOrb).clamp(0.0, 1.0)),
              haloColor.withOpacity((0.14 * effectiveOrb).clamp(0.0, 1.0)),
              haloColor.withOpacity(0.0),
            ],
            stops: const [0.0, 0.46, 1.0],
          ).createShader(haloRect),
      );

      final coreRect = Rect.fromCircle(center: Offset(cx, cy), radius: coreR);
      canvas.drawCircle(
        Offset(cx, cy),
        coreR,
        Paint()
          ..shader = RadialGradient(
            colors: [
              OnbColors.white.withOpacity((0.92 * effectiveOrb).clamp(0.0, 1.0)),
              OnbColors.ice.withOpacity((0.72 * effectiveOrb).clamp(0.0, 1.0)),
              OnbColors.primary.withOpacity(0.0),
            ],
            stops: const [0.0, 0.55, 1.0],
          ).createShader(coreRect),
      );
    }

    // 7. Shooting star every 9.0 seconds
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
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          colors: [
            OnbColors.white.withOpacity(0.0),
            OnbColors.ice.withOpacity(0.75 * fade),
            OnbColors.white.withOpacity(0.95 * fade),
          ],
        ).createShader(Rect.fromPoints(tail, head));
      canvas.drawLine(tail, head, meteorPaint);
    }

    // 8. Film grain overlay (repeating 96x96 shader)
    final grain = grainImage;
    if (grain != null) {
      final shader = ImageShader(
        grain,
        TileMode.repeated,
        TileMode.repeated,
        Matrix4.identity().storage,
      );
      canvas.drawRect(
        fullRect,
        Paint()
          ..shader = shader
          ..color = const Color(0xFFFFFFFF).withOpacity(0.75),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _VoiceOrbPainter oldDelegate) => true;
}
