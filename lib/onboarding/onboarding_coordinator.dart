import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../bridge/siya_bridge.dart';
import 'hud_animated_text.dart';
import 'intro_film_overlay.dart';
import 'onboarding_theme.dart';
import 'setup_wizard_steps.dart';
import 'voice_orb_backdrop.dart';

class _QueuedCue {
  _QueuedCue(this.spec, this.completer);

  final OnbCueSpec spec;
  final Completer<bool> completer;
}

/// Top-level onboarding orchestrator managing:
///   0) Holographic Intro Film (`intro_film_*.m4a` synced via `MediaPlayer.currentPositionMs`)
///   1) Step 1 - Gemini API Key (auto-detect/save, NO Skip, NO Paste)
///   2) Step 2 - Permissions (`perm_say` -> `perm_trust` -> `perm_done`)
///   3) Step 3 - Background & Device Access (`access_say` -> `access_trust` -> `access_done`)
///
/// Uses a strict serial FIFO audio queue so active voice clips NEVER cut off mid-sentence
/// and screen transitions strictly await full audio completion.
class OnboardingCoordinator extends StatefulWidget {
  const OnboardingCoordinator({
    super.key,
    required this.bridge,
    this.startAtFilm = true,
    this.replayIntroOnly = false,
    this.initialLang = 'hi',
    this.initialHasKey = false,
    this.initialApiKey = '',
    required this.onCompleted,
  });

  final SiyaBridge bridge;
  final bool startAtFilm;
  final bool replayIntroOnly;
  final String initialLang;
  final bool initialHasKey;
  final String initialApiKey;
  final void Function(bool completedWizard) onCompleted;

  @override
  State<OnboardingCoordinator> createState() => _OnboardingCoordinatorState();
}

