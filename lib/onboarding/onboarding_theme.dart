import 'dart:ui';

import 'package:flutter/material.dart';

/// Cosmic palette constants matching the dark celestial Siya onboarding atmosphere.
abstract final class OnbColors {
  static const Color bg = Color(0xFF040714);
  static const Color primary = Color(0xFF1795FD);
  static const Color ice = Color(0xFF8FD3FF);
  static const Color cyan = Color(0xFF00D4FF);
  static const Color gold = Color(0xFFFFC857);
  static const Color text = Color(0xFFF1F5FD);
  static const Color white = Color(0xFFFFFFFF);
  static const Color soft = Color(0xFFE0ECFF);
  static const Color muted = Color(0xFF9EACC7);
  static const Color dimMuted = Color(0xFF8493B2);
  static const Color error = Color(0xFFFF5C7A);
  static const Color pending = Color(0xFFFFB45C);
  static const Color subtleFill = Color(0x14FFFFFF);
  static const Color border = Color(0x2EFFFFFF);
}

/// Visual mood stages for the persistent Voice Orb backdrop.
enum OrbStage { film, key, permissions, access, home }

class StagePalette {
  const StagePalette({
    required this.skyTop,
    required this.skyMid,
    required this.skyBot,
    required this.accent,
    required this.accentSoft,
    required this.accentDeep,
    required this.auroras,
    required this.horizonColor,
    required this.starDim,
    required this.orbitDim,
    required this.auroraDim,
    required this.orbDim,
  });

  final Color skyTop;
  final Color skyMid;
  final Color skyBot;
  final Color accent;
  final Color accentSoft;
  final Color accentDeep;
  final List<Color> auroras;
  final Color horizonColor;
  final double starDim;
  final double orbitDim;
  final double auroraDim;
  final double orbDim;

  static StagePalette lerp(StagePalette a, StagePalette b, double t) {
    final k = t.clamp(0.0, 1.0);
    return StagePalette(
      skyTop: Color.lerp(a.skyTop, b.skyTop, k)!,
      skyMid: Color.lerp(a.skyMid, b.skyMid, k)!,
      skyBot: Color.lerp(a.skyBot, b.skyBot, k)!,
      accent: Color.lerp(a.accent, b.accent, k)!,
      accentSoft: Color.lerp(a.accentSoft, b.accentSoft, k)!,
      accentDeep: Color.lerp(a.accentDeep, b.accentDeep, k)!,
      auroras: List<Color>.generate(
        4,
        (i) => Color.lerp(a.auroras[i], b.auroras[i], k)!,
      ),
      horizonColor: Color.lerp(a.horizonColor, b.horizonColor, k)!,
      starDim: a.starDim + (b.starDim - a.starDim) * k,
      orbitDim: a.orbitDim + (b.orbitDim - a.orbitDim) * k,
      auroraDim: a.auroraDim + (b.auroraDim - a.auroraDim) * k,
      orbDim: a.orbDim + (b.orbDim - a.orbDim) * k,
    );
  }
}

/// Distinct, high-contrast color themes per onboarding stage.
abstract final class OnbPalettes {
  /// Intro Film: Deep Cosmic Midnight & Electric Cyan (#040714 -> #091533)
  static const StagePalette film = StagePalette(
    skyTop: Color(0xFF040714),
    skyMid: Color(0xFF060E24),
    skyBot: Color(0xFF091533),
    accent: Color(0xFF00D4FF),
    accentSoft: Color(0xFF9CEEFF),
    accentDeep: Color(0xFF1795FD),
    auroras: [
      Color(0x520088FF),
      Color(0x4600D4FF),
      Color(0x3C183B8C),
      Color(0x400E6BA8),
    ],
    horizonColor: Color(0x4800D4FF),
    starDim: 0.35,
    orbitDim: 0.65,
    auroraDim: 0.90,
    orbDim: 0.0,
  );

