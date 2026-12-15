import 'dart:ui';

import 'package:flutter/material.dart';

/// Per-stage palette system for SIYA onboarding + Home greeting.
enum OnbStage {
  film,
  key,
  permissions,
  access,
  home,
}

/// Core color tokens used across SIYA's celestial glassmorphism onboarding.
abstract final class OnbColors {
  static const Color bgTop = Color(0xFF040714);
  static const Color bgMid = Color(0xFF070F26);
  static const Color bgBot = Color(0xFF091533);

  static const Color primary = Color(0xFF4F8EFF);
  static const Color accent = Color(0xFF56C9FF);
  static const Color ice = Color(0xFFA6E3FF);
  static const Color gold = Color(0xFFFFC857);
  static const Color mint = Color(0xFF4DE8C2);
  static const Color emerald = Color(0xFF39D98A);
  static const Color pending = Color(0xFFFFB020);
  static const Color coral = Color(0xFFFF6B7A);

  static const Color white = Color(0xFFF5F8FF);
  static const Color soft = Color(0xFFDCE6FF);
  static const Color muted = Color(0xFF9EB0D8);
}

/// Distinct gradient & glow theme per onboarding stage.
@immutable
class OnbStagePalette {
  const OnbStagePalette({
    required this.bgTop,
    required this.bgMid,
    required this.bgBottom,
    required this.auroraPrimary,
    required this.auroraSecondary,
    required this.accent,
    required this.accentSoft,
    required this.buttonStart,
    required this.buttonEnd,
    required this.glassTint,
    required this.borderGlow,
  });

  final Color bgTop;
  final Color bgMid;
  final Color bgBottom;
  final Color auroraPrimary;
  final Color auroraSecondary;
  final Color accent;
  final Color accentSoft;
  final Color buttonStart;
  final Color buttonEnd;
  final Color glassTint;
  final Color borderGlow;

  static OnbStagePalette lerp(
    OnbStagePalette a,
    OnbStagePalette b,
    double t,
  ) {
    final c = t.clamp(0.0, 1.0);
    return OnbStagePalette(
      bgTop: Color.lerp(a.bgTop, b.bgTop, c)!,
      bgMid: Color.lerp(a.bgMid, b.bgMid, c)!,
      bgBottom: Color.lerp(a.bgBottom, b.bgBottom, c)!,
      auroraPrimary: Color.lerp(a.auroraPrimary, b.auroraPrimary, c)!,
      auroraSecondary: Color.lerp(a.auroraSecondary, b.auroraSecondary, c)!,
      accent: Color.lerp(a.accent, b.accent, c)!,
      accentSoft: Color.lerp(a.accentSoft, b.accentSoft, c)!,
      buttonStart: Color.lerp(a.buttonStart, b.buttonStart, c)!,
      buttonEnd: Color.lerp(a.buttonEnd, b.buttonEnd, c)!,
      glassTint: Color.lerp(a.glassTint, b.glassTint, c)!,
      borderGlow: Color.lerp(a.borderGlow, b.borderGlow, c)!,
    );
  }
}

/// Five distinct rich dark cosmic palettes matching every stage.
abstract final class OnbPalettes {
  /// Intro Film: Deep Cosmic Midnight & Electric Cyan (#040714 -> #091533)
  static const OnbStagePalette film = OnbStagePalette(
    bgTop: Color(0xFF040714),
    bgMid: Color(0xFF060E24),
    bgBottom: Color(0xFF091533),
    auroraPrimary: Color(0xFF2878FF),
    auroraSecondary: Color(0xFF42D4FF),
    accent: Color(0xFF4EA0FF),
    accentSoft: Color(0xFF8CD8FF),
    buttonStart: Color(0xFF276EF1),
    buttonEnd: Color(0xFF41B8FF),
    glassTint: Color(0x1680C0FF),
    borderGlow: Color(0x997ED2FF),
  );

  /// Step 1 (Gemini Key): Royal Indigo & Sapphire Blue (#07061A -> #14123B)
  static const OnbStagePalette key = OnbStagePalette(
    bgTop: Color(0xFF07061A),
    bgMid: Color(0xFF0D0B2A),
    bgBottom: Color(0xFF14123B),
    auroraPrimary: Color(0xFF5D50FF),
    auroraSecondary: Color(0xFF4EA8FF),
    accent: Color(0xFF6B8BFF),
    accentSoft: Color(0xFF9AC5FF),
    buttonStart: Color(0xFF4F55F5),
    buttonEnd: Color(0xFF5FA2FF),
    glassTint: Color(0x188C9CFF),
    borderGlow: Color(0x998EAFFF),
  );

