import 'dart:async';

import 'package:flutter/material.dart';

import '../bridge/siya_bridge.dart';
import 'hud_animated_text.dart';
import 'intro_film_overlay.dart';
import 'onboarding_theme.dart';
import 'setup_wizard_steps.dart';
import 'voice_orb_backdrop.dart';

/// Full-screen coordinator hosting the continuous Cosmic Voice Orb backdrop,
/// the 30s Intro Film, and the 3-step Glassmorphism Setup Wizard.
class OnboardingCoordinator extends StatefulWidget {
  const OnboardingCoordinator({
    super.key,
    required this.bridge,
    required this.startAtFilm,
    required this.replayIntroOnly,
    required this.initialLang,
    required this.initialHasKey,
    required this.initialApiKey,
    required this.onCompleted,
  });

  final SiyaBridge bridge;
  final bool startAtFilm;
  final bool replayIntroOnly;
  final String initialLang;
  final bool initialHasKey;
  final String initialApiKey;
  final ValueChanged<bool> onCompleted;

  @override
  State<OnboardingCoordinator> createState() => _OnboardingCoordinatorState();
}

class _OnboardingCoordinatorState extends State<OnboardingCoordinator> {
  late bool _inFilm;
  late int _step;
  late String _lang;
  bool _muted = false;
  bool _orbSpeaking = false;

  late OnbCueSpec _activeCue;
  int _activeCueDurMs = OnbCues.keySay.hiDurationMs;
  int _cueNonce = 0;

  StreamSubscription<Map<String, dynamic>>? _audioSub;
  Timer? _speakSafetyTimer;

  int get _firstStep => widget.initialHasKey ? 1 : 0;