  /// Step 1 (Gemini Key): Royal Indigo & Sapphire Blue (#07061A -> #14123B)
  static const StagePalette key = StagePalette(
    skyTop: Color(0xFF07061A),
    skyMid: Color(0xFF0D0B2B),
    skyBot: Color(0xFF14123B),
    accent: Color(0xFF7B8BFF),
    accentSoft: Color(0xFFC2CAFF),
    accentDeep: Color(0xFF4F46E5),
    auroras: [
      Color(0x584338CA),
      Color(0x482563EB),
      Color(0x406D28D9),
      Color(0x441D4ED8),
    ],
    horizonColor: Color(0x4C6366F1),
    starDim: 0.55,
    orbitDim: 1.0,
    auroraDim: 1.0,
    orbDim: 0.88,
  );

  /// Step 2 (Permissions): Deep Emerald & Teal Cyan (#041214 -> #0A292E)
  static const StagePalette permissions = StagePalette(
    skyTop: Color(0xFF041214),
    skyMid: Color(0xFF071D21),
    skyBot: Color(0xFF0A292E),
    accent: Color(0xFF22E6C1),
    accentSoft: Color(0xFFA2FCEB),
    accentDeep: Color(0xFF059669),
    auroras: [
      Color(0x540D9488),
      Color(0x46059669),
      Color(0x3E0891B2),
      Color(0x4410B981),
    ],
    horizonColor: Color(0x4A14E2BA),
    starDim: 0.55,
    orbitDim: 1.0,
    auroraDim: 1.0,
    orbDim: 0.88,
  );

  /// Step 3 (Background Access): Obsidian & Warm Amber Gold (#120C05 -> #261808)
  static const StagePalette access = StagePalette(
    skyTop: Color(0xFF120C05),
    skyMid: Color(0xFF1B1206),
    skyBot: Color(0xFF261808),
    accent: Color(0xFFFFB84D),
    accentSoft: Color(0xFFFFE3B0),
    accentDeep: Color(0xFFD97706),
    auroras: [
      Color(0x54B45309),
      Color(0x46D97706),
      Color(0x3E78350F),
      Color(0x42F59E0B),
    ],
    horizonColor: Color(0x4AFFB347),
    starDim: 0.50,
    orbitDim: 1.0,
    auroraDim: 1.0,
    orbDim: 0.88,
  );

  /// Home Greeting: Velvet Dusk & Rose-Gold (#120610 -> #291022)
  static const StagePalette home = StagePalette(
    skyTop: Color(0xFF120610),
    skyMid: Color(0xFF1D0B19),
    skyBot: Color(0xFF291022),
    accent: Color(0xFFFF72B6),
    accentSoft: Color(0xFFFFC9E3),
    accentDeep: Color(0xFFDB2777),
    auroras: [
      Color(0x54BE185D),
      Color(0x46EC4899),
      Color(0x3E831843),
      Color(0x42F472B6),
    ],
    horizonColor: Color(0x4CFF72B6),
    starDim: 0.45,
    orbitDim: 0.90,
    auroraDim: 1.0,
    orbDim: 1.0,
  );

  static StagePalette forStage(OrbStage s) => switch (s) {
        OrbStage.film => film,
        OrbStage.key => key,
        OrbStage.permissions => permissions,
        OrbStage.access => access,
        OrbStage.home => home,
      };
}

/// Rajdhani typography styles with high-contrast legibility shadows.
abstract final class OnbType {
  static const String family = 'Rajdhani';

  static const List<Shadow> softTextShadow = [
    Shadow(color: Color(0xAA000000), blurRadius: 8, offset: Offset(0, 1.5)),
  ];

  static TextStyle heroTitle = const TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w700,
    fontSize: 36,
    letterSpacing: 8.0,
    height: 1.05,
    color: OnbColors.white,
  );

  static TextStyle filmStatement = const TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w700,
    fontSize: 24,
    height: 1.32,
    letterSpacing: 0.25,
    color: OnbColors.white,
    shadows: softTextShadow,
  );

  static TextStyle hudStatement = const TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w700,
    fontSize: 21,
    height: 1.28,
    letterSpacing: 0.2,
    color: OnbColors.white,
    shadows: softTextShadow,
  );

  static TextStyle cardTitle = const TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w700,
    fontSize: 16.5,
    height: 1.22,
    letterSpacing: 0.2,
    color: OnbColors.white,
    shadows: softTextShadow,
  );

  static TextStyle body = const TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w500,
    fontSize: 14.2,
    height: 1.38,
    color: OnbColors.soft,
  );

  static TextStyle label = const TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w600,
    fontSize: 13,
    height: 1.25,
    color: OnbColors.muted,
  );

  static TextStyle cta = const TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w700,
    fontSize: 16.5,
    letterSpacing: 0.55,
    color: OnbColors.white,
    shadows: [
      Shadow(color: Color(0x88000000), blurRadius: 6, offset: Offset(0, 1)),
    ],
  );
}