  /// Step 2 (Permissions): Deep Emerald & Teal Cyan (#041214 -> #0A292E)
  static const OnbStagePalette permissions = OnbStagePalette(
    bgTop: Color(0xFF041214),
    bgMid: Color(0xFF071D21),
    bgBottom: Color(0xFF0A292E),
    auroraPrimary: Color(0xFF14B8A6),
    auroraSecondary: Color(0xFF4DE8C2),
    accent: Color(0xFF2ED3B7),
    accentSoft: Color(0xFF79F2DA),
    buttonStart: Color(0xFF129C8E),
    buttonEnd: Color(0xFF3CE0BD),
    glassTint: Color(0x185AE6CE),
    borderGlow: Color(0x996CF2DA),
  );

  /// Step 3 (Background Access): Obsidian & Warm Amber Gold (#120C05 -> #261808)
  static const OnbStagePalette access = OnbStagePalette(
    bgTop: Color(0xFF120C05),
    bgMid: Color(0xFF1C1207),
    bgBottom: Color(0xFF261808),
    auroraPrimary: Color(0xFFD97706),
    auroraSecondary: Color(0xFFFFC857),
    accent: Color(0xFFF5A623),
    accentSoft: Color(0xFFFFD580),
    buttonStart: Color(0xFFCC7614),
    buttonEnd: Color(0xFFFFBD4A),
    glassTint: Color(0x18FFB85C),
    borderGlow: Color(0x99FFD27D),
  );

  /// Home Greeting: Velvet Dusk & Rose-Gold (#120610 -> #291022)
  static const OnbStagePalette home = OnbStagePalette(
    bgTop: Color(0xFF120610),
    bgMid: Color(0xFF1D0B19),
    bgBottom: Color(0xFF291022),
    auroraPrimary: Color(0xFFD9468F),
    auroraSecondary: Color(0xFFFF9EC7),
    accent: Color(0xFFFF6EB0),
    accentSoft: Color(0xFFFFC2DD),
    buttonStart: Color(0xFFC83E84),
    buttonEnd: Color(0xFFFF88BE),
    glassTint: Color(0x18FF8DC2),
    borderGlow: Color(0x99FFB6D9),
  );

  static OnbStagePalette forStage(OnbStage s) {
    return switch (s) {
      OnbStage.film => film,
      OnbStage.key => key,
      OnbStage.permissions => permissions,
      OnbStage.access => access,
      OnbStage.home => home,
    };
  }
}

/// Crisp typography scale with soft drop-shadows so open-space text stays sharp.
abstract final class OnbType {
  static const String displayFamily = 'Rajdhani';

  static const List<Shadow> openTextShadows = <Shadow>[
    Shadow(color: Color(0xF0000000), blurRadius: 8, offset: Offset(0, 2)),
    Shadow(color: Color(0x6603091A), blurRadius: 14, offset: Offset(0, 0)),
  ];

  static const TextStyle filmStatement = TextStyle(
    fontFamily: displayFamily,
    fontSize: 31,
    fontWeight: FontWeight.w700,
    height: 1.24,
    letterSpacing: 0.45,
    color: OnbColors.white,
    shadows: <Shadow>[
      Shadow(color: Color(0xF2000000), blurRadius: 9, offset: Offset(0, 2)),
      Shadow(color: Color(0x4D38B6FF), blurRadius: 10, offset: Offset(0, 0)),
    ],
  );

  static const TextStyle hudStatement = TextStyle(
    fontFamily: displayFamily,
    fontSize: 24.5,
    fontWeight: FontWeight.w700,
    height: 1.22,
    letterSpacing: 0.35,
    color: OnbColors.white,
    shadows: <Shadow>[
      Shadow(color: Color(0xF2000000), blurRadius: 8, offset: Offset(0, 2)),
      Shadow(color: Color(0x404EA0FF), blurRadius: 9, offset: Offset(0, 0)),
    ],
  );

