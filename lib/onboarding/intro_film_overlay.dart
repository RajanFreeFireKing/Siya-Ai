import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../bridge/siya_bridge.dart';
import 'hud_animated_text.dart';
import 'onboarding_theme.dart';
import 'voice_orb_backdrop.dart';

class _CapabilitySpec {
  const _CapabilitySpec(this.icon, this.labelHi, this.labelEn, this.color);
  final IconData icon;
  final String labelHi;
  final String labelEn;
  final Color color;
}

const List<_CapabilitySpec> _kCapabilities = [
  _CapabilitySpec(Icons.call_rounded, 'Calls', 'Calls', Color(0xFF38BDF8)),
  _CapabilitySpec(Icons.chat_bubble_rounded, 'Messages', 'Messages', Color(0xFF818CF8)),
  _CapabilitySpec(Icons.apps_rounded, 'Apps', 'Apps', Color(0xFF2DD4BF)),
  _CapabilitySpec(Icons.location_on_rounded, 'Maps', 'Maps', Color(0xFFFBBF24)),
  _CapabilitySpec(Icons.camera_alt_rounded, 'Vision', 'Vision', Color(0xFFF472B6)),
  _CapabilitySpec(Icons.notifications_active_rounded, 'Alerts', 'Alerts', Color(0xFF60A5FA)),
  _CapabilitySpec(Icons.phone_android_rounded, 'Screen', 'Screen', Color(0xFFA78BFA)),
];

/// Full 30-second audio-synced celestial Intro Film with frosted Glassmorphism HUD & SIYA emblem.
class IntroFilmOverlay extends StatefulWidget {
  const IntroFilmOverlay({
    super.key,
    required this.bridge,
    required this.lang,
    required this.muted,
    required this.onLangChanged,
    required this.onMuteToggled,
    required this.onFinished,
  });

  final SiyaBridge bridge;
  final String lang;
  final bool muted;
  final ValueChanged<String> onLangChanged;
  final VoidCallback onMuteToggled;
  final VoidCallback onFinished;

  @override
  State<IntroFilmOverlay> createState() => _IntroFilmOverlayState();
}