/// True frosted Glassmorphism surface with BackdropFilter blur (`sigma 18`),
/// translucent dark-glass fill (`white @ 0.08`), `1.2px` luminous gradient border, and soft shadows.
class FrostedGlassContainer extends StatelessWidget {
  const FrostedGlassContainer({
    super.key,
    required this.child,
    this.borderRadius = 22.0,
    this.padding = const EdgeInsets.all(16),
    this.blurSigma = 18.0,
    this.fillOpacity = 0.08,
    this.accentColor = OnbColors.ice,
    this.highlighted = false,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final double blurSigma;
  final double fillOpacity;
  final Color accentColor;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final baseTint = highlighted
        ? accentColor.withOpacity(0.14)
        : Colors.white.withOpacity(fillOpacity);

    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.42),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
          if (highlighted)
            BoxShadow(
              color: accentColor.withOpacity(0.22),
              blurRadius: 20,
              spreadRadius: -2,
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: CustomPaint(
            foregroundPainter: _GlassGradientBorderPainter(
              radius: borderRadius,
              strokeWidth: 1.2,
              accentColor: accentColor,
              highlighted: highlighted,
            ),
            child: Container(
              padding: padding,
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.alphaBlend(baseTint, const Color(0x6B070B16)),
                    Color.alphaBlend(
                      Colors.white.withOpacity(fillOpacity * 0.45),
                      const Color(0x88050811),
                    ),
                  ],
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
    required this.highlighted,
  });

  final double radius;
  final double strokeWidth;
  final Color accentColor;
  final bool highlighted;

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
        colors: [
          Colors.white.withOpacity(highlighted ? 0.55 : 0.36),
          accentColor.withOpacity(highlighted ? 0.72 : 0.32),
          Colors.white.withOpacity(0.10),
        ],
        stops: const [0.0, 0.52, 1.0],
      ).createShader(rect);
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _GlassGradientBorderPainter oldDelegate) =>
      oldDelegate.radius != radius ||
      oldDelegate.accentColor != accentColor ||
      oldDelegate.highlighted != highlighted;
}

/// Sleek glowing glass-gradient primary CTA pill with high contrast.
class GlowingGlassButton extends StatelessWidget {
  const GlowingGlassButton({
    super.key,
    required this.label,
    required this.accentColor,
    required this.deepColor,
    required this.onTap,
    this.enabled = true,
    this.loading = false,
    this.pulse = 0.35,
    this.icon,
    this.height = 54,
  });

  final String label;
  final Color accentColor;
  final Color deepColor;
  final VoidCallback onTap;
  final bool enabled;
  final bool loading;
  final double pulse;
  final IconData? icon;
  final double height;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(height * 0.52);
    return GestureDetector(
      onTap: loading ? null : onTap,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.45),
                    blurRadius: 16,
                    offset: const Offset(0, 8),
                  ),
                  BoxShadow(
                    color: accentColor.withOpacity(0.30 + 0.18 * pulse),
                    blurRadius: 24,
                    spreadRadius: 0.5,
                  ),
                ]
              : [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: enabled
                    ? LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          accentColor.withOpacity(0.88),
                          deepColor.withOpacity(0.92),
                        ],
                      )
                    : LinearGradient(
                        colors: [
                          Colors.white.withOpacity(0.08),
                          Colors.white.withOpacity(0.04),
                        ],
                      ),
                border: Border.all(
                  width: 1.2,
                  color: enabled
                      ? Colors.white.withOpacity(0.55 + 0.2 * pulse)
                      : Colors.white.withOpacity(0.18),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (loading) ...[
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        valueColor: AlwaysStoppedAnimation<Color>(OnbColors.white),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OnbType.cta.copyWith(
                        color: enabled ? OnbColors.white : OnbColors.muted,
                      ),
                    ),
                  ),
                  if (!loading && icon != null) ...[
                    const SizedBox(width: 8),
                    Icon(
                      icon,
                      size: 19,
                      color: enabled ? OnbColors.white : OnbColors.muted,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Frosted circular icon button for top HUD controls (Mute, Back).
class GlassIconPillButton extends StatelessWidget {
  const GlassIconPillButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.accentColor = OnbColors.ice,
    this.iconColor = OnbColors.white,
    this.size = 44,
  });

  final IconData icon;
  final VoidCallback onTap;
  final Color accentColor;
  final Color iconColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: FrostedGlassContainer(
        borderRadius: size / 2,
        blurSigma: 18,
        accentColor: accentColor,
        padding: EdgeInsets.zero,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(child: Icon(icon, color: iconColor, size: 20)),
        ),
      ),
    );
  }
}