  static const TextStyle cardTitle = TextStyle(
    fontFamily: displayFamily,
    fontSize: 19.5,
    fontWeight: FontWeight.w700,
    height: 1.22,
    letterSpacing: 0.3,
    color: OnbColors.white,
    shadows: <Shadow>[
      Shadow(color: Color(0x99000000), blurRadius: 8, offset: Offset(0, 1)),
    ],
  );

  static const TextStyle body = TextStyle(
    fontSize: 14.5,
    fontWeight: FontWeight.w500,
    height: 1.38,
    color: OnbColors.soft,
    shadows: <Shadow>[
      Shadow(color: Color(0xCC000000), blurRadius: 8, offset: Offset(0, 1)),
    ],
  );

  static const TextStyle label = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w600,
    height: 1.32,
    letterSpacing: 0.15,
    color: OnbColors.soft,
    shadows: <Shadow>[
      Shadow(color: Color(0xB3000000), blurRadius: 6, offset: Offset(0, 1)),
    ],
  );

  static const TextStyle button = TextStyle(
    fontFamily: displayFamily,
    fontSize: 17.5,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.45,
    color: OnbColors.white,
  );
}

/// Frosted Glassmorphism card used for interactive step panels and cards.
class FrostedGlassContainer extends StatelessWidget {
  const FrostedGlassContainer({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 22,
    this.accentColor = OnbColors.ice,
    this.tintColor = const Color(0x16FFFFFF),
    this.blurSigma = 18,
    this.borderWidth = 1.2,
    this.showGlow = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color accentColor;
  final Color tintColor;
  final double blurSigma;
  final double borderWidth;
  final bool showGlow;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: showGlow
            ? <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withOpacity(0.42),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: accentColor.withOpacity(0.14),
                  blurRadius: 22,
                  spreadRadius: -2,
                ),
              ]
            : const <BoxShadow>[],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: CustomPaint(
            painter: _GlassGradientBorderPainter(
              radius: borderRadius,
              strokeWidth: borderWidth,
              accentColor: accentColor,
            ),
            child: Container(
              padding: padding,
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    Colors.white.withOpacity(0.11),
                    tintColor,
                    Colors.black.withOpacity(0.32),
                  ],
                  stops: const <double>[0.0, 0.45, 1.0],
                ),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassGradientBorderPainter extends CustomPainter {
  const _GlassGradientBorderPainter({
    required this.radius,
    required this.strokeWidth,
    required this.accentColor,
  });

  final double radius;
  final double strokeWidth;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(strokeWidth * 0.5),
      Radius.circular(radius),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          Colors.white.withOpacity(0.38),
          accentColor.withOpacity(0.48),
          Colors.white.withOpacity(0.10),
        ],
      ).createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _GlassGradientBorderPainter oldDelegate) {
    return oldDelegate.radius != radius ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.accentColor != accentColor;
  }
}

/// Primary glass-gradient outline/pill CTA button matching Maya's ethereal pill aesthetic.
class GlowingGlassButton extends StatelessWidget {
  const GlowingGlassButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.leadingArrow = true,
    this.trailingArrow = false,
    this.enabled = true,
    this.busy = false,
    this.palette = OnbPalettes.film,
    this.height = 54,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool leadingArrow;
  final bool trailingArrow;
  final bool enabled;
  final bool busy;
  final OnbStagePalette palette;
  final double height;

