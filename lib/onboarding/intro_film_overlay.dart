import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../bridge/siya_bridge.dart';
import 'hud_animated_text.dart';
import 'onboarding_theme.dart';

class _FilmParticle {
  const _FilmParticle({
    required this.angle,
    required this.ring,
    required this.radiusFrac,
    required this.phase,
    required this.size,
    required this.isGold,
  });

  final double angle;
  final int ring;
  final double radiusFrac;
  final double phase;
  final double size;
  final bool isGold;
}

List<_FilmParticle> _buildFilmParticles() {
  final rng = math.Random(4242);
  final list = <_FilmParticle>[];
  // 5 rings matching Maya G9.a wake times: 4.0, 4.6, 5.2, 5.8, 6.4s
  const counts = <int>[10, 14, 18, 22, 26];
  const radii = <double>[0.24, 0.42, 0.60, 0.78, 0.96];
  for (int r = 0; r < counts.length; r++) {
    final c = counts[r];
    for (int i = 0; i < c; i++) {
      final frac = i / c + (rng.nextDouble() - 0.5) * 0.025;
      list.add(
        _FilmParticle(
          angle: frac * math.pi * 2,
          ring: r,
          radiusFrac: radii[r] + (rng.nextDouble() - 0.5) * 0.05,
          phase: rng.nextDouble() * math.pi * 2,
          size: r <= 1 ? 2.4 + rng.nextDouble() * 0.8 : 1.5 + rng.nextDouble() * 0.8,
          isGold: (r == 0 && i % 3 == 0) || (r == 1 && i % 5 == 0),
        ),
      );
    }
  }
  return List<_FilmParticle>.unmodifiable(list);
}

final List<_FilmParticle> _filmParticles = _buildFilmParticles();

/// Maya `G9.a`: 5 constellation ring wake timestamps (ms)
const List<int> _kRingWakeMs = <int>[4000, 4600, 5200, 5800, 6400];

/// Maya `G9.b`: 7 capability icon pop timestamps (ms)
const List<int> _kCapPopMs = <int>[12600, 13600, 14600, 15600, 16600, 17600, 18600];

const List<IconData> _kCapIcons = <IconData>[
  Icons.call_rounded,
  Icons.chat_rounded,
  Icons.play_arrow_rounded,
  Icons.alarm_rounded,
  Icons.touch_app_rounded,
  Icons.music_note_rounded,
  Icons.notifications_active_rounded,
];

/// Fullscreen holographic celestial Intro Film synced strictly to
/// `MediaPlayer.currentPositionMs` and gated on `intro_film_done`.
class IntroFilmOverlay extends StatefulWidget {
  const IntroFilmOverlay({
    super.key,
    required this.bridge,
    required this.lang,
    required this.muted,
    required this.onLangChanged,
    required this.onToggleMute,
    required this.onBeginSetup,
  });

  final SiyaBridge bridge;
  final String lang;
  final bool muted;
  final ValueChanged<String> onLangChanged;
  final VoidCallback onToggleMute;
  final VoidCallback onBeginSetup;

  @override
  State<IntroFilmOverlay> createState() => _IntroFilmOverlayState();
}