/// Frosted glass HI | EN segmented pill shared across Intro Film and Setup Wizard.
class GlassLanguagePill extends StatelessWidget {
  const GlassLanguagePill({
    super.key,
    required this.lang,
    required this.accentColor,
    required this.onChanged,
  });

  final String lang;
  final Color accentColor;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return FrostedGlassContainer(
      borderRadius: 20,
      blurSigma: 18,
      accentColor: accentColor,
      padding: const EdgeInsets.all(3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _LangPillSegment(
            label: 'HI',
            active: lang != 'en',
            accentColor: accentColor,
            onTap: () => onChanged('hi'),
          ),
          _LangPillSegment(
            label: 'EN',
            active: lang == 'en',
            accentColor: accentColor,
            onTap: () => onChanged('en'),
          ),
        ],
      ),
    );
  }
}

class _LangPillSegment extends StatelessWidget {
  const _LangPillSegment({
    required this.label,
    required this.active,
    required this.accentColor,
    required this.onTap,
  });

  final String label;
  final bool active;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: active ? accentColor.withOpacity(0.32) : Colors.transparent,
          border: active ? Border.all(color: Colors.white.withOpacity(0.45), width: 0.9) : null,
        ),
        child: Text(
          label,
          style: OnbType.label.copyWith(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: active ? OnbColors.white : OnbColors.muted,
          ),
        ),
      ),
    );
  }
}

/// Pre-recorded audio cues in `assets/audio/onb_{hi,en}_<id>.m4a` with exact fallback durations.
class OnbCueSpec {
  const OnbCueSpec({
    required this.id,
    required this.hiDurationMs,
    required this.enDurationMs,
    required this.hiText,
    required this.enText,
  });

  final String id;
  final int hiDurationMs;
  final int enDurationMs;
  final String hiText;
  final String enText;

  String text(String lang) => lang == 'en' ? enText : hiText;
  int durationMs(String lang) => lang == 'en' ? enDurationMs : hiDurationMs;
}

abstract final class OnbCues {
  static const keySay = OnbCueSpec(
    id: 'key_say',
    hiDurationMs: 5395,
    enDurationMs: 4669,
    hiText: 'Dimag jodne ke liye *free Gemini key* chahiye.',
    enText: 'To connect my mind, I need a *free Gemini key*.',
  );
  static const keyOk = OnbCueSpec(
    id: 'key_ok',
    hiDurationMs: 3077,
    enDurationMs: 2825,
    hiText: 'Badhiya — *key chal rahi hai*. Aage badho.',
    enText: "Nice — *that key works*. Let's keep going.",
  );
  static const keyBad = OnbCueSpec(
    id: 'key_bad',
    hiDurationMs: 4418,
    enDurationMs: 4071,
    hiText: 'Ye key *kaam nahi kar rahi* — dobara check karo.',
    enText: "That key *didn't go through* — check it again.",
  );
  static const keyHave = OnbCueSpec(
    id: 'key_have',
    hiDurationMs: 3877,
    enDurationMs: 3279,
    hiText: 'Theek hai, jab taiyaar ho *Settings* mein daal dena.',
    enText: "Alright, drop it in *Settings* whenever you're ready.",
  );