  @override
  Widget build(BuildContext context) {
    final active = enabled && onTap != null && !busy;
    final radius = BorderRadius.circular(999);
    return Opacity(
      opacity: active || busy ? 1.0 : 0.44,
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: active ? onTap : null,
          child: Container(
            height: height,
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: active
                  ? <BoxShadow>[
                      BoxShadow(
                        color: palette.accent.withOpacity(0.26),
                        blurRadius: 24,
                        spreadRadius: 0,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : const <BoxShadow>[],
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: active
                          ? <Color>[
                              palette.buttonStart.withOpacity(0.32),
                              palette.buttonEnd.withOpacity(0.24),
                            ]
                          : <Color>[
                              Colors.white.withOpacity(0.06),
                              Colors.white.withOpacity(0.04),
                            ],
                    ),
                    border: Border.all(
                      color: active
                          ? palette.accentSoft.withOpacity(0.75)
                          : Colors.white.withOpacity(0.18),
                      width: 1.3,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      if (busy) ...<Widget>[
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(OnbColors.white),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ] else if (icon != null) ...<Widget>[
                        Icon(
                          icon,
                          size: 19,
                          color: active ? OnbColors.white : OnbColors.muted,
                        ),
                        const SizedBox(width: 9),
                      ] else if (leadingArrow) ...<Widget>[
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 19,
                          color:
                              active ? palette.accentSoft : OnbColors.muted,
                        ),
                        const SizedBox(width: 10),
                      ],
                      Flexible(
                        child: Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                          style: OnbType.button.copyWith(
                            color: active ? OnbColors.white : OnbColors.muted,
                          ),
                        ),
                      ),
                      if (!busy && trailingArrow) ...<Widget>[
                        const SizedBox(width: 8),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 18,
                          color: active ? OnbColors.white : OnbColors.muted,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Secondary sleek frosted glass pill button.
class GlassSecondaryPill extends StatelessWidget {
  const GlassSecondaryPill({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.accentColor = OnbColors.ice,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final Color accentColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(999);
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Container(
              height: compact ? 42 : 48,
              padding: EdgeInsets.symmetric(horizontal: compact ? 16 : 20),
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    Colors.white.withOpacity(0.11),
                    accentColor.withOpacity(0.08),
                  ],
                ),
                border: Border.all(
                  color: accentColor.withOpacity(0.45),
                  width: 1.15,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
                children: <Widget>[
                  if (icon != null) ...<Widget>[
                    Icon(icon, size: 17, color: accentColor),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: OnbType.body.copyWith(
                        fontSize: compact ? 13.5 : 14.5,
                        fontWeight: FontWeight.w600,
                        color: OnbColors.white,
                      ),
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
}

/// Minimalist frosted HI / EN glass toggle pill.
class GlassLangPill extends StatelessWidget {
  const GlassLangPill({
    super.key,
    required this.lang,
    required this.onChanged,
    this.accentColor = OnbColors.ice,
  });

  final String lang;
  final ValueChanged<String> onChanged;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(999);
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: radius,
            color: Colors.white.withOpacity(0.08),
            border: Border.all(
              color: Colors.white.withOpacity(0.18),
              width: 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _chip('HI', lang != 'en', () => onChanged('hi')),
              _chip('EN', lang == 'en', () => onChanged('en')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: active ? accentColor.withOpacity(0.24) : Colors.transparent,
          border: active
              ? Border.all(color: accentColor.withOpacity(0.55), width: 0.9)
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: active ? OnbColors.white : OnbColors.muted,
          ),
        ),
      ),
    );
  }
}

/// Minimal speaker mute icon button matching Maya's airy top-right control.
class GlassMuteIconButton extends StatelessWidget {
  const GlassMuteIconButton({
    super.key,
    required this.muted,
    required this.onTap,
    this.accentColor = OnbColors.ice,
  });

  final bool muted;
  final VoidCallback onTap;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withOpacity(0.07),
              border: Border.all(
                color: muted
                    ? Colors.white.withOpacity(0.16)
                    : accentColor.withOpacity(0.40),
                width: 1.0,
              ),
            ),
            child: Icon(
              muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
              size: 18,
              color: muted ? OnbColors.muted : accentColor,
            ),
          ),
        ),
      ),
    );
  }
}

/// Thin 4-dot horizontal stepper shown cleanly at the bottom (Maya original style).
/// Index 0 = Intro Film, 1 = Gemini Key, 2 = Permissions, 3 = Access.
class OrbStepperBar extends StatelessWidget {
  const OrbStepperBar({
    super.key,
    required this.currentIndex,
    this.totalDots = 4,
    this.accentColor = OnbColors.ice,
  });

  final int currentIndex;
  final int totalDots;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 18,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: List<Widget>.generate(totalDots * 2 - 1, (int i) {
          if (i.isOdd) {
            final segIdx = i ~/ 2;
            final completedSeg = segIdx < currentIndex;
            return Container(
              width: 24,
              height: 1.5,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              color: completedSeg
                  ? accentColor.withOpacity(0.55)
                  : Colors.white.withOpacity(0.20),
            );
          }
          final dotIdx = i ~/ 2;
          final isCurrent = dotIdx == currentIndex;
          final isDone = dotIdx < currentIndex;
          if (isCurrent) {
            return Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: OnbColors.gold.withOpacity(0.24),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: OnbColors.gold.withOpacity(0.65),
                    blurRadius: 10,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: Center(
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: OnbColors.gold,
                  ),
                ),
              ),
            );
          }
          return Container(
            width: 6.5,
            height: 6.5,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDone
                  ? accentColor.withOpacity(0.85)
                  : Colors.white.withOpacity(0.28),
            ),
          );
        }),
      ),
    );
  }
}