class _IntroFilmOverlayState extends State<IntroFilmOverlay>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration? _lastTick;

  bool _started = false;
  bool _exiting = false;
  double _idleSec = 0.0;
  double _filmSec = 0.0;
  double _syncAccum = 0.0;
  bool _syncInFlight = false;

  int _activeLine = 0;

  @override
  void initState() {
    super.initState();
    widget.bridge.prepareIntroAudio(widget.lang);
    widget.bridge.setIntroMuted(widget.muted);
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void didUpdateWidget(covariant IntroFilmOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.muted != widget.muted) {
      widget.bridge.setIntroMuted(widget.muted);
    }
    if (oldWidget.lang != widget.lang) {
      if (_started) {
        widget.bridge.switchIntroLanguage(widget.lang);
      } else {
        widget.bridge.prepareIntroAudio(widget.lang);
      }
    }
  }

  void _onTick(Duration elapsed) {
    final prev = _lastTick;
    _lastTick = elapsed;
    final dt = prev == null
        ? 0.016
        : ((elapsed - prev).inMicroseconds / 1000000.0).clamp(0.0, 0.05);

    _idleSec += dt;
    if (_started) {
      _filmSec += dt;
      _syncAccum += dt;
      if (_syncAccum >= 0.22 && _filmSec < 31.0 && !_syncInFlight && !_exiting) {
        _syncAccum = 0.0;
        _syncAudioClock();
      }
      _updateLineIndex();
    }

    if (mounted) setState(() {});
  }

  Future<void> _syncAudioClock() async {
    _syncInFlight = true;
    try {
      final posMs = await widget.bridge.getIntroPositionMs();
      if (!mounted || !_started || _exiting) return;
      final audioSec = posMs / 1000.0;
      if (audioSec > 0.05 && audioSec < 30.2 && (audioSec - _filmSec).abs() > 0.06) {
        _filmSec = audioSec;
      }
    } catch (_) {}
    _syncInFlight = false;
  }

  void _updateLineIndex() {
    final t = _filmSec;
    int nextLine;
    if (t >= 25.3) {
      nextLine = 4;
    } else if (t >= 18.6 && t < 23.6) {
      nextLine = 3;
    } else if (t >= 12.0 && t < 17.6) {
      nextLine = 2;
    } else if (t >= 2.0 && t < 11.4) {
      nextLine = 1;
    } else {
      nextLine = 0;
    }
    if (nextLine != _activeLine) {
      _activeLine = nextLine;
    }
  }

  Future<void> _handleTouchStart() async {
    if (_started || _exiting) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _started = true;
      _filmSec = 0.0;
      _activeLine = 0;
    });
    await widget.bridge.markIntroStarted();
    await widget.bridge.setIntroMuted(widget.muted);
    await widget.bridge.startIntroAudio(widget.lang);
  }

  Future<void> _handleBeginPressed() async {
    if (_exiting) return;
    setState(() => _exiting = true);
    HapticFeedback.lightImpact();
    await widget.bridge.finishIntroAudio();
    await widget.bridge.markIntroSeen();
    if (mounted) widget.onFinished();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  double _smoothStep(double a, double b, double x) {
    final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
  }

  @override
  Widget build(BuildContext context) {
    const palette = OnbPalettes.film;
    final media = MediaQuery.of(context);
    final w = media.size.width;
    final h = media.size.height;
    final cx = w * 0.5;
    final cy = (h >= w ? 0.36 : 0.34) * h;
    final bigR = math.min(w * 0.45, (h * 0.34) / 0.82);

    var shakeX = 0.0;
    var shakeY = 0.0;
    if (_started && _filmSec >= 12.0 && _filmSec <= 12.8) {
      final dtDrop = _filmSec - 12.0;
      final amp = 6.0 * math.exp(-dtDrop * 6.5);
      shakeX = amp * math.sin(dtDrop * 58.0);
      shakeY = amp * math.cos(dtDrop * 47.0);
    }

    final capRadius = math.min(w * 0.34, h * 0.21);
    final collapseT = _started ? _smoothStep(18.6, 22.8, _filmSec) : 0.0;
    final brandAppear =
        _started ? Curves.easeOutCubic.transform(_smoothStep(23.9, 25.0, _filmSec)) : 0.0;
    final ctaAppear =
        _started ? Curves.easeOutCubic.transform(_smoothStep(26.7, 27.6, _filmSec)) : 0.0;

    return Stack(
      fit: StackFit.expand,
      children: [
        // Stage canvas + damped impact shake
        Transform.translate(
          offset: Offset(shakeX, shakeY),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: _IntroChoreographyPainter(
                  started: _started,
                  idleSec: _idleSec,
                  filmSec: _filmSec,
                  center: Offset(cx, cy),
                  bigR: bigR,
                  capRadius: capRadius,
                  collapseT: collapseT,
                  palette: palette,
                ),
                child: const SizedBox.expand(),
              ),
              if (_started && _filmSec >= 12.2 && _filmSec <= 22.95)
                ..._buildCapabilityIcons(cx, cy, capRadius, collapseT),
            ],
          ),
        ),

        // Full-screen tap capture before intro starts
        if (!_started)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _handleTouchStart,
              child: const SizedBox.expand(),
            ),
          ),

        // Pre-touch prompt frosted glass pill ("Roshni ko chhuo")
        if (!_started)
          Positioned(
            left: 36,
            right: 36,
            top: cy + bigR * 0.45,
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: 0.78 + 0.22 * math.sin(_idleSec * 2.2),
                duration: Duration.zero,
                child: Center(
                  child: FrostedGlassContainer(
                    borderRadius: 24,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                    accentColor: palette.accent,
                    highlighted: true,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          OnbStrings.touchPrompt(widget.lang),
                          textAlign: TextAlign.center,
                          style: OnbType.hudStatement.copyWith(
                            fontSize: 22,
                            letterSpacing: 1.0,
                            color: palette.accentSoft,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          OnbStrings.touchSub(widget.lang),
                          textAlign: TextAlign.center,
                          style: OnbType.label.copyWith(color: OnbColors.soft),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

        // Stylish Futuristic SIYA Glass Emblem Reveal (24.0s+)
        if (_started && brandAppear > 0.01)
          Positioned(
            left: 24,
            right: 24,
            top: cy + bigR * 0.34,
            child: IgnorePointer(
              child: Opacity(
                opacity: brandAppear,
                child: Transform.translate(
                  offset: Offset(0, 18.0 * (1.0 - brandAppear)),
                  child: _SiyaFuturisticEmblem(timeSec: _filmSec),
                ),
              ),
            ),
          ),

        // Frosted Glass Caption Pill for Film Lines 1..4
        if (_started && _activeLine != 0)
          Positioned(
            left: 20,
            right: 20,
            bottom: media.padding.bottom + (ctaAppear > 0.05 ? 114 : 46),
            child: IgnorePointer(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 400),
                child: _buildLineWidget(_activeLine, palette),
              ),
            ),
          ),

        // Primary Glowing Glass-Gradient CTA ("Chalo, shuru karte hain")
        if (_started && ctaAppear > 0.01)
          Positioned(
            left: 28,
            right: 28,
            bottom: media.padding.bottom + 34,
            child: Opacity(
              opacity: ctaAppear,
              child: Transform.translate(
                offset: Offset(0, 24.0 * (1.0 - ctaAppear)),
                child: GlowingGlassButton(
                  label: OnbStrings.filmCta(widget.lang),
                  accentColor: palette.accent,
                  deepColor: palette.accentDeep,
                  pulse: 0.5 + 0.5 * math.sin(_filmSec * 2.8),
                  icon: Icons.arrow_forward_rounded,
                  onTap: _handleBeginPressed,
                ),
              ),
            ),
          ),

        // Top HUD Controls (Mute glass circle + HI/EN glass pill — zero Skip button)
        Positioned(
          top: media.padding.top + 10,
          left: 16,
          right: 16,
          child: Row(
            children: [
              GlassIconPillButton(
                icon: widget.muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                iconColor: widget.muted ? OnbColors.muted : OnbColors.white,
                accentColor: palette.accent,
                onTap: widget.onMuteToggled,
              ),
              const Spacer(),
              GlassLanguagePill(
                lang: widget.lang,
                accentColor: palette.accent,
                onChanged: widget.onLangChanged,
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildCapabilityIcons(
    double cx,
    double cy,
    double capRadius,
    double collapseT,
  ) {
    final collapseEase = Curves.easeInCubic.transform(collapseT);
    final spiralAngle = collapseT * collapseT * 2.6;
    final currentRadius = capRadius * (1.0 - collapseEase);
    final widgets = <Widget>[];

    for (var i = 0; i < _kCapabilities.length; i++) {
      final spec = _kCapabilities[i];
      final popStart = 12.22 + i * 0.22;
      final popRaw = ((_filmSec - popStart) / 0.65).clamp(0.0, 1.0);
      if (popRaw <= 0.0) continue;

      final popScale = Curves.easeOutBack.transform(popRaw);
      final alpha = (popRaw.clamp(0.0, 1.0) * (1.0 - collapseEase)).clamp(0.0, 1.0);
      if (alpha <= 0.01) continue;

      final baseAngle = -math.pi / 2 + i * (2 * math.pi / _kCapabilities.length);
      final bob = 4.0 * math.sin(_filmSec * 2.2 + i * 1.1) * (1.0 - collapseEase);
      final angle = baseAngle + spiralAngle;
      final r = currentRadius * popScale.clamp(0.0, 1.12);
      final ix = cx + r * math.cos(angle);
      final iy = cy + r * math.sin(angle) + bob;

      widgets.add(
        Positioned(
          left: ix - 34,
          top: iy - 34,
          child: IgnorePointer(
            child: Opacity(
              opacity: alpha,
              child: Transform.scale(
                scale: popScale * (1.0 - 0.55 * collapseEase),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipOval(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color.alphaBlend(
                              Colors.white.withOpacity(0.10),
                              const Color(0x99060D1E),
                            ),
                            border: Border.all(
                              color: spec.color.withOpacity(0.75),
                              width: 1.3,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: spec.color.withOpacity(0.42),
                                blurRadius: 16,
                              ),
                            ],
                          ),
                          child: Icon(spec.icon, color: spec.color, size: 22),
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      widget.lang == 'en' ? spec.labelEn : spec.labelHi,
                      style: OnbType.label.copyWith(
                        fontSize: 11.5,
                        color: OnbColors.white,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        shadows: OnbType.softTextShadow,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    return widgets;
  }

  Widget _buildLineWidget(int line, StagePalette palette) {
    final (keyStr, text, durMs, style) = switch (line) {
      1 => ('line_1_${widget.lang}', OnbStrings.filmLine1(widget.lang), 8800, OnbType.filmStatement),
      2 => ('line_2_${widget.lang}', OnbStrings.filmLine2(widget.lang), 5200, OnbType.filmStatement),
      3 => ('line_3_${widget.lang}', OnbStrings.filmLine3(widget.lang), 4800, OnbType.filmStatement),
      _ => ('line_4_${widget.lang}', OnbStrings.filmLine4(widget.lang), 2200, OnbType.hudStatement),
    };

    return KeyedSubtree(
      key: ValueKey(keyStr),
      child: FrostedGlassContainer(
        borderRadius: 22,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        accentColor: palette.accent,
        fillOpacity: 0.08,
        child: HudAnimatedText(
          text: text,
          durationMs: durMs,
          style: style,
          accentColor: palette.accentSoft,
          deepAccentColor: palette.accentDeep,
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _IntroChoreographyPainter extends CustomPainter {
  _IntroChoreographyPainter({
    required this.started,
    required this.idleSec,
    required this.filmSec,
    required this.center,
    required this.bigR,
    required this.capRadius,
    required this.collapseT,
    required this.palette,
  });

  final bool started;
  final double idleSec;
  final double filmSec;
  final Offset center;
  final double bigR;
  final double capRadius;
  final double collapseT;
  final StagePalette palette;

  double _smooth(double a, double b, double x) {
    final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    if (!started) {
      final breath = 0.5 + 0.5 * math.sin(idleSec * 2.2);
      final haloR = bigR * (0.32 + 0.09 * breath);
      canvas.drawCircle(
        center,
        haloR,
        Paint()
          ..shader = RadialGradient(
            colors: [
              palette.accentSoft.withOpacity(0.60 + 0.2 * breath),
              palette.accent.withOpacity(0.28),
              palette.accentDeep.withOpacity(0.0),
            ],
            stops: const [0.0, 0.45, 1.0],
          ).createShader(Rect.fromCircle(center: center, radius: haloR)),
      );
      canvas.drawCircle(
        center,
        7.0 + 2.5 * breath,
        Paint()..color = OnbColors.white.withOpacity(0.98),
      );
      return;
    }

    final t = filmSec;
    final wakeAlpha = _smooth(0.0, 2.0, t);

    // 1. Pre-drop outward wake ripples (0.3s, 0.75s, 1.2s)
    for (var i = 0; i < 3; i++) {
      final start = 0.25 + i * 0.45;
      if (t >= start && t <= start + 1.8) {
        final p = (t - start) / 1.8;
        final rad = bigR * (0.12 + p * 0.92);
        canvas.drawCircle(
          center,
          rad,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6 * (1.0 - p)
            ..color = palette.accentSoft.withOpacity(0.55 * (1.0 - p)),
        );
      }
    }

    // 2. 6-ring constellation wakeup
    final postCollapseDim = t < 18.6
        ? 1.0
        : (t < 23.5 ? 1.0 - _smooth(18.6, 22.8, t) : _smooth(23.5, 25.0, t));
    final ringFade = (wakeAlpha * postCollapseDim).clamp(0.0, 1.0);

    if (ringFade > 0.01) {
      const radii = [0.17, 0.31, 0.46, 0.61, 0.78, 0.96];
      const counts = [16, 24, 34, 42, 54, 66];
      final dotPaint = Paint()..style = PaintingStyle.fill;
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7;

      for (var r = 0; r < radii.length; r++) {
        final rReveal = _smooth(0.15 * r, 0.15 * r + 1.2, t);
        if (rReveal <= 0.01) continue;
        final rx = bigR * radii[r] * rReveal;
        final ry = rx * 0.82;
        ringPaint.color = palette.accentSoft.withOpacity(0.14 * ringFade * rReveal);
        canvas.drawOval(
          Rect.fromCenter(center: center, width: rx * 2, height: ry * 2),
          ringPaint,
        );

        final dir = r.isEven ? 1.0 : -1.0;
        final omega = dir * (0.14 - r * 0.014);
        final count = counts[r];
        for (var i = 0; i < count; i++) {
          final theta = (i / count) * math.pi * 2 + t * omega;
          final px = center.dx + rx * math.cos(theta);
          final py = center.dy + ry * math.sin(theta);
          final tw = 0.65 + 0.35 * math.sin(t * 2.8 + i * 0.7 + r);
          dotPaint.color = ((i % 7 == 0) ? OnbColors.gold : palette.accentSoft)
              .withOpacity((0.62 * ringFade * rReveal * tw).clamp(0.0, 1.0));
          canvas.drawCircle(Offset(px, py), (i % 5 == 0 ? 2.0 : 1.2), dotPaint);
        }
      }
    }

    // 3. 44 Inward Constellation Pulses between 1.6s .. 11.8s
    if (t >= 1.6 && t <= 12.1) {
      final pulsePaint = Paint()..style = PaintingStyle.fill;
      final rayPaint = Paint()..strokeWidth = 1.2;
      const life = 0.85;
      for (var i = 0; i < 44; i++) {
        final spawn = 1.6 + (i / 44.0) * 9.5;
        if (t < spawn || t > spawn + life) continue;
        final p = (t - spawn) / life;
        final ease = Curves.easeInCubic.transform(p);
        final ang = seededUnit(i * 313 + 7) * math.pi * 2;
        final startR = bigR * (0.88 + 0.16 * seededUnit(i * 197 + 3));
        final curR = startR * (1.0 - ease);
        final head = Offset(center.dx + curR * math.cos(ang), center.dy + curR * math.sin(ang) * 0.82);
        final tailR = math.min(startR, curR + 18.0);
        final tail = Offset(center.dx + tailR * math.cos(ang), center.dy + tailR * math.sin(ang) * 0.82);
        final alpha = math.sin(p * math.pi).clamp(0.0, 1.0);

        rayPaint.shader = LinearGradient(
          colors: [palette.accentSoft.withOpacity(0.0), OnbColors.white.withOpacity(0.85 * alpha)],
        ).createShader(Rect.fromPoints(tail, head));
        canvas.drawLine(tail, head, rayPaint);
        pulsePaint.color = OnbColors.white.withOpacity(0.92 * alpha);
        canvas.drawCircle(head, 1.9, pulsePaint);
      }
    }

    // 4. Filaments connecting center core to the 7 capability badges
    if (t >= 12.2 && t <= 22.9) {
      final collapseEase = Curves.easeInCubic.transform(collapseT);
      final spiralAngle = collapseT * collapseT * 2.6;
      final linePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25;

      for (var i = 0; i < _kCapabilities.length; i++) {
        final popStart = 12.22 + i * 0.22;
        final popRaw = ((t - popStart) / 0.65).clamp(0.0, 1.0);
        if (popRaw <= 0.0) continue;
        final baseAngle = -math.pi / 2 + i * (2 * math.pi / _kCapabilities.length);
        final angle = baseAngle + spiralAngle;
        final r = capRadius * (1.0 - collapseEase) * Curves.easeOutBack.transform(popRaw).clamp(0.0, 1.12);
        final p = Offset(center.dx + r * math.cos(angle), center.dy + r * math.sin(angle));
        final spec = _kCapabilities[i];
        final alpha = (0.42 * popRaw * (1.0 - collapseEase)).clamp(0.0, 1.0);
        linePaint.shader = LinearGradient(
          colors: [
            palette.accentSoft.withOpacity(alpha * 0.85),
            spec.color.withOpacity(alpha),
          ],
        ).createShader(Rect.fromPoints(center, p));
        canvas.drawLine(center, p, linePaint);
      }
    }

    // 5. 12.0s Drop Impact Flash + Shockwave Ring
    if (t >= 12.0 && t <= 13.2) {
      final dtDrop = t - 12.0;
      if (dtDrop <= 0.6) {
        final flashAlpha = (0.48 * math.exp(-dtDrop * 6.0)).clamp(0.0, 1.0);
        canvas.drawRect(
          Offset.zero & size,
          Paint()..color = palette.accentSoft.withOpacity(flashAlpha),
        );
      }
      final waveP = (dtDrop / 1.15).clamp(0.0, 1.0);
      final waveR = math.min(w, h) * 0.92 * Curves.easeOutCubic.transform(waveP);
      canvas.drawCircle(
        center,
        waveR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.2 * (1.0 - waveP)
          ..color = OnbColors.white.withOpacity(0.88 * (1.0 - waveP)),
      );
    }

    // 6. Central Core Progression
    var coreScale = 1.0;
    var bloomGlow = 0.0;
    if (t >= 18.6 && t < 23.5) {
      coreScale = 1.0 - 0.55 * _smooth(19.0, 23.0, t);
    } else if (t >= 23.5) {
      bloomGlow = math.exp(-(t - 23.5) * 2.4).clamp(0.0, 1.0);
      coreScale = 0.45 + 0.72 * _smooth(23.5, 24.4, t);
    }

    final voicePulse = t < 29.5
        ? (0.08 * math.sin(t * 7.4).abs())
        : (0.04 * math.sin(t * 2.2).abs());
    final haloR = bigR * (0.48 + 0.35 * bloomGlow + voicePulse) * coreScale;
    final coreR = bigR * (0.14 + 0.06 * bloomGlow) * coreScale;

    final haloColor = Color.lerp(palette.accent, OnbColors.gold, bloomGlow * 0.55)!;
    canvas.drawCircle(
      center,
      haloR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            haloColor.withOpacity((0.58 + 0.30 * bloomGlow).clamp(0.0, 1.0)),
            palette.accentSoft.withOpacity((0.22 + 0.14 * bloomGlow).clamp(0.0, 1.0)),
            haloColor.withOpacity(0.0),
          ],
          stops: const [0.0, 0.48, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: haloR)),
    );

    canvas.drawCircle(
      center,
      coreR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            OnbColors.white.withOpacity(0.98),
            palette.accentSoft.withOpacity(0.78),
            palette.accentDeep.withOpacity(0.0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: coreR)),
    );

    // 23.5s supernova bloom radial wash
    if (t >= 23.5 && t <= 24.9) {
      final p = (t - 23.5) / 1.4;
      final washAlpha = (0.40 * (1.0 - p)).clamp(0.0, 1.0);
      final washR = math.max(w, h) * 0.72 * Curves.easeOutCubic.transform(p);
      canvas.drawCircle(
        center,
        washR,
        Paint()
          ..shader = RadialGradient(
            colors: [
              OnbColors.gold.withOpacity(washAlpha * 0.68),
              palette.accentSoft.withOpacity(washAlpha * 0.35),
              palette.accent.withOpacity(0.0),
            ],
          ).createShader(Rect.fromCircle(center: center, radius: washR)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _IntroChoreographyPainter oldDelegate) => true;
}

/// Futuristic "SIYA" metallic glass emblem with white-cyan-gold gradient,
/// multi-layer neon outer glow, and frosted glass framing.
class _SiyaFuturisticEmblem extends StatelessWidget {
  const _SiyaFuturisticEmblem({required this.timeSec});
  final double timeSec;

  @override
  Widget build(BuildContext context) {
    final cycle = (timeSec % 3.6) / 3.6;
    final sweep = -0.35 + cycle * 1.7;
    const accent = Color(0xFF00D4FF);

    final glowShadows = [
      Shadow(color: Colors.black.withOpacity(0.70), blurRadius: 12, offset: const Offset(0, 3)),
      Shadow(color: accent.withOpacity(0.85), blurRadius: 24),
      Shadow(color: OnbColors.primary.withOpacity(0.65), blurRadius: 42),
      Shadow(color: OnbColors.gold.withOpacity(0.35), blurRadius: 16),
    ];

    return Center(
      child: FrostedGlassContainer(
        borderRadius: 28,
        blurSigma: 20,
        fillOpacity: 0.10,
        accentColor: accent,
        highlighted: true,
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.auto_awesome_rounded, color: OnbColors.gold, size: 15),
                const SizedBox(width: 12),
                Stack(
                  alignment: Alignment.center,
                  children: [
                    // Multi-layer neon outer glow cleanly beneath metallic gradient text
                    Text(
                      OnbStrings.brandTitle,
                      style: OnbType.heroTitle.copyWith(
                        fontSize: 44,
                        letterSpacing: 11.0,
                        color: Colors.transparent,
                        shadows: glowShadows,
                      ),
                    ),
                    ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: (bounds) => LinearGradient(
                        begin: Alignment(sweep - 0.5, -0.3),
                        end: Alignment(sweep + 0.5, 0.3),
                        colors: const [
                          OnbColors.white,
                          Color(0xFF8FF3FF),
                          OnbColors.gold,
                          OnbColors.white,
                        ],
                        stops: const [0.0, 0.35, 0.65, 1.0],
                      ).createShader(bounds),
                      child: Text(
                        OnbStrings.brandTitle,
                        style: OnbType.heroTitle.copyWith(
                          fontSize: 44,
                          letterSpacing: 11.0,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 12),
                const Icon(Icons.auto_awesome_rounded, color: Color(0xFF8FF3FF), size: 15),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: accent.withOpacity(0.14),
                border: Border.all(color: Colors.white.withOpacity(0.24), width: 0.8),
              ),
              child: Text(
                OnbStrings.brandTagline,
                style: OnbType.label.copyWith(
                  fontSize: 10.5,
                  letterSpacing: 2.6,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFFD6F6FF),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