class _OnboardingCoordinatorState extends State<OnboardingCoordinator>
    with SingleTickerProviderStateMixin {
  late bool _inFilm;
  late String _lang;
  late String _savedApiKey;
  int _wizardStep = 0; // 0: Key, 1: Permissions, 2: Access
  bool _muted = false;
  bool _exitingWizard = false;
  bool _alreadyStoppedForExit = false;

  // Serial FIFO queue + hardware MediaPlayer lockstep sync state
  final Stopwatch _watch = Stopwatch();
  late final Ticker _hudTicker;
  StreamSubscription<Map<String, dynamic>>? _audioSub;

  final List<_QueuedCue> _cueQueue = <_QueuedCue>[];
  Completer<bool>? _activeCompleter;
  Timer? _activeSafetyTimer;
  Timer? _introSettleTimer;

  OnbCueSpec _activeCue = OnbCues.keySay;
  String? _waitingCueId;
  bool _cueStarted = false;
  bool _cueSpeaking = false;
  int _cuePosMs = 0;
  int _cueDurMs = OnbCues.keySay.hiDurationMs;
  int _cueAnchorWatchMs = 0;
  int _cueIssueWatchMs = 0;

  @override
  void initState() {
    super.initState();
    _inFilm = widget.startAtFilm;
    _lang = widget.initialLang == 'en' ? 'en' : 'hi';
    _savedApiKey = widget.initialApiKey;
    _watch.start();

    _audioSub = widget.bridge.onboardingAudioEvents.stream.listen(
      _onAudioEvent,
    );

    _hudTicker = createTicker((Duration _) {
      if (!mounted || _inFilm || !_cueSpeaking) return;
      final now = _watch.elapsedMilliseconds;
      if (_cueStarted) {
        final delta = (now - _cueAnchorWatchMs).clamp(0, 85);
        if (delta > 0) {
          setState(() {
            _cuePosMs =
                _cuePosMs + delta > _cueDurMs ? _cueDurMs : _cuePosMs + delta;
            _cueAnchorWatchMs = now;
          });
        }
      } else {
        final waitMs = now - _cueIssueWatchMs;
        if (waitMs > 1200) {
          final fp = (waitMs - 1200).clamp(0, _cueDurMs);
          setState(() => _cuePosMs = fp);
        }
      }
    })
      ..start();

    if (!_inFilm) {
      Future<void>.microtask(() {
        if (mounted) _playCue(OnbCues.keySay);
      });
    }
  }

  void _onAudioEvent(Map<String, dynamic> ev) {
    if (!mounted) return;
    final event = ev['event'] as String?;
    final cid = ev['cueId'] as String?;
    if (cid == null || cid != _waitingCueId) return;

    switch (event) {
      case 'cue_start':
        final dur = (ev['durationMs'] as num?)?.toInt();
        setState(() {
          _cueStarted = true;
          _cueSpeaking = true;
          _cuePosMs = 0;
          if (dur != null && dur > 0) _cueDurMs = dur;
          _cueAnchorWatchMs = _watch.elapsedMilliseconds;
        });
        break;
      case 'cue_pos':
        final p = (ev['positionMs'] as num?)?.toInt() ?? _cuePosMs;
        final dur = (ev['durationMs'] as num?)?.toInt();
        setState(() {
          _cueStarted = true;
          _cueSpeaking = true;
          _cuePosMs = p;
          if (dur != null && dur > 0) _cueDurMs = dur;
          _cueAnchorWatchMs = _watch.elapsedMilliseconds;
        });
        break;
      case 'cue_done':
        _completeActiveCue(ev['completed'] == true);
        break;
      case 'cue_error':
        _completeActiveCue(false);
        break;
    }
  }

  void _completeActiveCue(bool completed) {
    _activeSafetyTimer?.cancel();
    _activeSafetyTimer = null;

    if (mounted) {
      setState(() {
        _cueSpeaking = false;
        _waitingCueId = null;
        if (completed) _cuePosMs = _cueDurMs;
      });
    } else {
      _cueSpeaking = false;
      _waitingCueId = null;
    }

    final c = _activeCompleter;
    _activeCompleter = null;
    if (c != null && !c.isCompleted) {
      c.complete(completed);
    }

    _pumpQueue();
  }

  void _pumpQueue() {
    if (!mounted || _exitingWizard) {
      _flushPendingQueue();
      return;
    }
    if (_cueSpeaking || _activeCompleter != null || _cueQueue.isEmpty) {
      return;
    }

    final next = _cueQueue.removeAt(0);
    _startCueNow(next.spec, next.completer);
  }

  void _flushPendingQueue() {
    for (final q in _cueQueue) {
      if (!q.completer.isCompleted) q.completer.complete(false);
    }
    _cueQueue.clear();
  }

  void _startCueNow(OnbCueSpec cue, Completer<bool> completer) {
    _activeSafetyTimer?.cancel();
    _activeCompleter = completer;

    final dur = cue.durationFor(_lang);
    setState(() {
      _activeCue = cue;
      _waitingCueId = cue.id;
      _cueStarted = false;
      _cueSpeaking = true;
      _cuePosMs = 0;
      _cueDurMs = dur;
      _cueAnchorWatchMs = _watch.elapsedMilliseconds;
      _cueIssueWatchMs = _watch.elapsedMilliseconds;
    });

    widget.bridge.playOnboardingCue(cue.id, _lang);

    _activeSafetyTimer = Timer(Duration(milliseconds: dur + 4200), () {
      if (identical(_activeCompleter, completer) && !completer.isCompleted) {
        _completeActiveCue(false);
      }
    });
  }

  OnbStage get _stage {
    if (_inFilm) return OnbStage.film;
    return switch (_wizardStep) {
      0 => OnbStage.key,
      1 => OnbStage.permissions,
      _ => OnbStage.access,
    };
  }

  void _setLang(String newLang) {
    final norm = newLang == 'en' ? 'en' : 'hi';
    if (norm == _lang) return;
    setState(() => _lang = norm);
    widget.bridge.setOnboardingLang(norm);
    widget.bridge.saveSettings(<String, dynamic>{'lang': norm});
    if (!_inFilm) {
      // Explicit language switch resets queue cleanly and replays active voice in new lang
      _flushPendingQueue();
      _activeSafetyTimer?.cancel();
      final c = _activeCompleter;
      _activeCompleter = null;
      _cueSpeaking = false;
      _waitingCueId = null;
      if (c != null && !c.isCompleted) c.complete(false);
      if (_wizardStep == 0) {
        _playCue(_activeCue);
      }
    }
  }

  void _toggleMute() {
    final next = !_muted;
    setState(() => _muted = next);
    widget.bridge.setIntroMuted(next);
    widget.bridge.setOnboardingCueMuted(next);
  }

  void _playCue(OnbCueSpec cue, {bool clearPending = false}) {
    unawaited(playCueAndWait(cue, clearPending: clearPending));
  }

  /// Queues [cue] strictly in serial FIFO order behind any active clip so no audio
  /// cuts off mid-sentence, and resolves only when `MediaPlayer.OnCompletionListener` completes.
  Future<bool> playCueAndWait(
    OnbCueSpec cue, {
    bool clearPending = false,
  }) {
    if (!mounted || _exitingWizard) return Future<bool>.value(false);

    // Avoid duplicate consecutive queuing of the exact same cue
    if (_cueSpeaking && _waitingCueId == cue.id && _activeCompleter != null) {
      return _activeCompleter!.future;
    }
    for (final item in _cueQueue) {
      if (item.spec.id == cue.id) {
        return item.completer.future;
      }
    }

    if (clearPending) {
      _flushPendingQueue();
    }

    final completer = Completer<bool>();
    if (!_cueSpeaking && _activeCompleter == null) {
      _startCueNow(cue, completer);
    } else {
      _cueQueue.add(_QueuedCue(cue, completer));
    }
    return completer.future;
  }

  /// Waits until all currently playing and queued audio cues finish speaking cleanly.
  Future<void> waitForAudioQueue() async {
    while (mounted && !_exitingWizard) {
      if (_cueQueue.isNotEmpty) {
        final last = _cueQueue.last;
        await last.completer.future.catchError((_) => false);
      } else if (_activeCompleter != null) {
        await _activeCompleter!.future.catchError((_) => false);
      } else {
        break;
      }
    }
  }

  void _onFilmBeginSetup() {
    if (widget.replayIntroOnly) {
      _alreadyStoppedForExit = true;
      widget.onCompleted(false);
      return;
    }

    setState(() {
      _inFilm = false;
      _wizardStep = 0;
      _activeCue = OnbCues.keySay;
      _cueStarted = false;
      _cueSpeaking = false;
      _cuePosMs = 0;
      _cueDurMs = OnbCues.keySay.durationFor(_lang);
    });

    _introSettleTimer?.cancel();
    _introSettleTimer = Timer(const Duration(milliseconds: 650), () {
      if (mounted && !_inFilm && _wizardStep == 0 && !_exitingWizard) {
        _playCue(OnbCues.keySay);
      }
    });
  }

  Future<void> _saveKey(String key) async {
    _savedApiKey = key;
    await widget.bridge.saveSettings(<String, dynamic>{
      'api_key': key,
    });
  }

  void _advanceStep() {
    if (!mounted || _exitingWizard) return;
    setState(() {
      if (_wizardStep < 2) {
        _wizardStep += 1;
      }
    });
  }

  Future<void> _finishWizard() async {
    if (_exitingWizard || !mounted) return;
    setState(() => _exitingWizard = true);

    _activeSafetyTimer?.cancel();
    _flushPendingQueue();
    final c = _activeCompleter;
    _activeCompleter = null;
    if (c != null && !c.isCompleted) c.complete(false);

    _alreadyStoppedForExit = true;
    await widget.bridge.stopAllOnboardingAudio();

    await Future<void>.delayed(const Duration(milliseconds: 240));
    if (!mounted) return;
    widget.onCompleted(true);
  }

  @override
  void dispose() {
    _introSettleTimer?.cancel();
    _activeSafetyTimer?.cancel();
    _audioSub?.cancel();
    _hudTicker.dispose();
    _watch.stop();
    _flushPendingQueue();
    final c = _activeCompleter;
    if (c != null && !c.isCompleted) c.complete(false);
    if (!_alreadyStoppedForExit) {
      widget.bridge.stopAllOnboardingAudio();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = OnbPalettes.forStage(_stage);
    final media = MediaQuery.of(context);
    final topPad = media.padding.top;
    final botPad = media.padding.bottom;
    final viewInsetBot = media.viewInsets.bottom;
    final effectiveBotPad =
        viewInsetBot > botPad ? viewInsetBot + 8.0 : botPad + 14.0;
    final keyboardOpen = viewInsetBot > 60.0;

    final hudCaption = Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 62),
        child: Center(
          child: HudAnimatedText(
            key: ValueKey<String>('${_activeCue.id}_$_lang'),
            text: _activeCue.textFor(_lang),
            positionMs: _cuePosMs,
            durationMs: _cueDurMs,
            style: OnbType.hudStatement,
            accentColor: palette.accentSoft,
            deepAccentColor: palette.accent,
          ),
        ),
      ),
    );

    return PopScope(
      canPop: widget.replayIntroOnly,
      child: Material(
        color: palette.bgTop,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            // 1. High-Craft Grain-Free Holographic Cosmic Backdrop
            VoiceOrbBackdrop(
              stage: _stage,
              speaking: _cueSpeaking,
              amp: _cueSpeaking ? 0.58 : 0.0,
              orbDim: _inFilm ? 0.0 : 0.56,
              centerYFactor: 0.44,
            ),

            // 2. Active Stage
            if (_inFilm)
              IntroFilmOverlay(
                bridge: widget.bridge,
                lang: _lang,
                muted: _muted,
                onLangChanged: _setLang,
                onToggleMute: _toggleMute,
                onBeginSetup: _onFilmBeginSetup,
              )
            else
              AnimatedOpacity(
                opacity: _exitingWizard ? 0.0 : 1.0,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: Padding(
                  padding: EdgeInsets.only(
                    top: topPad + 10,
                    bottom: effectiveBotPad,
                    left: 18,
                    right: 18,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      // Clean Pinned Top Bar (Zero Skip buttons!)
                      Row(
                        children: <Widget>[
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 16,
                            color: palette.accentSoft,
                          ),
                          const SizedBox(width: 7),
                          Text(
                            OnbStrings.compactBrand,
                            style: TextStyle(
                              fontFamily: OnbType.displayFamily,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 4.5,
                              color: palette.accentSoft,
                              shadows: OnbType.openTextShadows,
                            ),
                          ),
                          const Spacer(),
                          GlassLangPill(
                            lang: _lang,
                            onChanged: _setLang,
                            accentColor: palette.accentSoft,
                          ),
                          const SizedBox(width: 10),
                          GlassMuteIconButton(
                            muted: _muted,
                            onTap: _toggleMute,
                            accentColor: palette.accentSoft,
                          ),
                        ],
                      ),

                      const SizedBox(height: 10),

                      // Unified Scrollable Body (Spoken HUD Caption + Cards + Pinned Action Dock)
                      Expanded(
                        child: SetupWizardSteps(
                          bridge: widget.bridge,
                          step: _wizardStep,
                          lang: _lang,
                          initialApiKey: _savedApiKey,
                          hudCaption: hudCaption,
                          isAudioPlaying: _cueSpeaking || _cueQueue.isNotEmpty,
                          onKeySaved: _saveKey,
                          onPlayCue: _playCue,
                          onPlayCueAndWait: playCueAndWait,
                          onWaitForAudio: waitForAudioQueue,
                          onNext: _advanceStep,
                          onFinish: _finishWizard,
                        ),
                      ),

                      if (!keyboardOpen) ...<Widget>[
                        const SizedBox(height: 8),
                        Center(
                          child: OrbStepperBar(
                            currentIndex: _wizardStep + 1,
                            accentColor: palette.accentSoft,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Velvet Rose-Gold Open-Space Greeting Overlay on HomeScreen (no text box).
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
  final Stopwatch _watch = Stopwatch();
  late final Ticker _ticker;
  StreamSubscription<Map<String, dynamic>>? _sub;
  Timer? _autoHoldTimer;

  bool _visible = true;
  bool _dismissed = false;
  bool _cueStarted = false;
  int _posMs = 0;
  int _durMs = OnbCues.homeHello.hiDurationMs;
  int _anchorMs = 0;

  @override
  void initState() {
    super.initState();
    const cue = OnbCues.homeHello;
    _durMs = cue.durationFor(widget.lang);
    _watch.start();

    _sub = widget.bridge.onboardingAudioEvents.stream.listen((ev) {
      if (!mounted) return;
      if (ev['cueId'] != cue.id) return;
      final event = ev['event'] as String?;
      if (event == 'cue_start') {
        setState(() {
          _cueStarted = true;
          _posMs = 0;
          _durMs = (ev['durationMs'] as num?)?.toInt() ?? _durMs;
          _anchorMs = _watch.elapsedMilliseconds;
        });
      } else if (event == 'cue_pos') {
        setState(() {
          _cueStarted = true;
          _posMs = (ev['positionMs'] as num?)?.toInt() ?? _posMs;
          _durMs = (ev['durationMs'] as num?)?.toInt() ?? _durMs;
          _anchorMs = _watch.elapsedMilliseconds;
        });
      } else if (event == 'cue_done' || event == 'cue_error') {
        setState(() => _posMs = _durMs);
        _scheduleDismiss();
      }
    });

    _ticker = createTicker((Duration _) {
      if (!mounted || !_cueStarted) return;
      final now = _watch.elapsedMilliseconds;
      final delta = (now - _anchorMs).clamp(0, 85);
      if (delta > 0 && _posMs < _durMs) {
        setState(() {
          _posMs = _posMs + delta > _durMs ? _durMs : _posMs + delta;
          _anchorMs = now;
        });
      }
    })
      ..start();

    widget.bridge.playOnboardingCue(cue.id, widget.lang);
    _autoHoldTimer = Timer(Duration(milliseconds: _durMs + 3400), _dismiss);
  }

  void _scheduleDismiss() {
    _autoHoldTimer?.cancel();
    _autoHoldTimer = Timer(const Duration(milliseconds: 1400), _dismiss);
  }

  void _dismiss() {
    if (_dismissed || !mounted) return;
    _dismissed = true;
    setState(() => _visible = false);
    Timer(const Duration(milliseconds: 340), () {
      if (mounted) widget.onDismissed();
    });
  }

  @override
  void dispose() {
    _autoHoldTimer?.cancel();
    _sub?.cancel();
    _ticker.dispose();
    _watch.stop();
    widget.bridge.stopOnboardingCue();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const palette = OnbPalettes.home;
    const cue = OnbCues.homeHello;

    return IgnorePointer(
      ignoring: !_visible,
      child: AnimatedOpacity(
        opacity: _visible ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _dismiss,
          child: Align(
            alignment: Alignment.topCenter,
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(
                22,
                MediaQuery.of(context).padding.top + 14,
                22,
                34,
              ),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    palette.bgTop.withOpacity(0.92),
                    palette.bgBottom.withOpacity(0.68),
                    Colors.transparent,
                  ],
                  stops: const <double>[0.0, 0.58, 1.0],
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 16,
                        color: palette.accentSoft,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        OnbStrings.compactBrand,
                        style: TextStyle(
                          fontFamily: OnbType.displayFamily,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 4.0,
                          color: palette.accentSoft,
                          shadows: OnbType.openTextShadows,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 19,
                          color: OnbColors.soft,
                        ),
                        onPressed: _dismiss,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  HudAnimatedText(
                    key: ValueKey<String>('home_hello_${widget.lang}'),
                    text: cue.textFor(widget.lang),
                    positionMs: _posMs,
                    durationMs: _durMs,
                    style: OnbType.hudStatement.copyWith(fontSize: 23),
                    accentColor: palette.accentSoft,
                    deepAccentColor: palette.accent,
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: 110,
                    height: 1.4,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: LinearGradient(
                        colors: <Color>[
                          Colors.transparent,
                          palette.accentSoft.withOpacity(0.85),
                          Colors.transparent,
                        ],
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