/// Spoken audio cue IDs matching `assets/audio/onb_<lang>_<id>.m4a` and Maya durations.
class OnbCueSpec {
  const OnbCueSpec({
    required this.id,
    required this.hiText,
    required this.enText,
    required this.hiDurationMs,
    required this.enDurationMs,
  });

  final String id;
  final String hiText;
  final String enText;
  final int hiDurationMs;
  final int enDurationMs;

  String textFor(String lang) => lang == 'en' ? enText : hiText;
  int durationFor(String lang) => lang == 'en' ? enDurationMs : hiDurationMs;
}

abstract final class OnbCues {
  static const OnbCueSpec keySay = OnbCueSpec(
    id: 'key_say',
    hiText:
        'Ab mera dimaag jodte hain: *Google Gemini.* Uski ek *muft chaabi* chahiye.',
    enText:
        "Now let's connect my brain: *Google Gemini.* It needs a *free key.*",
    hiDurationMs: 5395,
    enDurationMs: 4669,
  );

  static const OnbCueSpec keyOk = OnbCueSpec(
    id: 'key_ok',
    hiText: '*Chaabi sahi hai!* Ab main soch sakti hoon.',
    enText: '*The key works!* Now I can think.',
    hiDurationMs: 3077,
    enDurationMs: 2825,
  );

  static const OnbCueSpec keyBad = OnbCueSpec(
    id: 'key_bad',
    hiText:
        'Ye chaabi kaam nahi kar rahi. Ek baar *poori copy* karke dobara daalo.',
    enText:
        "That key isn't working. Copy the *whole key* and enter it again.",
    hiDurationMs: 4418,
    enDurationMs: 4071,
  );

  static const OnbCueSpec keyHave = OnbCueSpec(
    id: 'key_have',
    hiText: 'Achha, chaabi *pehle se judi hai.* Chalo aage.',
    enText: "Oh, the key is *already connected.* Let's go on.",
    hiDurationMs: 3877,
    enDurationMs: 3279,
  );

  static const OnbCueSpec permSay = OnbCueSpec(
    id: 'perm_say',
    hiText:
        'Ab mujhe tumhari *awaaz sunni* hai, aur tumhara *phone sambhalna* hai. Bas ye permissions de do.',
    enText:
        'Now I need to *hear your voice* and *look after your phone.* Just allow these.',
    hiDurationMs: 5780,
    enDurationMs: 4725,
  );

  static const OnbCueSpec permTrust = OnbCueSpec(
    id: 'perm_trust',
    hiText:
        'Aur haan, ye sab main *sirf tumhari madad* ke liye maang rahi hoon: tumhare call, message, alarm aur gaane sambhalne ke liye.',
    enText:
        "And yes, I'm asking for all this *only to help you:* to handle your calls, messages, alarms and music.",
    hiDurationMs: 8366,
    enDurationMs: 7597,
  );

  static const OnbCueSpec permMicNo = OnbCueSpec(
    id: 'perm_mic_no',
    hiText:
        '*Mic* ke bina main tumhe sun nahi paungi. Mic wala toh dena hi padega.',
    enText: "Without the *mic,* I can't hear you. That one is a must.",
    hiDurationMs: 4379,
    enDurationMs: 4346,
  );

  static const OnbCueSpec permDone = OnbCueSpec(
    id: 'perm_done',
    hiText: 'Shukriya. Ab main *tumhe sun sakti* hoon.',
    enText: 'Thank you. Now I *can hear you.*',
    hiDurationMs: 2823,
    enDurationMs: 2435,
  );

  static const OnbCueSpec restrictedHelp = OnbCueSpec(
    id: 'restricted_help',
    hiText:
        "Agar *'Restricted setting'* likha aaye, to ghabrao mat. *App info* kholo, upar teen dot dabao, aur *'Allow restricted settings'* chuno. Phir wapas aa ke on kar do.",
    enText:
        "If it says *'Restricted setting',* don't worry. Open *App info,* tap the three dots at the top, and choose *'Allow restricted settings'.* Then come back and turn it on.",
    hiDurationMs: 11106,
    enDurationMs: 10791,
  );