  @override
  void initState() {
    super.initState();
    _lang = widget.initialLang == 'en' ? 'en' : 'hi';
    _inFilm = widget.startAtFilm;
    _step = _firstStep;
    _activeCue = _initialCueForStep(_step);
    _activeCueDurMs = _activeCue.durationMs(_lang);

    _audioSub = widget.bridge.onboardingAudioEvents.stream.listen(_onAudioEvent);

    if (!_inFilm) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _playCue(_activeCue);
      });
    }
  }

  OnbCueSpec _initialCueForStep(int step) => switch (step) {
        0 => OnbCues.keySay,
        1 => OnbCues.permSay,
        _ => OnbCues.accessSay,
      };

  OrbStage get _stage {
    if (_inFilm) return OrbStage.film;
    return switch (_step) {
      0 => OrbStage.key,
      1 => OrbStage.permissions,
      _ => OrbStage.access,
    };
  }

  void _onAudioEvent(Map<String, dynamic> event) {
    if (!mounted) return;
    final ev = event['event'] as String?;
    final cueId = event['cueId'] as String?;
    if (ev == 'cue_start' && cueId != null) {
      final dur = (event['durationMs'] as num?)?.toInt() ?? 0;
      _speakSafetyTimer?.cancel();
      final effectiveDur = dur > 0 ? dur : _activeCue.durationMs(_lang);
      setState(() {
        _orbSpeaking = true;
        if (cueId == _activeCue.id && dur > 0) {
          _activeCueDurMs = dur;
        }
      });
      _speakSafetyTimer = Timer(Duration(milliseconds: effectiveDur + 450), () {
        if (mounted) setState(() => _orbSpeaking = false);
      });
    } else if (ev == 'cue_done' || ev == 'cue_error') {
      if (cueId == null || cueId == _activeCue.id) {
        _speakSafetyTimer?.cancel();
        setState(() => _orbSpeaking = false);
      }
    }
  }

  void _playCue(OnbCueSpec cue) {
    _speakSafetyTimer?.cancel();
    setState(() {
      _activeCue = cue;
      _activeCueDurMs = cue.durationMs(_lang);
      _cueNonce++;
      _orbSpeaking = !_muted;
    });
    widget.bridge.playOnboardingCue(cue.id, _lang);
    _speakSafetyTimer = Timer(Duration(milliseconds: _activeCueDurMs + 550), () {
      if (mounted) setState(() => _orbSpeaking = false);
    });
  }

  void _toggleMute() {
    final next = !_muted;
    setState(() {
      _muted = next;
      if (next) _orbSpeaking = false;
    });
    widget.bridge.setIntroMuted(next);
    widget.bridge.setOnboardingCueMuted(next);
  }

  void _changeLang(String newLang) {
    final norm = newLang == 'en' ? 'en' : 'hi';
    if (norm == _lang) return;
    setState(() => _lang = norm);
    widget.bridge.setOnboardingLang(norm);
    if (!_inFilm) {
      _playCue(_activeCue);
    }
  }

  void _enterWizardFromFilm() {
    if (widget.replayIntroOnly) {
      widget.bridge.stopAllOnboardingAudio();
      widget.onCompleted(false);
      return;
    }
    setState(() {
      _inFilm = false;
      _step = _firstStep;
    });
    Future<void>.delayed(const Duration(milliseconds: 1150), () {
      if (mounted && !_inFilm) {
        _playCue(_initialCueForStep(_step));
      }
    });
  }

  void _goToStep(int nextStep) {
    setState(() => _step = nextStep);
    _playCue(_initialCueForStep(nextStep));
  }

  @override
  void dispose() {
    _speakSafetyTimer?.cancel();
    _audioSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = OnbPalettes.forStage(_stage);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (widget.replayIntroOnly) {
          widget.bridge.stopAllOnboardingAudio();
          widget.onCompleted(false);
        } else if (!_inFilm && _step > _firstStep) {
          _goToStep(_step - 1);
        }
      },
      child: Scaffold(
        backgroundColor: palette.skyTop,
        resizeToAvoidBottomInset: true,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Smooth Cosmic Voice Orb Backdrop with distinct color stage per screen
            VoiceOrbBackdrop(
              stage: _stage,
              speaking: _orbSpeaking,
              bright: !_inFilm,
              orbVisibility: _inFilm ? 0.0 : 1.0,
              orbScale: _inFilm ? 1.0 : 0.56,
              centerYFactor: _inFilm ? 0.36 : 0.145,
            ),

            // Crossfade between Intro Film & 3-Step Setup Wizard
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 1050),
              reverseDuration: const Duration(milliseconds: 600),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: _inFilm
                  ? IntroFilmOverlay(
                      key: const ValueKey('intro_film'),
                      bridge: widget.bridge,
                      lang: _lang,
                      muted: _muted,
                      onLangChanged: _changeLang,
                      onMuteToggled: _toggleMute,
                      onFinished: _enterWizardFromFilm,
                    )
                  : _buildWizardScaffold(context, palette),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWizardScaffold(BuildContext context, StagePalette palette) {
    final media = MediaQuery.of(context);
    final totalSteps = widget.initialHasKey ? 2 : 3;
    final displayStep = widget.initialHasKey ? _step : (_step + 1);
    final orbSpacerH = (media.size.height * 0.125).clamp(72.0, 118.0);

    return KeyedSubtree(
      key: const ValueKey('setup_wizard'),
      child: SafeArea(
        child: Column(
          children: [
            // Top Glass Pill Bar: Back + Stepper Dots + Language + Mute
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
              child: Row(
                children: [
                  if (_step > _firstStep)
                    GlassIconPillButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      accentColor: palette.accent,
                      onTap: () => _goToStep(_step - 1),
                    )
                  else
                    const SizedBox(width: 44),
                  const Spacer(),
                  _StepperIndicator(
                    currentStep: displayStep,
                    totalSteps: totalSteps,
                    accentColor: palette.accent,
                    accentSoft: palette.accentSoft,
                  ),
                  const Spacer(),
                  GlassLanguagePill(
                    lang: _lang,
                    accentColor: palette.accent,
                    onChanged: _changeLang,
                  ),
                  const SizedBox(width: 8),
                  GlassIconPillButton(
                    icon: _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    iconColor: _muted ? OnbColors.muted : OnbColors.white,
                    accentColor: palette.accent,
                    onTap: _toggleMute,
                  ),
                ],
              ),
            ),

            // Open showcase headroom so the glowing Voice Orb gleams cleanly above caption text
            SizedBox(height: orbSpacerH),

            // Frosted Glass HUD Caption Box with Step Tag & Word-by-Word Reveal
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
              child: FrostedGlassContainer(
                borderRadius: 22,
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
                accentColor: palette.accent,
                highlighted: _orbSpeaking,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: palette.accent.withOpacity(0.20),
                        border: Border.all(color: palette.accentSoft.withOpacity(0.42)),
                      ),
                      child: Text(
                        OnbStrings.stepTag(displayStep, totalSteps, _lang),
                        style: OnbType.label.copyWith(
                          fontSize: 11,
                          letterSpacing: 1.6,
                          color: palette.accentSoft,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 280),
                      child: HudAnimatedText(
                        key: ValueKey('cue_${_activeCue.id}_${_lang}_$_cueNonce'),
                        text: _activeCue.text(_lang),
                        durationMs: _activeCueDurMs,
                        style: OnbType.hudStatement,
                        accentColor: palette.accentSoft,
                        deepAccentColor: palette.accentDeep,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Scrollable Wizard Step Body
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 2, 18, 28),
                physics: const BouncingScrollPhysics(),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 360),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: switch (_step) {
                    0 => GeminiKeyStep(
                        key: const ValueKey('step_key'),
                        bridge: widget.bridge,
                        lang: _lang,
                        initialKey: widget.initialApiKey,
                        playCue: _playCue,
                        onNext: () => _goToStep(1),
                      ),
                    1 => PermissionsStep(
                        key: const ValueKey('step_perms'),
                        bridge: widget.bridge,
                        lang: _lang,
                        playCue: _playCue,
                        onNext: () => _goToStep(2),
                      ),
                    _ => BackgroundAccessStep(
                        key: const ValueKey('step_access'),
                        bridge: widget.bridge,
                        lang: _lang,
                        playCue: _playCue,
                        onFinish: () {
                          widget.bridge.stopAllOnboardingAudio();
                          widget.onCompleted(true);
                        },
                      ),
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepperIndicator extends StatelessWidget {
  const _StepperIndicator({
    required this.currentStep,
    required this.totalSteps,
    required this.accentColor,
    required this.accentSoft,
  });

  final int currentStep;
  final int totalSteps;
  final Color accentColor;
  final Color accentSoft;

  @override
  Widget build(BuildContext context) {
    return FrostedGlassContainer(
      borderRadius: 18,
      blurSigma: 18,
      accentColor: accentColor,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= totalSteps; i++) ...[
            if (i > 1)
              AnimatedContainer(
                duration: const Duration(milliseconds: 260),
                width: 20,
                height: 2,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  color: i <= currentStep ? accentSoft : Colors.white.withOpacity(0.22),
                ),
              ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              width: i == currentStep ? 11 : 8,
              height: i == currentStep ? 11 : 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i == currentStep
                    ? accentSoft
                    : (i < currentStep ? accentColor : Colors.white.withOpacity(0.18)),
                border: Border.all(
                  color: i <= currentStep ? accentSoft : Colors.white.withOpacity(0.35),
                  width: 1.2,
                ),
                boxShadow: i == currentStep
                    ? [BoxShadow(color: accentColor.withOpacity(0.75), blurRadius: 8)]
                    : null,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Velvet Dusk & Rose-Gold Frosted Glassmorphism Home Arrival Banner.
class HomeGreetingOverlay extends StatefulWidget {
  const HomeGreetingOverlay({
    super.key,
    required this.bridge,
    required this.lang,
    required this.onDismissed,
  });

  final SiyaBridge bridge;
  final String lang;
  final VoidCallback onDismissed;

  @override
  State<HomeGreetingOverlay> createState() => _HomeGreetingOverlayState();
}

class _HomeGreetingOverlayState extends State<HomeGreetingOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fadeCtrl;
  Timer? _autoDismiss;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 460),
    )..forward();

    const cue = OnbCues.homeHello;
    final durMs = cue.durationMs(widget.lang);
    widget.bridge.playOnboardingCue(cue.id, widget.lang);

    _autoDismiss = Timer(Duration(milliseconds: durMs + 1600), _dismiss);
  }

  Future<void> _dismiss() async {
    _autoDismiss?.cancel();
    if (!mounted) return;
    await _fadeCtrl.reverse();
    if (mounted) widget.onDismissed();
  }

  @override
  void dispose() {
    _autoDismiss?.cancel();
    _fadeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final safeTop = MediaQuery.of(context).padding.top;
    const cue = OnbCues.homeHello;
    const palette = OnbPalettes.home;

    return Positioned(
      top: safeTop + 14,
      left: 16,
      right: 16,
      child: FadeTransition(
        opacity: CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOutCubic),
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, -0.2),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOutCubic)),
          child: GestureDetector(
            onTap: _dismiss,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    palette.skyTop.withOpacity(0.92),
                    palette.skyBot.withOpacity(0.94),
                  ],
                ),
              ),
              child: FrostedGlassContainer(
                borderRadius: 24,
                padding: const EdgeInsets.fromLTRB(18, 15, 18, 16),
                accentColor: palette.accent,
                highlighted: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: palette.accentSoft,
                            boxShadow: [
                              BoxShadow(color: palette.accent.withOpacity(0.85), blurRadius: 10),
                            ],
                          ),
                        ),
                        const SizedBox(width: 9),
                        Text(
                          OnbStrings.brandTitle,
                          style: OnbType.label.copyWith(
                            color: palette.accentSoft,
                            letterSpacing: 2.6,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        const Icon(Icons.close_rounded, color: OnbColors.soft, size: 18),
                      ],
                    ),
                    const SizedBox(height: 10),
                    HudAnimatedText(
                      text: cue.text(widget.lang),
                      durationMs: cue.durationMs(widget.lang),
                      style: OnbType.hudStatement.copyWith(fontSize: 19.5),
                      accentColor: palette.accentSoft,
                      deepAccentColor: palette.accentDeep,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
