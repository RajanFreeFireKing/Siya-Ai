import 'dart:async';

import 'package:flutter/material.dart';

import '../bridge/siya_bridge.dart';
import 'hud_animated_text.dart';
import 'intro_film_overlay.dart';
import 'onboarding_theme.dart';
import 'setup_wizard_steps.dart';
import 'voice_orb_backdrop.dart';

/// Full-screen coordinator hosting the continuous Cosmic Voice Orb backdrop,
/// the 30s Intro Film, and the 3-step voice-guided Setup Wizard.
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
  late int _step; // 0: Gemini Key, 1: Permissions, 2: Background Access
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
      final effectiveDur = dur > 0 ? dur : (_activeCue.durationMs(_lang));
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

  void _enterWizardFromFilm({required bool skipped}) {
    if (widget.replayIntroOnly) {
      widget.bridge.stopAllOnboardingAudio();
      widget.onCompleted(false);
      return;
    }
    setState(() {
      _inFilm = false;
      _step = _firstStep;
    });
    // Wait slightly so intro_yes.m4a chime finishes cleanly when not skipped
    Future<void>.delayed(Duration(milliseconds: skipped ? 220 : 1200), () {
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
        backgroundColor: OnbColors.bg,
        resizeToAvoidBottomInset: true,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Persistent Cosmic Orb Backdrop across Intro Film & Wizard Steps
            VoiceOrbBackdrop(
              stage: _stage,
              speaking: _orbSpeaking,
              bright: !_inFilm,
              orbVisibility: _inFilm ? 0.0 : 1.0,
              centerYFactor: _inFilm ? 0.40 : 0.23,
            ),

            // Crossfade between Intro Film & 3-Step Setup Wizard
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 1100),
              reverseDuration: const Duration(milliseconds: 650),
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
                      onFinished: () => _enterWizardFromFilm(skipped: false),
                      onSkipped: () => _enterWizardFromFilm(skipped: true),
                    )
                  : _buildWizardScaffold(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWizardScaffold(BuildContext context) {
    final media = MediaQuery.of(context);
    final totalSteps = widget.initialHasKey ? 2 : 3;
    final displayStep = widget.initialHasKey ? _step : (_step + 1);

    return KeyedSubtree(
      key: const ValueKey('setup_wizard'),
      child: SafeArea(
        child: Column(
          children: [
            // Top bar: Back (if step > first) + Stepper Dots + Language + Mute
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
              child: Row(
                children: [
                  if (_step > _firstStep)
                    IconButton(
                      onPressed: () => _goToStep(_step - 1),
                      icon: const Icon(Icons.arrow_back_ios_new_rounded, color: OnbColors.soft, size: 19),
                    )
                  else
                    const SizedBox(width: 12),
                  const Spacer(),
                  _StepperIndicator(
                    currentStep: displayStep,
                    totalSteps: totalSteps,
                  ),
                  const Spacer(),
                  _CompactLangSwitch(lang: _lang, onChanged: _changeLang),
                  const SizedBox(width: 6),
                  IconButton(
                    onPressed: _toggleMute,
                    icon: Icon(
                      _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                      color: _muted ? OnbColors.muted : OnbColors.soft,
                      size: 21,
                    ),
                  ),
                ],
              ),
            ),

            // Upper Orb Zone + Word-by-Word HUD Voice Caption
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 6, 22, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    OnbStrings.stepTag(displayStep, totalSteps, _lang),
                    style: OnbType.label.copyWith(
                      fontSize: 11.5,
                      letterSpacing: 1.6,
                      color: OnbColors.ice.withOpacity(0.85),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ConstrainedBox(
                    constraints: BoxConstraints(minHeight: media.size.height * 0.13),
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 280),
                        child: HudAnimatedText(
                          key: ValueKey('cue_${_activeCue.id}_${_lang}_$_cueNonce'),
                          text: _activeCue.text(_lang),
                          durationMs: _activeCueDurMs,
                          style: OnbType.hudStatement,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Scrollable Wizard Step Body
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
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
  const _StepperIndicator({required this.currentStep, required this.totalSteps});

  final int currentStep;
  final int totalSteps;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= totalSteps; i++) ...[
          if (i > 1)
            AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              width: 24,
              height: 2,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(2),
                color: i <= currentStep ? OnbColors.ice : OnbColors.border,
              ),
            ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 260),
            width: i == currentStep ? 12 : 9,
            height: i == currentStep ? 12 : 9,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i == currentStep
                  ? OnbColors.ice
                  : (i < currentStep ? OnbColors.primary : OnbColors.subtleFill),
              border: Border.all(
                color: i <= currentStep ? OnbColors.ice : OnbColors.border,
                width: 1.2,
              ),
              boxShadow: i == currentStep
                  ? [BoxShadow(color: OnbColors.ice.withOpacity(0.65), blurRadius: 8)]
                  : null,
            ),
          ),
        ],
      ],
    );
  }
}

class _CompactLangSwitch extends StatelessWidget {
  const _CompactLangSwitch({required this.lang, required this.onChanged});
  final String lang;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final isEn = lang == 'en';
    return GestureDetector(
      onTap: () => onChanged(isEn ? 'hi' : 'en'),
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: OnbColors.subtleFill,
          border: Border.all(color: OnbColors.border),
        ),
        child: Text(
          isEn ? 'EN' : 'HI',
          style: OnbType.label.copyWith(fontSize: 12, color: OnbColors.ice, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// Floating cosmic HUD greeting overlay displayed on HomeScreen upon first onboarding completion.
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

    final cue = OnbCues.homeHello;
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
    final cue = OnbCues.homeHello;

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
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xEB081020), Color(0xEB101B36)],
                ),
                border: Border.all(color: OnbColors.ice.withOpacity(0.45), width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: OnbColors.primary.withOpacity(0.28),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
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
                          color: OnbColors.ice,
                          boxShadow: [
                            BoxShadow(color: OnbColors.ice.withOpacity(0.8), blurRadius: 8),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        OnbStrings.brandTitle,
                        style: OnbType.label.copyWith(
                          color: OnbColors.ice,
                          letterSpacing: 2.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      const Icon(Icons.close_rounded, color: OnbColors.muted, size: 17),
                    ],
                  ),
                  const SizedBox(height: 8),
                  HudAnimatedText(
                    text: cue.text(widget.lang),
                    durationMs: cue.durationMs(widget.lang),
                    style: OnbType.hudStatement.copyWith(fontSize: 19),
                    textAlign: TextAlign.center,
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