  static const OnbCueSpec accessSay = OnbCueSpec(
    id: 'access_say',
    hiText:
        'Aakhri kadam. Ye switch on karoge, to main tumhare phone pe *khud kaam* kar paungi.',
    enText:
        'Last step. Turn these on, and I can work on your phone *by myself.*',
    hiDurationMs: 5719,
    enDurationMs: 4393,
  );

  static const OnbCueSpec accessTrust = OnbCueSpec(
    id: 'access_trust',
    hiText:
        '*Accessibility* se main tumhare kehne pe phone chalaungi: app kholna, tap karna, message bhejna. Ye bhi *sirf tumhari madad* ke liye.',
    enText:
        "With *accessibility,* I'll use your phone when you ask: open apps, tap, send messages. That's *only to help you,* too.",
    hiDurationMs: 9246,
    enDurationMs: 8377,
  );

  static const OnbCueSpec accessBattery = OnbCueSpec(
    id: 'access_battery',
    hiText:
        '*Battery* wala sabse zaroori hai. Iske bina phone mujhe sula dega.',
    enText:
        'The *battery* one matters most. Without it, your phone will put me to sleep.',
    hiDurationMs: 4429,
    enDurationMs: 4945,
  );

  static const OnbCueSpec accessDone = OnbCueSpec(
    id: 'access_done',
    hiText: 'Bas! *Sab ho gaya.*',
    enText: "That's it! *All done.*",
    hiDurationMs: 1710,
    enDurationMs: 2076,
  );

  static const OnbCueSpec homeHello = OnbCueSpec(
    id: 'home_hello',
    hiText: '*Welcome to the future,* boss. Main taiyaar hoon, bas bolo.',
    enText: "*Welcome to the future,* boss. I'm ready. Just talk to me.",
    hiDurationMs: 3780,
    enDurationMs: 3943,
  );
}

/// UI copy strings for Intro Film, Wizard Steps, and Controls (SIYA branding).
abstract final class OnbStrings {
  static const String brandTitle = 'S I Y A';
  static const String compactBrand = 'SIYA';

  static String touchPrompt(String l) =>
      l == 'en' ? 'Touch the light' : 'Roshni ko chhuo';

  static String touchSubHint(String l) => l == 'en'
      ? 'Tap the hologram to awaken Siya'
      : 'Chhu kar Siya ko jagao';

  static String audioWaitHint(String l) =>
      l == 'en' ? 'Siya is speaking...' : 'Siya bol rahi hai...';

  static String filmLine1(String l) =>
      l == 'en' ? "I'm... *waking up.*" : 'Main... *jaag rahi* hoon.';

  static String filmLine2(String l) => l == 'en'
      ? "Whatever you tell me,\nI'll *remember.*"
      : 'Tum jo kahoge,\nmain *yaad rakhungi.*';

  static String filmLine3(String l) =>
      l == 'en' ? 'Just *one step* left...' : 'Bas *ek kadam* baaki hai...';

  static String filmSubtitle(String l) => l == 'en'
      ? '*Your AI.*\n*Your voice.*'
      : '*Tumhari AI.*\n*Tumhari awaaz.*';

  static String filmCta(String l) =>
      l == 'en' ? "Come on, let's begin" : 'Chalo, shuru karte hain';

  /// 7 capability labels synced to Maya's G9.b timings:
  /// Call, WhatsApp, YouTube, Alarm, Phone chalana, Gaane, Yaad dilana
  static List<String> capabilityLabels(String l) => l == 'en'
      ? const <String>[
          'Calls',
          'WhatsApp',
          'YouTube',
          'Alarms',
          'Runs your phone',
          'Music',
          'Reminders',
        ]
      : const <String>[
          'Call',
          'WhatsApp',
          'YouTube',
          'Alarm',
          'Phone chalana',
          'Gaane',
          'Yaad dilana',
        ];

  // Step 1: Gemini Key (without Paste button or Skip buttons)
  static String keyTitle(String l) =>
      l == 'en' ? 'Connect Gemini Brain' : 'Gemini Dimag Jodo';