  static const permSay = OnbCueSpec(
    id: 'perm_say',
    hiDurationMs: 5780,
    enDurationMs: 4725,
    hiText: 'Har kaam ke liye *permission* chahiye — sirf wahi maangti hoon jo zaroori hai.',
    enText: "Every capability needs its own *permission* — I only ask for what's needed.",
  );
  static const permTrust = OnbCueSpec(
    id: 'perm_trust',
    hiDurationMs: 8366,
    enDurationMs: 7597,
    hiText: 'Sirf *aapke bolne par* sunti hoon. Baaki sab phone par rehta hai — aapka bharosa *meri pehli shart* hai.',
    enText: 'I only listen *when you ask*. Everything stays on your phone — your trust *comes first*.',
  );
  static const permMicNo = OnbCueSpec(
    id: 'perm_mic_no',
    hiDurationMs: 4379,
    enDurationMs: 4346,
    hiText: 'Bina *mic* ke sun nahi paungi — pehle woh allow karo.',
    enText: "Without the *mic* I can't hear you — allow that one first.",
  );
  static const permDone = OnbCueSpec(
    id: 'perm_done',
    hiDurationMs: 2823,
    enDurationMs: 2435,
    hiText: 'Permissions done. *Aakhri step*.',
    enText: 'Permissions set. *One last step*.',
  );

  static const restrictedHelp = OnbCueSpec(
    id: 'restricted_help',
    hiDurationMs: 11106,
    enDurationMs: 10791,
    hiText: 'Android naye apps ko rokta hai — App info kholo, *upar 3 dots* dabao, phir *Restricted settings allow* karo. Phir aake switch ON ho jayega.',
    enText: 'Android locks this on fresh installs — open App info, tap the *3 dots* at the top right, then allow *Restricted settings*. Then come back and the switch turns ON.',
  );
  static const accessSay = OnbCueSpec(
    id: 'access_say',
    hiDurationMs: 5719,
    enDurationMs: 4393,
    hiText: 'In settings ke bina *main background mein zinda nahi reh paungi*.',
    enText: 'These let me *stay awake* and tap things for you.',
  );
  static const accessTrust = OnbCueSpec(
    id: 'access_trust',
    hiDurationMs: 9246,
    enDurationMs: 8377,
    hiText: 'Main *aapke ishaare par* kaam karti hoon — screen sirf tab dekhti hoon jab aap kuch *karne ko kaho*.',
    enText: 'I only act *on your command* — your screen stays private until you *ask me to help*.',
  );
  static const accessBattery = OnbCueSpec(
    id: 'access_battery',
    hiDurationMs: 4429,
    enDurationMs: 4945,
    hiText: 'Battery ON hai to *Android mujhe maar dega* — kam se kam yeh allow karo.',
    enText: 'Android will *kill me in the background* without this — turn battery optimization off.',
  );
  static const accessDone = OnbCueSpec(
    id: 'access_done',
    hiDurationMs: 1710,
    enDurationMs: 2076,
    hiText: 'Ho gaya. *Chalte hain*.',
    enText: "Done. *Let's go*.",
  );

  static const homeHello = OnbCueSpec(
    id: 'home_hello',
    hiDurationMs: 3780,
    enDurationMs: 3943,
    hiText: '*Welcome to the future,* boss. Main taiyaar hoon, bas bolo.',
    enText: "*Welcome to the future,* boss. I'm ready — just speak.",
  );
}

/// All Hinglish (`hi`) and English (`en`) UI copy for the Intro Film and 3-step Wizard.
abstract final class OnbStrings {
  static String touchPrompt(String lang) => lang == 'en' ? 'Touch the light' : 'Roshni ko chhuo';
  static String touchSub(String lang) => lang == 'en' ? 'Tap anywhere to awaken SIYA' : 'SIYA ko jagane ke liye kahin bhi tap karein';

  static String filmLine1(String lang) => lang == 'en'
      ? 'Everyone has an AI that *answers questions*.\nNobody has one that *stays with them*.'
      : 'Sabke paas aik AI hai jo *sawaal sunta hai*.\nKisi ke paas woh nahi jo *aapke saath rehta hai*.';

  static String filmLine2(String lang) => lang == 'en'
      ? 'I reach across *your apps*, your calls, your messages, *your screen*...'
      : 'Main *har app mein* ja sakti hoon, har call, har message, *har screen*...';