class _IntroFilmOverlayState extends State<IntroFilmOverlay>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final Stopwatch _watch = Stopwatch();
  StreamSubscription<Map<String, dynamic>>? _audioSub;

  bool _started = false;
  bool _audioStartedConfirmed = false;
  bool _audioCompleted = false;
  bool _finishingOut = false;

  int _hwPosMs = 0;
  int _hwAnchorWatchMs = 0;
  int _filmDurMs = 29000;
  double _smoothSec = 0.0;

  @override
  void initState() {
    super.initState();
    widget.bridge.prepareIntroAudio(widget.lang);
    _watch.start();

    _audioSub = widget.bridge.onboardingAudioEvents.stream.listen(
      _handleAudioEvent,
    );

    _ticker = createTicker((Duration _) {
      if (!mounted) return;
      final nowMs = _watch.elapsedMilliseconds;
      if (!_started) {
        setState(() => _smoothSec = nowMs / 1000.0);
        return;
      }

      if (_audioStartedConfirmed) {
        if (_audioCompleted) {
          final adv = _hwPosMs + (nowMs - _hwAnchorWatchMs);
          setState(() => _smoothSec = adv / 1000.0);
        } else {
          final delta = (nowMs - _hwAnchorWatchMs).clamp(0, 90);
          setState(() => _smoothSec = (_hwPosMs + delta) / 1000.0);
        }
      } else {
        final sinceTap = nowMs - _hwAnchorWatchMs;
        if (sinceTap > 1600) {
          final fallbackPos = sinceTap - 1600;
          if (fallbackPos >= 27500 && !_audioCompleted) {
            _audioCompleted = true;
          }
          setState(() => _smoothSec = fallbackPos / 1000.0);
        } else {
          setState(() {});
        }
      }
    })
      ..start();
  }

  void _handleAudioEvent(Map<String, dynamic> ev) {
    if (!mounted) return;
    final event = ev['event'] as String?;
    switch (event) {
      case 'intro_started':
        _audioStartedConfirmed = true;
        _audioCompleted = false;
        _hwPosMs = 0;
        _hwAnchorWatchMs = _watch.elapsedMilliseconds;
        final d = (ev['durationMs'] as num?)?.toInt();
        if (d != null && d > 1000) _filmDurMs = d;
        setState(() {});
        break;
      case 'intro_pos':
        _audioStartedConfirmed = true;
        final p = (ev['positionMs'] as num?)?.toInt() ?? _hwPosMs;
        final d = (ev['durationMs'] as num?)?.toInt();
        if (d != null && d > 1000) _filmDurMs = d;
        if (p >= _hwPosMs || (_hwPosMs - p).abs() > 350) {
          _hwPosMs = p;
          _hwAnchorWatchMs = _watch.elapsedMilliseconds;
        }
        if (ev['completed'] == true) {
          _audioCompleted = true;
        }
        break;
      case 'intro_film_done':
        _audioStartedConfirmed = true;
        _audioCompleted = true;
        if (_hwPosMs < _filmDurMs) {
          _hwPosMs = _filmDurMs;
          _hwAnchorWatchMs = _watch.elapsedMilliseconds;
        }
        setState(() {});
        break;
    }
  }

  @override
  void didUpdateWidget(covariant IntroFilmOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lang != widget.lang) {
      if (_started) {
        widget.bridge.switchIntroLanguage(widget.lang);
      } else {
        widget.bridge.prepareIntroAudio(widget.lang);
      }
    }
  }

  @override
  void dispose() {
    _audioSub?.cancel();
    _ticker.dispose();
    _watch.stop();
    super.dispose();
  }

  void _handleOrbTap() {
    if (_started) return;
    setState(() {
      _started = true;
      _audioStartedConfirmed = false;
      _audioCompleted = false;
      _hwPosMs = 0;
      _hwAnchorWatchMs = _watch.elapsedMilliseconds;
      _smoothSec = 0.0;
    });
    widget.bridge.markIntroStarted();
    widget.bridge.startIntroAudio(widget.lang);
  }

  void _handleFinishFilm() {
    if (_finishingOut || !_audioCompleted) return;
    _finishingOut = true;
    widget.bridge.finishIntroAudio();
    widget.bridge.markIntroSeen();
    widget.onBeginSetup();
  }

  @override
  Widget build(BuildContext context) {
    const palette = OnbPalettes.film;
    final media = MediaQuery.of(context);
    final size = media.size;
    final topPad = media.padding.top;
    final botPad = media.padding.bottom;

    final int filmMs = (_smoothSec * 1000).round();
    final bool titleVisible = _started && _smoothSec >= 23.5;
    final bool ctaUnlocked = _started && _audioCompleted && _smoothSec >= 25.0;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        // Holographic gyro core + constellation web + impact wave + blue halo sphere
        RepaintBoundary(
          child: CustomPaint(
            painter: _FilmHologramPainter(
              palette: palette,
              started: _started,
              timeSec: _smoothSec,
              idleSec: _watch.elapsedMilliseconds / 1000.0,
            ),
            size: Size.infinite,
          ),
        ),

        // Fullscreen tap target on opening hologram screen
        if (!_started)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _handleOrbTap,
              child: const SizedBox.expand(),
            ),
          ),

        // 7 Holographic Capability Glass Nodes (12.6s .. 23.4s)
        if (_started && _smoothSec >= 12.4 && _smoothSec <= 23.5)
          _CapabilityRingLayer(
            lang: widget.lang,
            filmMs: filmMs,
            smoothSec: _smoothSec,
            palette: palette,
            screenSize: size,
          ),

        // Minimal Top-Right Controls ONLY (Zero Skip/Chhodo button!)
        Positioned(
          top: topPad + 12,
          right: 18,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              GlassLangPill(
                lang: widget.lang,
                onChanged: widget.onLangChanged,
                accentColor: palette.accentSoft,
              ),
              const SizedBox(width: 10),
              GlassMuteIconButton(
                muted: widget.muted,
                onTap: widget.onToggleMute,
                accentColor: palette.accentSoft,
              ),
            ],
          ),
        ),

        // Open-space holographic typography on opening screen (ZERO dark box!)
        if (!_started)
          Positioned(
            left: 28,
            right: 28,
            top: size.height * 0.60,
            child: IgnorePointer(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Opacity(
                    opacity: (0.76 +
                            0.24 *
                                math.sin(
                                  (_watch.elapsedMilliseconds / 1000.0) * 2.1,
                                ))
                        .clamp(0.0, 1.0),
                    child: ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: (Rect bounds) => const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: <Color>[
                          OnbColors.white,
                          Color(0xFF9EE3FF),
                          OnbColors.white,
                        ],
                        stops: <double>[0.0, 0.55, 1.0],
                      ).createShader(bounds),
                      child: Text(
                        OnbStrings.touchPrompt(widget.lang),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: OnbType.displayFamily,
                          fontSize: 32,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                          color: Colors.white,
                          shadows: <Shadow>[
                            Shadow(
                              color: Color(0xF2000000),
                              blurRadius: 8,
                              offset: Offset(0, 2),
                            ),
                            Shadow(
                              color: Color(0x5542D4FF),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: 126,
                    height: 1.4,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: LinearGradient(
                        colors: <Color>[
                          Colors.transparent,
                          palette.accentSoft.withOpacity(0.85),
                          OnbColors.gold.withOpacity(0.65),
                          palette.accentSoft.withOpacity(0.85),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    OnbStrings.touchSubHint(widget.lang),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: OnbType.displayFamily,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.1,
                      color: OnbColors.soft.withOpacity(0.82),
                      shadows: OnbType.openTextShadows,
                    ),
                  ),
                ],
              ),
            ),
          ),

        // Spoken captions floating cleanly without boxes
        if (_started && !titleVisible)
          _buildTimedFilmCaption(filmMs, size, botPad, palette),

        // Title reveal ("S I Y A" + word-by-word Line 4 + glowing CTA pill)
        if (titleVisible)
          _buildTitleRevealOverlay(filmMs, size, botPad, palette, ctaUnlocked),

        // Bottom 4-dot thin stepper (active dot 0 in gold)
        Positioned(
          left: 0,
          right: 0,
          bottom: botPad + 20,
          child: Center(
            child: OrbStepperBar(
              currentIndex: 0,
              accentColor: palette.accentSoft,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTimedFilmCaption(
    int filmMs,
    Size size,
    double botPad,
    OnbStagePalette palette,
  ) {
    String? keyId;
    String? text;
    int startMs = 0;
    int durMs = 2400;
    double fadeOpacity = 1.0;

    if (filmMs >= 1450 && filmMs <= 4650) {
      keyId = 'line1_${widget.lang}';
      text = OnbStrings.filmLine1(widget.lang);
      startMs = 1500;
      durMs = 2500;
      if (filmMs > 4100) {
        fadeOpacity = ((4650 - filmMs) / 550.0).clamp(0.0, 1.0);
      }
    } else if (filmMs >= 6750 && filmMs <= 10650) {
      keyId = 'line2_${widget.lang}';
      text = OnbStrings.filmLine2(widget.lang);
      startMs = 6800;
      durMs = 2900;
      if (filmMs > 10050) {
        fadeOpacity = ((10650 - filmMs) / 600.0).clamp(0.0, 1.0);
      }
    } else if (filmMs >= 19850 && filmMs <= 22900) {
      keyId = 'line3_${widget.lang}';
      text = OnbStrings.filmLine3(widget.lang);
      startMs = 19900;
      durMs = 2100;
      if (filmMs > 22250) {
        fadeOpacity = ((22900 - filmMs) / 650.0).clamp(0.0, 1.0);
      }
    }

    if (text == null || keyId == null) {
      return const SizedBox.shrink();
    }

    final localPos = (filmMs - startMs).clamp(0, durMs + 600);
    final bottomOffset = keyId.startsWith('line3')
        ? botPad + 64
        : math.max(botPad + 76, size.height * 0.14);

    return Positioned(
      left: 28,
      right: 28,
      bottom: bottomOffset,
      child: IgnorePointer(
        child: Opacity(
          opacity: fadeOpacity,
          child: HudAnimatedText(
            key: ValueKey<String>(keyId),
            text: text,
            positionMs: localPos,
            durationMs: durMs,
            style: OnbType.filmStatement,
            accentColor: palette.accentSoft,
            deepAccentColor: palette.accent,
          ),
        ),
      ),
    );
  }

  Widget _buildTitleRevealOverlay(
    int filmMs,
    Size size,
    double botPad,
    OnbStagePalette palette,
    bool ctaUnlocked,
  ) {
    final tTitle = ((_smoothSec - 23.6) / 0.9).clamp(0.0, 1.0);
    final eTitle = Curves.easeOutCubic.transform(tTitle);
    final line4Visible = _smoothSec >= 24.75;
    final line4PosMs = (filmMs - 24800).clamp(0, 2200);

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Positioned(
          left: 28,
          right: 28,
          top: size.height * 0.49,
          child: IgnorePointer(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Opacity(
                  opacity: eTitle,
                  child: Transform.translate(
                    offset: Offset(0, (1.0 - eTitle) * 16),
                    child: ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: (Rect bounds) => const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: <Color>[
                          OnbColors.white,
                          Color(0xFFD6EDFF),
                          OnbColors.gold,
                        ],
                        stops: <double>[0.0, 0.72, 1.0],
                      ).createShader(bounds),
                      child: const Text(
                        OnbStrings.brandTitle,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: OnbType.displayFamily,
                          fontSize: 49,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 13,
                          height: 1.08,
                          color: Colors.white,
                          shadows: <Shadow>[
                            Shadow(
                              color: Color(0xF2000000),
                              blurRadius: 10,
                              offset: Offset(0, 2),
                            ),
                            Shadow(
                              color: Color(0x554EA0FF),
                              blurRadius: 12,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (line4Visible)
                  HudAnimatedText(
                    key: ValueKey<String>('line4_${widget.lang}'),
                    text: OnbStrings.filmSubtitle(widget.lang),
                    positionMs: line4PosMs,
                    durationMs: 1400,
                    style: OnbType.hudStatement.copyWith(
                      fontSize: 23.5,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                    ),
                    accentColor: palette.accentSoft,
                    deepAccentColor: palette.accent,
                  ),
              ],
            ),
          ),
        ),

        Positioned(
          left: 34,
          right: 34,
          bottom: botPad + 62,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 520),
            curve: Curves.easeOutCubic,
            opacity: ctaUnlocked ? 1.0 : 0.0,
            child: IgnorePointer(
              ignoring: !ctaUnlocked,
              child: AnimatedSlide(
                duration: const Duration(milliseconds: 520),
                curve: Curves.easeOutCubic,
                offset: ctaUnlocked ? Offset.zero : const Offset(0, 0.25),
                child: GlowingGlassButton(
                  label: OnbStrings.filmCta(widget.lang),
                  onTap: _handleFinishFilm,
                  palette: palette,
                  leadingArrow: true,
                  height: 54,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CapabilityRingLayer extends StatelessWidget {
  const _CapabilityRingLayer({
    required this.lang,
    required this.filmMs,
    required this.smoothSec,
    required this.palette,
    required this.screenSize,
  });

  final String lang;
  final int filmMs;
  final double smoothSec;
  final OnbStagePalette palette;
  final Size screenSize;

  @override
  Widget build(BuildContext context) {
    final labels = OnbStrings.capabilityLabels(lang);
    final cx = screenSize.width * 0.5;
    final cy = screenSize.height * 0.41;
    final ringR = math.min(screenSize.width * 0.36, 152.0);

    final collapseT = ((smoothSec - 19.6) / 3.6).clamp(0.0, 1.0);
    final collapseEase = collapseT * collapseT;

    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: List<Widget>.generate(_kCapPopMs.length, (int i) {
          final popMs = _kCapPopMs[i];
          if (filmMs < popMs) return const SizedBox.shrink();

          final ageSec = (filmMs - popMs) / 1000.0;
          final popCurve = Curves.easeOutBack.transform(
            (ageSec / 0.48).clamp(0.0, 1.0),
          );
          final goldGlow = (1.0 - (ageSec / 0.9)).clamp(0.0, 1.0);
          final fadeOut = (1.0 - collapseEase).clamp(0.0, 1.0);

          final baseAngle = -math.pi / 2 + (i * 2 * math.pi / 7);
          final angle = baseAngle + collapseEase * 1.4;
          final r = ringR * (1.0 - collapseEase * 0.88);
          final x = cx + math.cos(angle) * r;
          final y = cy + math.sin(angle) * r;

          final nodeColor =
              Color.lerp(palette.accentSoft, OnbColors.gold, goldGlow)!;

          return Positioned(
            left: x - 48,
            top: y - 34,
            width: 96,
            child: Opacity(
              opacity: fadeOut.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: popCurve * (1.0 - collapseEase * 0.55),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    ClipOval(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                        child: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: <Color>[
                                Colors.white.withOpacity(0.16),
                                nodeColor.withOpacity(0.18),
                              ],
                            ),
                            border: Border.all(
                              color: nodeColor.withOpacity(0.75),
                              width: 1.25,
                            ),
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: nodeColor.withOpacity(0.36),
                                blurRadius: 16,
                              ),
                            ],
                          ),
                          child: Icon(
                            _kCapIcons[i],
                            size: 20,
                            color: OnbColors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      labels[i],
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.4,
                        fontWeight: FontWeight.w600,
                        color: OnbColors.white,
                        shadows: OnbType.openTextShadows,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _FilmHologramPainter extends CustomPainter {
  const _FilmHologramPainter({
    required this.palette,
    required this.started,
    required this.timeSec,
    required this.idleSec,
  });

  final OnbStagePalette palette;
  final bool started;
  final double timeSec;
  final double idleSec;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final minDim = math.min(w, h);
    final cx = w * 0.5;

    if (!started) {
      // Pro Volumetric 3D Hologram Core ("Roshni ko chhuo")
      final cy = h * 0.38;
      final center = Offset(cx, cy);
      final breath = 1.0 + math.sin(idleSec * 2.1) * 0.04;
      final baseR = minDim * 0.36 * breath;

      // 1. Holographic projector base platform & upward light cone
      final baseCy = cy + baseR * 0.96;
      final baseOval = Rect.fromCenter(
        center: Offset(cx, baseCy),
        width: baseR * 1.45,
        height: baseR * 0.24,
      );
      final conePath = Path()
        ..moveTo(cx - baseR * 0.62, baseCy)
        ..lineTo(cx - baseR * 0.34, cy)
        ..lineTo(cx + baseR * 0.34, cy)
        ..lineTo(cx + baseR * 0.62, baseCy)
        ..close();
      canvas.drawPath(
        conePath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: <Color>[
              palette.accentSoft.withOpacity(0.18),
              palette.accent.withOpacity(0.07),
              Colors.transparent,
            ],
          ).createShader(Rect.fromLTRB(cx - baseR, cy, cx + baseR, baseCy)),
      );
      canvas.drawOval(
        baseOval,
        Paint()
          ..shader = RadialGradient(
            colors: <Color>[
              palette.accentSoft.withOpacity(0.42),
              palette.accent.withOpacity(0.12),
              Colors.transparent,
            ],
          ).createShader(baseOval),
      );
      canvas.drawOval(
        baseOval,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..color = palette.accentSoft.withOpacity(0.45),
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx, baseCy),
          width: baseR * 0.85,
          height: baseR * 0.13,
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9
          ..color = OnbColors.gold.withOpacity(0.38),
      );

      // 2. Dual staggered expanding holographic pulse waves
      for (int wv = 0; wv < 2; wv++) {
        final waveP = ((idleSec * 0.34) + wv * 0.5) % 1.0;
        final waveR = baseR * (0.28 + Curves.easeOut.transform(waveP) * 0.96);
        canvas.drawCircle(
          center,
          waveR,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.35 * (1.0 - waveP)
            ..color = (wv == 0 ? palette.accentSoft : OnbColors.gold)
                .withOpacity(0.42 * (1.0 - waveP)),
        );
      }

      // 3. 3D Hologram Wireframe Meridian Sphere Cage
      final cageR = baseR * 0.44;
      final cagePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75;
      for (int m = 0; m < 4; m++) {
        final phase = idleSec * 0.55 + m * (math.pi / 4);
        final widthFactor = math.cos(phase).abs().clamp(0.12, 1.0);
        cagePaint.color = palette.accentSoft.withOpacity(0.16 + 0.12 * widthFactor);
        canvas.drawOval(
          Rect.fromCenter(
            center: center,
            width: cageR * 2 * widthFactor,
            height: cageR * 2,
          ),
          cagePaint,
        );
      }
      for (int p = -1; p <= 1; p++) {
        final py = cy + p * cageR * 0.45;
        final rx = cageR * math.sqrt(math.max(0.15, 1.0 - (p * 0.45) * (p * 0.45)));
        cagePaint.color = palette.accent.withOpacity(0.20);
        canvas.drawOval(
          Rect.fromCenter(center: Offset(cx, py), width: rx * 2, height: rx * 0.28),
          cagePaint,
        );
      }

      // 4. Calibrated 60-tick dual-tier outer holographic azimuth compass ring
      final tickR = baseR * 0.98;
      final tickPaint = Paint()..strokeCap = StrokeCap.round;
      for (int k = 0; k < 60; k++) {
        final a = (k / 60.0) * math.pi * 2 + idleSec * 0.12;
        final major = k % 15 == 0;
        final mid = !major && k % 5 == 0;
        tickPaint
          ..strokeWidth = major ? 1.8 : (mid ? 1.25 : 0.75)
          ..color = (major
                  ? OnbColors.gold
                  : (mid ? palette.accentSoft : palette.accent))
              .withOpacity(major ? 0.75 : (mid ? 0.44 : 0.22));
        final rIn = tickR * (major ? 0.88 : (mid ? 0.92 : 0.96));
        canvas.drawLine(
          Offset(cx + math.cos(a) * rIn, cy + math.sin(a) * rIn),
          Offset(cx + math.cos(a) * tickR, cy + math.sin(a) * tickR),
          tickPaint,
        );
      }

      // 5. Triple Counter-rotating 3D tilted holographic gyro collars + glowing sparks
      final rings = <(double rx, double ry, double tilt, double rot, bool gold)>[
        (baseR * 0.58, baseR * 0.24, -0.44, idleSec * 0.92, false),
        (baseR * 0.80, baseR * 0.34, 0.38, -idleSec * 0.64, true),
        (baseR * 0.98, baseR * 0.42, -0.06, idleSec * 0.42, false),
      ];
      for (final rg in rings) {
        canvas.save();
        canvas.translate(cx, cy);
        canvas.rotate(rg.$3);
        final oval = Rect.fromCenter(
          center: Offset.zero,
          width: rg.$1 * 2,
          height: rg.$2 * 2,
        );
        canvas.drawOval(
          oval,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.95
            ..color = (rg.$5 ? OnbColors.gold : palette.accent)
                .withOpacity(0.24),
        );
        canvas.drawArc(
          oval,
          rg.$4,
          1.45,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 2.2
            ..color = (rg.$5 ? OnbColors.gold : palette.accentSoft)
                .withOpacity(0.84),
        );
        canvas.drawArc(
          oval,
          rg.$4 + math.pi,
          0.75,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 1.4
            ..color = OnbColors.white.withOpacity(0.55),
        );
        final satPos = Offset(
          math.cos(rg.$4 + 1.45) * rg.$1,
          math.sin(rg.$4 + 1.45) * rg.$2,
        );
        canvas.drawCircle(
          satPos,
          5.5,
          Paint()
            ..color = (rg.$5 ? OnbColors.gold : palette.accentSoft)
                .withOpacity(0.32),
        );
        canvas.drawCircle(
          satPos,
          2.8,
          Paint()..color = rg.$5 ? OnbColors.gold : OnbColors.white,
        );
        canvas.restore();
      }

      // 6. Sweeping holographic radar beam
      canvas.drawCircle(
        center,
        baseR * 0.56,
        Paint()
          ..shader = SweepGradient(
            transform: GradientRotation(idleSec * 0.8),
            colors: <Color>[
              Colors.transparent,
              palette.accentSoft.withOpacity(0.18),
              Colors.transparent,
            ],
            stops: const <double>[0.0, 0.20, 0.45],
          ).createShader(Rect.fromCircle(center: center, radius: baseR * 0.56)),
      );

      // 7. Radiant 3D Plasma Reactor Sphere + Diamond Star Flare
      final haloR = 88.0 * breath;
      canvas.drawCircle(
        center,
        haloR,
        Paint()
          ..shader = RadialGradient(
            colors: <Color>[
              OnbColors.white.withOpacity(0.92),
              palette.accentSoft.withOpacity(0.68),
              palette.accent.withOpacity(0.28),
              Colors.transparent,
            ],
            stops: const <double>[0.0, 0.24, 0.56, 1.0],
          ).createShader(Rect.fromCircle(center: center, radius: haloR)),
      );
      final orbR = 19.0 * breath;
      canvas.drawCircle(
        center,
        orbR,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.24, -0.24),
            colors: <Color>[
              OnbColors.white,
              palette.accentSoft,
              palette.accent,
              const Color(0xFF1A4AB8),
            ],
            stops: const <double>[0.0, 0.45, 0.80, 1.0],
          ).createShader(Rect.fromCircle(center: center, radius: orbR)),
      );
      canvas.drawCircle(
        center,
        orbR + 7.0,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = OnbColors.white.withOpacity(0.62),
      );
      // Cross star flare
      final flarePaint = Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.4
        ..shader = LinearGradient(
          colors: <Color>[
            Colors.transparent,
            OnbColors.white.withOpacity(0.85),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCenter(center: center, width: 64, height: 64));
      canvas.drawLine(Offset(cx - 30 * breath, cy), Offset(cx + 30 * breath, cy), flarePaint);
      canvas.drawLine(Offset(cx, cy - 30 * breath), Offset(cx, cy + 30 * breath), flarePaint);
      return;
    }

    // Active timeline (Maya UC0.java phases)
    final t = timeSec;
    final titleMode = t >= 23.5;

    Offset shake = Offset.zero;
    if (t >= 12.0 && t < 12.85) {
      final st = t - 12.0;
      final amp = 6.0 * math.exp(-st * 5.2);
      shake = Offset(math.sin(st * 48) * amp, math.cos(st * 42) * amp * 0.7);
    }

    final cy = (titleMode ? h * 0.355 : h * 0.41) + shake.dy;
    final center = Offset(cx + shake.dx, cy);
    final maxR = minDim * (titleMode ? 0.33 : 0.40);

    final collapseT = ((t - 20.5) / 2.9).clamp(0.0, 1.0);
    final radialScale = titleMode
        ? Curves.easeOutCubic.transform(((t - 23.5) / 0.75).clamp(0.0, 1.0)) *
                0.82 +
            0.18
        : (1.0 - collapseT * collapseT * 0.65);

    // Subtle hologram outer gyro tracks behind constellation
    for (int g = 0; g < 2; g++) {
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(g == 0 ? -0.28 : 0.32);
      final gr = maxR * (0.72 + g * 0.24) * radialScale;
      final oval = Rect.fromCenter(center: Offset.zero, width: gr * 2, height: gr * 0.82);
      canvas.drawArc(
        oval,
        t * (g == 0 ? 0.55 : -0.42),
        1.25,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.25
          ..color = (g == 1 ? OnbColors.gold : palette.accentSoft).withOpacity(0.28),
      );
      canvas.restore();
    }

    // Constellation filament & particle rings waking per G9.a
    final linePaint = Paint()..strokeWidth = 0.85;
    final nodePaint = Paint()..style = PaintingStyle.fill;
    final rotBase = t * 0.065;

    final pts = List<Offset>.generate(_filmParticles.length, (int i) {
      final p = _filmParticles[i];
      final rot = rotBase * (p.ring.isEven ? 1.0 : -0.75);
      final r = maxR * p.radiusFrac * radialScale;
      final a = p.angle + rot;
      return Offset(center.dx + math.cos(a) * r, center.dy + math.sin(a) * r * 0.90);
    }, growable: false);

    for (int i = 0; i < _filmParticles.length; i++) {
      final p = _filmParticles[i];
      final wakeMs = _kRingWakeMs[p.ring];
      final ringAlpha = titleMode
          ? 0.42
          : (((t * 1000.0) - wakeMs + 600.0) / 900.0).clamp(0.18, 0.95);
      if (ringAlpha <= 0.02) continue;

      if (p.ring == 0) {
        linePaint.color = palette.accentSoft.withOpacity(0.24 * ringAlpha);
        canvas.drawLine(center, pts[i], linePaint);
      }
      final nextSameRing = (i + 1) % _filmParticles.length;
      if (_filmParticles[nextSameRing].ring == p.ring) {
        linePaint.color = palette.accent.withOpacity(0.16 * ringAlpha);
        canvas.drawLine(pts[i], pts[nextSameRing], linePaint);
      }
      if (i + 12 < _filmParticles.length &&
          (pts[i] - pts[i + 12]).distance < maxR * 0.34) {
        linePaint.color = palette.accentSoft.withOpacity(0.12 * ringAlpha);
        canvas.drawLine(pts[i], pts[i + 12], linePaint);
      }

      final tw = 0.65 + 0.35 * math.sin(t * 2.3 + p.phase);
      nodePaint.color = (p.isGold
              ? OnbColors.gold
              : (p.ring <= 1 ? OnbColors.white : palette.accentSoft))
          .withOpacity(0.85 * tw * ringAlpha);
      canvas.drawCircle(pts[i], p.size, nodePaint);
    }

    // 12.0s impact shockwave ring
    if (t >= 12.0 && t <= 13.6) {
      final wp = ((t - 12.0) / 1.5).clamp(0.0, 1.0);
      final wr = maxR * (0.12 + Curves.easeOut.transform(wp) * 1.15);
      canvas.drawCircle(
        center,
        wr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4 * (1.0 - wp)
          ..color = OnbColors.white.withOpacity(0.82 * (1.0 - wp)),
      );
    }

    // 23.5s Supernova bloom wave
    if (t >= 23.5 && t <= 25.0) {
      final fp = ((t - 23.5) / 1.4).clamp(0.0, 1.0);
      final fr = minDim * Curves.easeOut.transform(fp) * 0.72;
      canvas.drawCircle(
        center,
        fr,
        Paint()
          ..shader = RadialGradient(
            colors: <Color>[
              OnbColors.white.withOpacity(0.45 * (1.0 - fp)),
              palette.accentSoft.withOpacity(0.28 * (1.0 - fp)),
              OnbColors.gold.withOpacity(0.15 * (1.0 - fp)),
              Colors.transparent,
            ],
            stops: const <double>[0.0, 0.35, 0.7, 1.0],
          ).createShader(Rect.fromCircle(center: center, radius: math.max(1, fr))),
      );
    }

    final double coreRadius = titleMode ? 33.0 : (14.0 + (t < 1.5 ? t * 2.0 : 0.0));
    final double outerGlowR = titleMode ? 98.0 : 66.0;

    canvas.drawCircle(
      center,
      outerGlowR,
      Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            OnbColors.white.withOpacity(titleMode ? 0.85 : 0.92),
            palette.accentSoft.withOpacity(0.58),
            palette.accent.withOpacity(0.24),
            Colors.transparent,
          ],
          stops: const <double>[0.0, 0.28, 0.58, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: outerGlowR)),
    );

    if (titleMode) {
      canvas.drawCircle(
        center,
        coreRadius,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.22, -0.22),
            colors: <Color>[
              OnbColors.white,
              palette.accentSoft,
              palette.accent,
              const Color(0xFF1F58CC),
            ],
            stops: const <double>[0.0, 0.35, 0.72, 1.0],
          ).createShader(Rect.fromCircle(center: center, radius: coreRadius)),
      );
      canvas.drawCircle(
        center,
        coreRadius + 10.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = palette.accentSoft.withOpacity(0.60),
      );
      canvas.drawCircle(
        center,
        coreRadius + 22.0,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.95
          ..color = OnbColors.gold.withOpacity(0.28),
      );
    } else {
      canvas.drawCircle(
        center,
        coreRadius,
        Paint()..color = OnbColors.white.withOpacity(0.96),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FilmHologramPainter oldDelegate) => true;
}