  static String keyStep1(String l) => l == 'en'
      ? 'Tap "Get free key" below. Google AI Studio will open.'
      : 'Neeche "Free key lo" dabao. Google AI Studio khulega.';

  static String keyStep2(String l) => l == 'en'
      ? 'Sign in with your Google account.'
      : 'Apne Google account se login karo.';

  static String keyStep3(String l) => l == 'en'
      ? 'Tap "Create API key", pick any project, then tap "Copy".'
      : '"Create API key" dabao. Koi bhi project chuno. Phir "Copy" dabao.';

  static String keyStep4(String l) => l == 'en'
      ? 'Come back to Siya and enter your key below.'
      : 'Siya me wapas aao aur neeche apni key daalo.';

  static String getFreeKey(String l) =>
      l == 'en' ? 'Get free key' : 'Free key lo';

  static String keyHint(String l) =>
      l == 'en' ? 'Enter your key here' : 'Apni key yahan daalo';

  static String keyPrivacy(String l) => l == 'en'
      ? 'The key is free. It stays encrypted and is only used to run Siya for you.'
      : 'Key free hai. Ye encrypted rehti hai aur sirf tumhare liye Siya chalane me use hoti hai.';

  static String saveAndNext(String l) =>
      l == 'en' ? 'Save and continue' : 'Save karke aage badho';

  static String keySavedOk(String l) =>
      l == 'en' ? 'This key has been saved.' : 'Ye key save ho gayi hai.';

  static String keyInvalidFormat(String l) => l == 'en'
      ? 'Enter a valid Google Gemini API key (starts with AIza).'
      : 'Sahi Google Gemini API key daalo (AIza... se shuru hoti hai).';

  static String keyRejectedError(String l) => l == 'en'
      ? 'Google Gemini rejected this key. Copy the whole key and retry.'
      : 'Ye key Gemini ne accept nahi ki. Poori key copy karke daalo.';

  static String saveAnywayOffline(String l) =>
      l == 'en' ? 'Save anyway and continue' : 'Phir bhi save karke aage badho';

  // Step 2: Permissions
  static String permTitle(String l) =>
      l == 'en' ? 'Essential Permissions' : 'Zaroori Permissions';

  static String permSub(String l) => l == 'en'
      ? 'Allow these so Siya can hear you and help across apps'
      : 'Taaki Siya tumhe sun sake aur phone par madad kar sake';

  static String permMicTitle(String l) =>
      l == 'en' ? 'Microphone' : 'Microphone (Awaaz sunna)';

  static String permMicDesc(String l) => l == 'en'
      ? 'Hear your voice and respond instantly.'
      : 'Tumhari awaaz sunne aur baat karne ke liye.';

  static String permPhoneTitle(String l) =>
      l == 'en' ? 'Phone & Calls' : 'Phone aur Calls';

  static String permPhoneDesc(String l) => l == 'en'
      ? 'Place calls, see incoming callers and call screening.'
      : 'Call lagane, incoming caller pehchanne ke liye.';

  static String permContactsTitle(String l) =>
      l == 'en' ? 'Contacts' : 'Contacts';

  static String permContactsDesc(String l) => l == 'en'
      ? 'Find saved numbers when you call or message by name.'
      : 'Naam bol kar call ya message bhejne ke liye.';

  static String permSmsTitle(String l) =>
      l == 'en' ? 'SMS & Alerts' : 'SMS aur Messages';

  static String permSmsDesc(String l) => l == 'en'
      ? 'Read/send SMS and track banking expense alerts.'
      : 'SMS bhejne aur alert messages padhne ke liye.';

  static String permCameraTitle(String l) =>
      l == 'en' ? 'Camera' : 'Camera (Vision)';

  static String permCameraDesc(String l) => l == 'en'
      ? 'Look when you ask what is in front of the camera.'
      : 'Samne kya dikh raha hai ye dekhne ke liye.';

  static String permNotifTitle(String l) =>
      l == 'en' ? 'Notifications' : 'Notifications';

  static String permNotifDesc(String l) => l == 'en'
      ? 'Keep background voice active and show reminders.'
      : 'Background voice service aur reminders ke liye.';

  static String permMediaTitle(String l) =>
      l == 'en' ? 'Photos & Media' : 'Media aur Gallery';

  static String permMediaDesc(String l) => l == 'en'
      ? 'Access photos/videos for sharing and wallpaper.'
      : 'Gallery se photos, videos aur wallpaper ke liye.';