  static String filmLine3(String lang) => lang == 'en'
      ? 'And it is built *only for you* — to remember, to help, *to stay*.'
      : 'Aur sirf *aapke liye banaa hai* — yaad rakhna, madad karna, *saath chalna*.';

  static const String brandTitle = 'SIYA';
  static const String brandTagline = 'NEURAL VOICE COMPANION';

  static String filmLine4(String lang) => lang == 'en'
      ? 'My name is *Siya*. Ready?'
      : 'Mera naam *Siya* hai. Chalein?';

  static String filmCta(String lang) => lang == 'en' ? "Let's begin" : 'Chalo, shuru karte hain';

  // Step 1: Gemini Key
  static String stepTag(int step, int total, String lang) =>
      lang == 'en' ? 'STEP $step OF $total' : 'STEP $step / $total';

  static String keyTitle(String lang) => lang == 'en' ? 'Connect Gemini Brain' : 'Gemini Dimag Jodo';
  static String keyStep1(String lang) => lang == 'en'
      ? 'Open Google AI Studio and sign in with your Google account'
      : 'Google AI Studio kholo aur apne Google account se login karo';
  static String keyStep2(String lang) => lang == 'en'
      ? 'Tap "Create API key" on the top right (it is 100% free)'
      : 'Upar "Create API key" par tap karo (yeh 100% free hai)';
  static String keyStep3(String lang) => lang == 'en'
      ? 'Copy your key (starts with AIza...) and come back here'
      : 'Apni key copy karo (AIza... se shuru hoti hai) aur wapas aao';
  static String keyStep4(String lang) => lang == 'en'
      ? 'Paste below — Siya connects live in seconds'
      : 'Neeche paste karo — Siya kuch hi seconds mein connect hogi';

  static String getFreeKey(String lang) => lang == 'en' ? 'Get free key' : 'Free key lo';
  static String pasteKey(String lang) => lang == 'en' ? 'Paste' : 'Paste karo';
  static String keyHint(String lang) => lang == 'en' ? 'Paste AIza... Gemini API key' : 'AIza... Gemini key yahan paste karo';
  static String showKey(String lang) => lang == 'en' ? 'Show' : 'Dikhao';
  static String hideKey(String lang) => lang == 'en' ? 'Hide' : 'Chhupao';
  static String saveAndContinue(String lang) => lang == 'en' ? 'Save & continue' : 'Save karke aage badho';
  static String saveWithoutCheck(String lang) => lang == 'en' ? 'Save without check' : 'Bina check kiye save karo';
  static String testingKey(String lang) => lang == 'en' ? 'Testing key...' : 'Key check ho rahi hai...';
  static String alreadyEnteredKey(String lang) => lang == 'en' ? 'I already added a key' : 'Maine key pehle hi daal di hai';

  // Step 2: Permissions
  static String permTitle(String lang) => lang == 'en' ? 'Allow Permissions' : 'Permissions Allow Karo';
  static String permSub(String lang) => lang == 'en'
      ? 'Everything stays private on your phone'
      : 'Aapka saara data aapke phone par hi safe rehta hai';
  static String allowAll(String lang) => lang == 'en' ? 'Allow all' : 'Sab allow karo';
  static String nextStep(String lang) => lang == 'en' ? 'Continue' : 'Aage badho';
  static String requiredTag(String lang) => lang == 'en' ? 'REQUIRED' : 'ZAROORI';
  static String allowedTag(String lang) => lang == 'en' ? 'Allowed' : 'Allowed';
  static String tapToAllow(String lang) => lang == 'en' ? 'Allow' : 'Allow';

  // Step 3: Background Access
  static String accessTitle(String lang) => lang == 'en' ? 'Background & Control' : 'Background Access';
  static String accessSub(String lang) => lang == 'en'
      ? 'So Siya can wake on voice and automate actions smoothly'
      : 'Taaki Siya voice par jaage aur phone automate kar sake';
  static String restrictedTitle(String lang) => lang == 'en' ? 'Switch greyed out?' : 'Switch greyed out dikhe to?';
  static String openAppInfo(String lang) => lang == 'en' ? 'Open App info' : 'App info kholo';
  static String finishSetup(String lang) => lang == 'en' ? 'All done' : 'Ho gaya';
}
