import 'package:flutter/material.dart';

/// Cosmic palette constants matching the dark celestial Siya onboarding atmosphere.
abstract final class OnbColors {
  static const Color bg = Color(0xFF03050C);
  static const Color primary = Color(0xFF1795FD);
  static const Color ice = Color(0xFF8FD3FF);
  static const Color gold = Color(0xFFFFC857);
  static const Color text = Color(0xFFE8EEF8);
  static const Color white = Color(0xFFFFFFFF);
  static const Color soft = Color(0xFFDCEAFF);
  static const Color muted = Color(0xFF8D9BB5);
  static const Color dimMuted = Color(0xFF7A8AA6);
  static const Color error = Color(0xFFFF5C7A);
  static const Color pending = Color(0xFFFFB45C);
  static const Color subtleFill = Color(0x0FFFFFFF);
  static const Color border = Color(0x24FFFFFF);
  static const Color cardFill = Color(0x140C1528);
  static const Color cardBorder = Color(0x288FD3FF);
}

/// Visual mood stages for the persistent Voice Orb backdrop.
enum OrbStage { film, key, permissions, access, home }

class StagePalette {
  const StagePalette({
    required this.skyTop,
    required this.skyMid,
    required this.skyBot,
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

abstract final class OnbPalettes {
  static const StagePalette film = StagePalette(
    skyTop: Color(0xFF03050C),
    skyMid: Color(0xFF050A18),
    skyBot: Color(0xFF070D20),
    auroras: [
      Color(0x3A0E2A6B),
      Color(0x2E2A1A5E),
      Color(0x2A0B3B4A),
      Color(0x30123A8A),
    ],
    horizonColor: Color(0x2E1795FD),
    starDim: 0.0,
    orbitDim: 0.45,
    auroraDim: 0.75,
    orbDim: 0.0,
  );

  static const StagePalette key = StagePalette(
    skyTop: Color(0xFF03060F),
    skyMid: Color(0xFF051026),
    skyBot: Color(0xFF071530),
    auroras: [
      Color(0x4A0F3A8C),
      Color(0x3E0A5C7A),
      Color(0x342B2370),
      Color(0x3C0D4A9E),
    ],
    horizonColor: Color(0x3A22B8FF),
    starDim: 0.22,
    orbitDim: 1.0,
    auroraDim: 1.0,
    orbDim: 0.75,
  );

  static const StagePalette permissions = StagePalette(
    skyTop: Color(0xFF03070E),
    skyMid: Color(0xFF051419),
    skyBot: Color(0xFF081A22),
    auroras: [
      Color(0x440B5560),
      Color(0x3E3A1F78),
      Color(0x36164A7A),
      Color(0x3A0F6A6A),
    ],
    horizonColor: Color(0x341FD1C1),
    starDim: 0.22,
    orbitDim: 1.0,
    auroraDim: 1.0,
    orbDim: 0.75,
  );

  static const StagePalette access = StagePalette(
    skyTop: Color(0xFF05060C),
    skyMid: Color(0xFF0B0E1C),
    skyBot: Color(0xFF151320),
    auroras: [
      Color(0x3A5A3E10),
      Color(0x381A2F6E),
      Color(0x30704A12),
      Color(0x322A1D5A),
    ],
    horizonColor: Color(0x30FFB347),
    starDim: 0.22,
    orbitDim: 1.0,
    auroraDim: 1.0,
    orbDim: 0.75,
  );

  static const StagePalette home = StagePalette(
    skyTop: Color(0xFF07050A),
    skyMid: Color(0xFF140B14),
    skyBot: Color(0xFF221214),
    auroras: [
      Color(0x40703A18),
      Color(0x383D1E4A),
      Color(0x34804A1A),
      Color(0x301E2F6A),
    ],
    horizonColor: Color(0x40FF9F5A),
    starDim: 0.16,
    orbitDim: 0.80,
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

/// Rajdhani typography styles matching the HUD & wizard surfaces.
abstract final class OnbType {
  static const String family = 'Rajdhani';

  static TextStyle heroTitle = const TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w700,
    fontSize: 32,
    letterSpacing: 3.4,
    height: 1.08,
    color: OnbColors.text,
  );

  static TextStyle filmStatement = const TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w700,
    fontSize: 25,
    height: 1.32,
    letterSpacing: 0.2,
    color: OnbColors.text,
  );

  static TextStyle hudStatement = const TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w700,
    fontSize: 23,
    height: 1.28,
    letterSpacing: 0.15,
    color: OnbColors.text,
  );

  static TextStyle cardTitle = const TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w700,
    fontSize: 16,
    height: 1.25,
    color: OnbColors.text,
  );

  static TextStyle body = const TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w500,
    fontSize: 14,
    height: 1.4,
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
    fontSize: 16,
    letterSpacing: 0.5,
    color: OnbColors.white,
  );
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
  static const keySkip = OnbCueSpec(
    id: 'key_skip',
    hiDurationMs: 3548,
    enDurationMs: 3069,
    hiText: 'Abhi skip kiya — bina key ke *baat nahi hogi*.',
    enText: "Skipped for now — I *can't talk* until you add a key.",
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

  static const List<OnbCueSpec> all = [
    keySay,
    keyOk,
    keyBad,
    keyHave,
    keySkip,
    permSay,
    permTrust,
    permMicNo,
    permDone,
    restrictedHelp,
    accessSay,
    accessTrust,
    accessBattery,
    accessDone,
    homeHello,
  ];

  static OnbCueSpec? byId(String id) {
    for (final c in all) {
      if (c.id == id) return c;
    }
    return null;
  }
}

/// All Hinglish (`hi`) and English (`en`) UI copy for the Intro Film and 3-step Wizard.
abstract final class OnbStrings {
  static String touchPrompt(String lang) => lang == 'en' ? 'Touch the light' : 'Roshni ko chhuo';
  static String touchSub(String lang) => lang == 'en' ? 'Tap anywhere to begin' : 'Shuru karne ke liye kahin bhi tap karein';
  static String skip(String lang) => 'Skip';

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
  static String skipForNow(String lang) => lang == 'en' ? 'Skip for now' : 'Abhi skip karo';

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