  static String permLocTitle(String l) =>
      l == 'en' ? 'Location' : 'Location';

  static String permLocDesc(String l) => l == 'en'
      ? 'Weather, maps and nearby place answers.'
      : 'Mausam aur aas-paas ki jagah batane ke liye.';

  static String permBtTitle(String l) =>
      l == 'en' ? 'Bluetooth Audio' : 'Bluetooth Headset';

  static String permBtDesc(String l) => l == 'en'
      ? 'Speak through wireless earbuds or car audio.'
      : 'Earbuds ya Bluetooth device se baat karne ke liye.';

  static String permNeedMic(String l) => l == 'en'
      ? 'Microphone permission is required first.'
      : 'Pehle Microphone permission allow karo.';

  static String requiredTag(String l) => l == 'en' ? 'REQUIRED' : 'ZAROORI';
  static String optionalTag(String l) => l == 'en' ? 'Optional' : 'Optional';
  static String allowedTag(String l) => l == 'en' ? 'Allowed' : 'Allow ho gaya';
  static String tapToAllow(String l) => l == 'en' ? 'Allow' : 'Allow karo';
  static String grantAllPerms(String l) =>
      l == 'en' ? 'Allow all permissions' : 'Sabhi permissions do';
  static String continueCta(String l) => l == 'en' ? 'Continue' : 'Aage badho';

  // Step 3: Background & Device Control
  static String accessTitle(String l) =>
      l == 'en' ? 'Background & Phone Control' : 'Background aur Phone Control';

  static String accessSub(String l) => l == 'en'
      ? 'Enable these switches in Settings so Siya works smoothly'
      : 'Settings me ye switches ON karo taaki Siya bina ruke chale';

  static String accBatteryTitle(String l) =>
      l == 'en' ? 'Ignore Battery Optimization' : 'Battery Optimization Band Karo';

  static String accBatteryDesc(String l) => l == 'en'
      ? 'Stops Android from putting Siya to sleep in the background.'
      : 'Android ko Siya ko sone se rokta hai (Sabse zaroori).';

  static String accOverlayTitle(String l) =>
      l == 'en' ? 'Display Over Other Apps' : 'Display Over Other Apps';

  static String accOverlayDesc(String l) => l == 'en'
      ? 'Shows Siya floating orb & responses over any app.'
      : 'Har app ke upar Siya ka voice orb dikhane ke liye.';

  static String accNotifTitle(String l) =>
      l == 'en' ? 'Notification Access' : 'Notification Access';

  static String accNotifDesc(String l) => l == 'en'
      ? 'Reads & replies to WhatsApp/SMS notifications on request.'
      : 'Tumhare kehne par messages padhne aur reply ke liye.';

  static String accAccessTitle(String l) =>
      l == 'en' ? 'Accessibility Service' : 'Accessibility Service';

  static String accAccessDesc(String l) => l == 'en'
      ? 'Opens apps, taps & scrolls automatically when you ask.'
      : 'Tumhare kehne par apps kholne aur tap karne ke liye.';

  static String accAssistantTitle(String l) =>
      l == 'en' ? 'Default Digital Assistant' : 'Default Assistant Role';

  static String accAssistantDesc(String l) => l == 'en'
      ? 'Optional: launch Siya directly from power button / gesture.'
      : 'Optional: power button ya swipe se turant Siya kholein.';

  static String restrictedTitle(String l) => l == 'en'
      ? 'Seeing "Restricted setting"?'
      : '"Restricted setting" likha aa raha hai?';

  static String restrictedBody(String l) => l == 'en'
      ? 'Open App info -> tap 3 dots (top-right) -> "Allow restricted settings" -> come back and toggle ON.'
      : 'App info kholo -> upar 3 dots dabao -> "Allow restricted settings" chuno -> wapas aake ON karo.';

  static String openAppInfo(String l) =>
      l == 'en' ? 'Open App Info' : 'App Info Kholo';

  static String finishSetup(String l) => l == 'en' ? 'All done' : 'Ho gaya';

  static String batteryRequiredWarn(String l) => l == 'en'
      ? 'Please disable Battery Optimization first so Siya does not sleep.'
      : 'Pehle Battery Optimization band karo taaki Siya background me na soye.';
}
