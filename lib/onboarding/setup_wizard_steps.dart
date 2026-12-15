import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../bridge/siya_bridge.dart';
import 'onboarding_theme.dart';

typedef CuePlayerFn = void Function(OnbCueSpec cue, {bool clearPending});
typedef CueAwaitFn = Future<bool> Function(OnbCueSpec cue, {bool clearPending});

/// Multi-step holographic frosted Glassmorphism setup wizard
/// with unified scrollable HUD caption + compact permission lists + pinned CTAs.
class SetupWizardSteps extends StatelessWidget {
  const SetupWizardSteps({
    super.key,
    required this.bridge,
    required this.step,
    required this.lang,
    required this.initialApiKey,
    required this.hudCaption,
    required this.isAudioPlaying,
    required this.onKeySaved,
    required this.onPlayCue,
    required this.onPlayCueAndWait,
    required this.onWaitForAudio,
    required this.onNext,
    required this.onFinish,
  });

  final SiyaBridge bridge;
  final int step;
  final String lang;
  final String initialApiKey;
  final Widget hudCaption;
  final bool isAudioPlaying;
  final Future<void> Function(String key) onKeySaved;
  final CuePlayerFn onPlayCue;
  final CueAwaitFn onPlayCueAndWait;
  final Future<void> Function() onWaitForAudio;
  final VoidCallback onNext;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 360),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: switch (step) {
        0 => _GeminiKeyStep(
            key: const ValueKey<String>('wiz_key'),
            bridge: bridge,
            lang: lang,
            initialApiKey: initialApiKey,
            hudCaption: hudCaption,
            isAudioPlaying: isAudioPlaying,
            onKeySaved: onKeySaved,
            onPlayCue: onPlayCue,
            onPlayCueAndWait: onPlayCueAndWait,
            onWaitForAudio: onWaitForAudio,
            onNext: onNext,
          ),
        1 => _PermissionsStep(
            key: const ValueKey<String>('wiz_perm'),
            bridge: bridge,
            lang: lang,
            hudCaption: hudCaption,
            isAudioPlaying: isAudioPlaying,
            onPlayCue: onPlayCue,
            onPlayCueAndWait: onPlayCueAndWait,
            onNext: onNext,
          ),
        _ => _AccessStep(
            key: const ValueKey<String>('wiz_access'),
            bridge: bridge,
            lang: lang,
            hudCaption: hudCaption,
            isAudioPlaying: isAudioPlaying,
            onPlayCue: onPlayCue,
            onPlayCueAndWait: onPlayCueAndWait,
            onFinish: onFinish,
          ),
      },
    );
  }
}

enum _KeyCheckOutcome { ok, rejected, networkError }

// =============================================================================
// STEP 1: Gemini Brain Setup
// - NO Skip button, NO Paste button
// - Entering key verifies & saves + plays key_ok WITHOUT auto-skipping!
// - Scrolls smoothly with keyboard & HUD caption.
// =============================================================================
class _GeminiKeyStep extends StatefulWidget {
  const _GeminiKeyStep({
    super.key,
    required this.bridge,
    required this.lang,
    required this.initialApiKey,
    required this.hudCaption,
    required this.isAudioPlaying,
    required this.onKeySaved,
    required this.onPlayCue,
    required this.onPlayCueAndWait,
    required this.onWaitForAudio,
    required this.onNext,
  });

  final SiyaBridge bridge;
  final String lang;
  final String initialApiKey;
  final Widget hudCaption;
  final bool isAudioPlaying;
  final Future<void> Function(String key) onKeySaved;
  final CuePlayerFn onPlayCue;
  final CueAwaitFn onPlayCueAndWait;
  final Future<void> Function() onWaitForAudio;
  final VoidCallback onNext;

  @override
  State<_GeminiKeyStep> createState() => _GeminiKeyStepState();
}

class _GeminiKeyStepState extends State<_GeminiKeyStep> {
  late final TextEditingController _ctrl;
  final FocusNode _focus = FocusNode();
  final ScrollController _scrollCtrl = ScrollController();

  Timer? _autoVerifyTimer;
  String? _lastAutoAttemptKey;
  String? _verifiedSavedKey;

  bool _obscure = true;
  bool _verifying = false;
  bool _advancing = false;
  bool _allowForceSave = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    final initKey = widget.initialApiKey.trim();
    _ctrl = TextEditingController(text: initKey);
    if (_looksLikeGeminiKey(initKey)) {
      _verifiedSavedKey = initKey;
    }
    _focus.addListener(() {
      if (mounted) {
        setState(() {});
        if (_focus.hasFocus) {
          Future<void>.delayed(const Duration(milliseconds: 280), () {
            if (mounted && _scrollCtrl.hasClients) {
              _scrollCtrl.animateTo(
                _scrollCtrl.position.maxScrollExtent,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
              );
            }
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _autoVerifyTimer?.cancel();
    _ctrl.dispose();
    _focus.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  bool _looksLikeGeminiKey(String raw) {
    final k = raw.trim();
    return k.startsWith('AIza') && k.length >= 20;
  }

  bool _looksFullGeminiKey(String raw) {
    final k = raw.trim();
    return k.startsWith('AIza') && k.length >= 35;
  }

  void _onKeyChanged(String val) {
    _autoVerifyTimer?.cancel();
    final trimmed = val.trim();
    setState(() {
      _errorMsg = null;
      _allowForceSave = false;
      if (_verifiedSavedKey != trimmed) {
        _verifiedSavedKey = null;
      }
    });

    // Verify & save + speak key_ok immediately when a full key is entered — NEVER auto-advance!
    if (_looksFullGeminiKey(trimmed) &&
        trimmed != _lastAutoAttemptKey &&
        !_verifying &&
        !_advancing) {
      _autoVerifyTimer = Timer(const Duration(milliseconds: 380), () {
        if (mounted && !_verifying && !_advancing && _ctrl.text.trim() == trimmed) {
          _verifyAndSaveOnly(trimmed);
        }
      });
    }
  }

  Future<_KeyCheckOutcome> _verifyWithGemini(String key) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final uri = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models?key=${Uri.encodeQueryComponent(key)}',
      );
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 6));
      final res = await req.close().timeout(const Duration(seconds: 6));
      await res.drain<void>();
      if (res.statusCode == 200) return _KeyCheckOutcome.ok;
      if (res.statusCode == 400 ||
          res.statusCode == 401 ||
          res.statusCode == 403) {
        return _KeyCheckOutcome.rejected;
      }
      return _KeyCheckOutcome.ok;
    } catch (_) {
      return _KeyCheckOutcome.networkError;
    } finally {
      client.close(force: true);
    }
  }

  Future<bool> _verifyAndSaveOnly(String key, {bool forceOffline = false}) async {
    if (_verifying) return false;
    _lastAutoAttemptKey = key;

    if (!_looksLikeGeminiKey(key)) {
      setState(() {
        _verifiedSavedKey = null;
        _allowForceSave = false;
        _errorMsg = OnbStrings.keyInvalidFormat(widget.lang);
      });
      widget.onPlayCue(OnbCues.keyBad, clearPending: true);
      return false;
    }

    setState(() {
      _verifying = true;
      _errorMsg = null;
      _allowForceSave = false;
    });

    final outcome = forceOffline
        ? _KeyCheckOutcome.ok
        : await _verifyWithGemini(key);
    if (!mounted) return false;

    if (outcome == _KeyCheckOutcome.rejected) {
      setState(() {
        _verifying = false;
        _verifiedSavedKey = null;
        _allowForceSave = true;
        _errorMsg = OnbStrings.keyRejectedError(widget.lang);
      });
      widget.onPlayCue(OnbCues.keyBad, clearPending: true);
      return false;
    }

    await widget.onKeySaved(key);
    if (!mounted) return false;

    setState(() {
      _verifying = false;
      _verifiedSavedKey = key;
      _errorMsg = null;
    });

    // Speak key_ok right away, and STAY on Step 1 until user taps button!
    widget.onPlayCue(OnbCues.keyOk, clearPending: true);
    return true;
  }

  Future<void> _onContinueClicked({bool forceOffline = false}) async {
    if (_advancing || _verifying) return;
    _autoVerifyTimer?.cancel();
    FocusScope.of(context).unfocus();

    final key = _ctrl.text.trim();
    if (_verifiedSavedKey == key && key.isNotEmpty) {
      setState(() => _advancing = true);
      // Strictly wait if key_ok / any active voice is still playing, then advance cleanly.
      await widget.onWaitForAudio();
      if (!mounted) return;
      setState(() => _advancing = false);
      widget.onNext();
      return;
    }

    setState(() => _advancing = true);
    final ok = await _verifyAndSaveOnly(key, forceOffline: forceOffline);
    if (!mounted) return;
    if (!ok) {
      setState(() => _advancing = false);
      return;
    }
    await widget.onWaitForAudio();
    if (!mounted) return;
    setState(() => _advancing = false);
    widget.onNext();
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.lang;
    const palette = OnbPalettes.key;
    final currentKey = _ctrl.text.trim();
    final isSaved = _verifiedSavedKey == currentKey && currentKey.isNotEmpty;
    final busy = _verifying || _advancing;
    final ctaLabel = _advancing && widget.isAudioPlaying
        ? OnbStrings.audioWaitHint(l)
        : (isSaved ? OnbStrings.continueCta(l) : OnbStrings.saveAndNext(l));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: SingleChildScrollView(
            controller: _scrollCtrl,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                widget.hudCaption,
                FrostedGlassContainer(
                  accentColor: palette.accentSoft,
                  tintColor: palette.glassTint,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: OnbColors.gold.withOpacity(0.14),
                              border: Border.all(
                                color: OnbColors.gold.withOpacity(0.60),
                              ),
                            ),
                            child: const Icon(
                              Icons.auto_awesome_rounded,
                              size: 15,
                              color: OnbColors.gold,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              OnbStrings.keyTitle(l),
                              style: OnbType.cardTitle,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      _GoldenNumberRow(number: '1', text: OnbStrings.keyStep1(l)),
                      const SizedBox(height: 9),
                      _GoldenNumberRow(number: '2', text: OnbStrings.keyStep2(l)),
                      const SizedBox(height: 9),
                      _GoldenNumberRow(number: '3', text: OnbStrings.keyStep3(l)),
                      const SizedBox(height: 9),
                      _GoldenNumberRow(number: '4', text: OnbStrings.keyStep4(l)),

                      const SizedBox(height: 14),

                      GlassSecondaryPill(
                        label: OnbStrings.getFreeKey(l),
                        icon: Icons.open_in_new_rounded,
                        accentColor: palette.accentSoft,
                        compact: true,
                        onTap: () => widget.bridge.openUrl(
                          'https://aistudio.google.com/apikey',
                        ),
                      ),

                      const SizedBox(height: 14),

                      // Clean underlined Glass API Key input field (NO Paste button!)
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(14),
                            bottom: Radius.circular(6),
                          ),
                          color: Colors.white.withOpacity(0.06),
                          border: Border(
                            bottom: BorderSide(
                              color: _focus.hasFocus
                                  ? palette.accentSoft
                                  : palette.accent.withOpacity(0.55),
                              width: _focus.hasFocus ? 2.1 : 1.4,
                            ),
                          ),
                        ),
                        child: TextField(
                          controller: _ctrl,
                          focusNode: _focus,
                          enabled: !busy,
                          obscureText: _obscure,
                          autocorrect: false,
                          enableSuggestions: false,
                          scrollPadding: const EdgeInsets.only(bottom: 130),
                          style: const TextStyle(
                            fontSize: 14.5,
                            color: OnbColors.white,
                            letterSpacing: 0.4,
                          ),
                          onChanged: _onKeyChanged,
                          onSubmitted: (_) => _onContinueClicked(),
                          decoration: InputDecoration(
                            hintText: OnbStrings.keyHint(l),
                            hintStyle: const TextStyle(
                              fontSize: 14.5,
                              color: OnbColors.muted,
                            ),
                            prefixIcon: Icon(
                              Icons.lock_outline_rounded,
                              size: 19,
                              color: _focus.hasFocus
                                  ? palette.accentSoft
                                  : OnbColors.muted,
                            ),
                            suffixIcon: IconButton(
                              tooltip: _obscure ? 'Show' : 'Hide',
                              icon: Icon(
                                _obscure
                                    ? Icons.visibility_off_rounded
                                    : Icons.visibility_rounded,
                                size: 19,
                                color: OnbColors.muted,
                              ),
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                            ),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 14,
                            ),
                          ),
                        ),
                      ),

                      if (isSaved) ...<Widget>[
                        const SizedBox(height: 10),
                        Row(
                          children: <Widget>[
                            const Icon(
                              Icons.check_circle_rounded,
                              size: 16,
                              color: OnbColors.mint,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                OnbStrings.keySavedOk(l),
                                style: OnbType.label.copyWith(
                                  color: OnbColors.mint,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],

                      if (_errorMsg != null) ...<Widget>[
                        const SizedBox(height: 10),
                        Text(
                          _errorMsg!,
                          style: OnbType.label.copyWith(color: OnbColors.coral),
                        ),
                        if (_allowForceSave) ...<Widget>[
                          const SizedBox(height: 9),
                          GlassSecondaryPill(
                            label: OnbStrings.saveAnywayOffline(l),
                            icon: Icons.save_rounded,
                            accentColor: OnbColors.gold,
                            compact: true,
                            onTap: () => _onContinueClicked(forceOffline: true),
                          ),
                        ],
                      ],

                      const SizedBox(height: 12),

                      Text(
                        OnbStrings.keyPrivacy(l),
                        textAlign: TextAlign.center,
                        style: OnbType.label.copyWith(
                          fontSize: 11.8,
                          color: OnbColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        GlowingGlassButton(
          label: ctaLabel,
          palette: palette,
          busy: busy,
          enabled: currentKey.isNotEmpty,
          leadingArrow: !isSaved,
          trailingArrow: isSaved,
          onTap: currentKey.isEmpty ? null : () => _onContinueClicked(),
        ),
      ],
    );
  }
}

class _GoldenNumberRow extends StatelessWidget {
  const _GoldenNumberRow({
    required this.number,
    required this.text,
  });

  final String number;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 24,
          height: 24,
          margin: const EdgeInsets.only(top: 1),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: OnbColors.gold.withOpacity(0.12),
            border: Border.all(
              color: OnbColors.gold.withOpacity(0.78),
              width: 1.25,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            number,
            style: const TextStyle(
              fontFamily: OnbType.displayFamily,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: OnbColors.gold,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: OnbType.body.copyWith(
              fontSize: 13.4,
              color: OnbColors.white.withOpacity(0.92),
            ),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// STEP 2: Full Permission List + Scrollable HUD + Pinned Bottom Buttons
// =============================================================================
class _PermissionsStep extends StatefulWidget {
  const _PermissionsStep({
    super.key,
    required this.bridge,
    required this.lang,
    required this.hudCaption,
    required this.isAudioPlaying,
    required this.onPlayCue,
    required this.onPlayCueAndWait,
    required this.onNext,
  });

  final SiyaBridge bridge;
  final String lang;
  final Widget hudCaption;
  final bool isAudioPlaying;
  final CuePlayerFn onPlayCue;
  final CueAwaitFn onPlayCueAndWait;
  final VoidCallback onNext;

  @override
  State<_PermissionsStep> createState() => _PermissionsStepState();
}

class _PermissionsStepState extends State<_PermissionsStep>
    with WidgetsBindingObserver {
  Map<String, dynamic> _status = const <String, dynamic>{};
  bool _requesting = false;
  bool _advancing = false;
  bool _waitingWarn = false;
  bool _highlightMic = false;
  String? _pendingGroup;
  String? _warnText;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    _runChainedVoice();
  }

  @override
  void didUpdateWidget(covariant _PermissionsStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lang != widget.lang) {
      _runChainedVoice();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _onReturnedFromDialog();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _onReturnedFromDialog() async {
    final g = _pendingGroup;
    _pendingGroup = null;
    await _refresh();
    if (!mounted || _advancing) return;
    if ((g == 'mic' || g == 'all') && _status['mic_perm'] != true) {
      setState(() {
        _highlightMic = true;
        _warnText = OnbStrings.permNeedMic(widget.lang);
      });
      widget.onPlayCue(OnbCues.permMicNo);
    } else if (_status['mic_perm'] == true && _highlightMic) {
      setState(() {
        _highlightMic = false;
        _warnText = null;
      });
    }
  }

  Future<void> _runChainedVoice() async {
    final completedSay = await widget.onPlayCueAndWait(OnbCues.permSay);
    if (!mounted || !completedSay || _advancing) return;
    await widget.onPlayCueAndWait(OnbCues.permTrust);
  }

  Future<void> _refresh() async {
    final s = await widget.bridge.getStatus();
    if (!mounted) return;
    setState(() => _status = s);
  }

  Future<void> _requestGroup(String group) async {
    if (_requesting) return;
    setState(() {
      _requesting = true;
      _pendingGroup = group;
      _warnText = null;
    });
    await widget.bridge.requestPermissionGroup(group);
    await _refresh();
    if (!mounted) return;
    final micNow = _status['mic_perm'] == true;
    setState(() {
      _requesting = false;
      if (micNow) _highlightMic = false;
    });
  }

  Future<void> _handleNext() async {
    if (_advancing || _waitingWarn) return;
    await _refresh();
    if (!mounted) return;

    final micOk = _status['mic_perm'] == true;
    if (!micOk) {
      setState(() {
        _waitingWarn = true;
        _highlightMic = true;
        _warnText = OnbStrings.permNeedMic(widget.lang);
      });
      await widget.onPlayCueAndWait(OnbCues.permMicNo, clearPending: true);
      if (!mounted) return;
      setState(() => _waitingWarn = false);
      await _requestGroup('mic');
      return;
    }

    setState(() {
      _advancing = true;
      _highlightMic = false;
      _warnText = null;
    });

    await widget.onPlayCueAndWait(OnbCues.permDone, clearPending: true);
    if (!mounted) return;
    setState(() => _advancing = false);
    widget.onNext();
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.lang;
    const palette = OnbPalettes.permissions;

    final micOk = _status['mic_perm'] == true;
    final phoneOk = _status['call_phone_perm'] == true &&
        _status['phone_perm'] == true &&
        _status['answer_calls_perm'] == true;
    final contactsOk = _status['contacts_perm'] == true;
    final smsOk =
        _status['sms_perm'] == true && _status['send_sms_perm'] == true;
    final cameraOk = _status['camera_perm'] == true;
    final notifOk = _status['notifications'] == true;
    final mediaOk = _status['storage_media_perm'] == true;
    final locOk = _status['location_perm'] == true;
    final btOk = _status['bluetooth_perm'] == true;

    final anyMissing = !micOk ||
        !phoneOk ||
        !contactsOk ||
        !smsOk ||
        !cameraOk ||
        !notifOk ||
        !mediaOk ||
        !locOk ||
        !btOk;

    final ctaLabel = (_advancing || _waitingWarn) && widget.isAudioPlaying
        ? OnbStrings.audioWaitHint(l)
        : OnbStrings.continueCta(l);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Unified scroll: spoken caption + compact header + ALL permission cards
        Expanded(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                widget.hudCaption,
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(OnbStrings.permTitle(l), style: OnbType.cardTitle),
                      const SizedBox(height: 2),
                      Text(
                        OnbStrings.permSub(l),
                        style: OnbType.label.copyWith(color: OnbColors.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                _CompactPermissionTile(
                  icon: Icons.mic_rounded,
                  title: OnbStrings.permMicTitle(l),
                  desc: OnbStrings.permMicDesc(l),
                  granted: micOk,
                  highlighted: _highlightMic && !micOk,
                  accentColor: palette.accentSoft,
                  tintColor: palette.glassTint,
                  badgeText: OnbStrings.requiredTag(l),
                  actionText:
                      micOk ? OnbStrings.allowedTag(l) : OnbStrings.tapToAllow(l),
                  onTap: () => _requestGroup('mic'),
                ),
                const SizedBox(height: 8),

                _CompactPermissionTile(
                  icon: Icons.call_rounded,
                  title: OnbStrings.permPhoneTitle(l),
                  desc: OnbStrings.permPhoneDesc(l),
                  granted: phoneOk,
                  accentColor: palette.accentSoft,
                  tintColor: palette.glassTint,
                  actionText:
                      phoneOk ? OnbStrings.allowedTag(l) : OnbStrings.tapToAllow(l),
                  onTap: () => _requestGroup('phone'),
                ),
                const SizedBox(height: 8),

                _CompactPermissionTile(
                  icon: Icons.contacts_rounded,
                  title: OnbStrings.permContactsTitle(l),
                  desc: OnbStrings.permContactsDesc(l),
                  granted: contactsOk,
                  accentColor: palette.accentSoft,
                  tintColor: palette.glassTint,
                  actionText: contactsOk
                      ? OnbStrings.allowedTag(l)
                      : OnbStrings.tapToAllow(l),
                  onTap: () => _requestGroup('contacts'),
                ),
                const SizedBox(height: 8),

                _CompactPermissionTile(
                  icon: Icons.sms_rounded,
                  title: OnbStrings.permSmsTitle(l),
                  desc: OnbStrings.permSmsDesc(l),
                  granted: smsOk,
                  accentColor: palette.accentSoft,
                  tintColor: palette.glassTint,
                  actionText:
                      smsOk ? OnbStrings.allowedTag(l) : OnbStrings.tapToAllow(l),
                  onTap: () => _requestGroup('sms'),
                ),
                const SizedBox(height: 8),

                _CompactPermissionTile(
                  icon: Icons.camera_alt_rounded,
                  title: OnbStrings.permCameraTitle(l),
                  desc: OnbStrings.permCameraDesc(l),
                  granted: cameraOk,
                  accentColor: palette.accentSoft,
                  tintColor: palette.glassTint,
                  actionText: cameraOk
                      ? OnbStrings.allowedTag(l)
                      : OnbStrings.tapToAllow(l),
                  onTap: () => _requestGroup('camera'),
                ),
                const SizedBox(height: 8),

                _CompactPermissionTile(
                  icon: Icons.notifications_active_rounded,
                  title: OnbStrings.permNotifTitle(l),
                  desc: OnbStrings.permNotifDesc(l),
                  granted: notifOk,
                  accentColor: palette.accentSoft,
                  tintColor: palette.glassTint,
                  actionText: notifOk
                      ? OnbStrings.allowedTag(l)
                      : OnbStrings.tapToAllow(l),
                  onTap: () => _requestGroup('notifications'),
                ),
                const SizedBox(height: 8),

                _CompactPermissionTile(
                  icon: Icons.photo_library_rounded,
                  title: OnbStrings.permMediaTitle(l),
                  desc: OnbStrings.permMediaDesc(l),
                  granted: mediaOk,
                  accentColor: palette.accentSoft,
                  tintColor: palette.glassTint,
                  actionText: mediaOk
                      ? OnbStrings.allowedTag(l)
                      : OnbStrings.tapToAllow(l),
                  onTap: () => _requestGroup('media'),
                ),
                const SizedBox(height: 8),

                _CompactPermissionTile(
                  icon: Icons.location_on_rounded,
                  title: OnbStrings.permLocTitle(l),
                  desc: OnbStrings.permLocDesc(l),
                  granted: locOk,
                  accentColor: palette.accentSoft,
                  tintColor: palette.glassTint,
                  badgeText: OnbStrings.optionalTag(l),
                  badgeIsOptional: true,
                  actionText:
                      locOk ? OnbStrings.allowedTag(l) : OnbStrings.tapToAllow(l),
                  onTap: () => _requestGroup('location'),
                ),
                const SizedBox(height: 8),

                _CompactPermissionTile(
                  icon: Icons.bluetooth_audio_rounded,
                  title: OnbStrings.permBtTitle(l),
                  desc: OnbStrings.permBtDesc(l),
                  granted: btOk,
                  accentColor: palette.accentSoft,
                  tintColor: palette.glassTint,
                  badgeText: OnbStrings.optionalTag(l),
                  badgeIsOptional: true,
                  actionText:
                      btOk ? OnbStrings.allowedTag(l) : OnbStrings.tapToAllow(l),
                  onTap: () => _requestGroup('bluetooth'),
                ),

                if (_warnText != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    _warnText!,
                    textAlign: TextAlign.center,
                    style: OnbType.label.copyWith(color: OnbColors.coral),
                  ),
                ],
              ],
            ),
          ),
        ),

        // Pinned Action Bar always visible at bottom
        const SizedBox(height: 8),
        if (anyMissing) ...<Widget>[
          GlassSecondaryPill(
            label: OnbStrings.grantAllPerms(l),
            icon: Icons.verified_user_rounded,
            accentColor: palette.accentSoft,
            compact: true,
            onTap:
                _requesting || _advancing ? null : () => _requestGroup('all'),
          ),
          const SizedBox(height: 8),
        ],
        GlowingGlassButton(
          label: ctaLabel,
          palette: palette,
          busy: _advancing || _waitingWarn,
          trailingArrow: true,
          onTap: _handleNext,
        ),
      ],
    );
  }
}

// =============================================================================
// STEP 3: Background & System Access + Contextual Restricted Helper ONLY Below 3 Toggles
// =============================================================================
class _AccessStep extends StatefulWidget {
  const _AccessStep({
    super.key,
    required this.bridge,
    required this.lang,
    required this.hudCaption,
    required this.isAudioPlaying,
    required this.onPlayCue,
    required this.onPlayCueAndWait,
    required this.onFinish,
  });

  final SiyaBridge bridge;
  final String lang;
  final Widget hudCaption;
  final bool isAudioPlaying;
  final CuePlayerFn onPlayCue;
  final CueAwaitFn onPlayCueAndWait;
  final VoidCallback onFinish;

  @override
  State<_AccessStep> createState() => _AccessStepState();
}

class _AccessStepState extends State<_AccessStep> with WidgetsBindingObserver {
  final ScrollController _scrollCtrl = ScrollController();

  Map<String, dynamic> _status = const <String, dynamic>{};
  bool _finishing = false;
  bool _waitingWarn = false;
  bool _highlightBattery = false;
  bool _promptedBatteryOnce = false;
  String? _pendingRow;

  /// Only `'overlay'`, `'notif'`, or `'a11y'` — shown ONLY if user returned
  /// from Android Settings with that exact toggle still disabled!
  String? _restrictedRowKey;
  String? _warnText;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    _runChainedVoice();
  }

  @override
  void didUpdateWidget(covariant _AccessStep oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lang != widget.lang) {
      _runChainedVoice();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _onReturnedFromSettings();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _onReturnedFromSettings() async {
    final row = _pendingRow;
    _pendingRow = null;
    await _refresh();
    if (!mounted || _finishing) return;

    final batteryOk = _status['battery_ok'] == true;
    final hasBatterySettings = _status['has_battery_settings'] != false;
    final overlayOk = _status['overlay'] == true;
    final notifAccessOk = _status['notif_listener'] == true;
    final accessOk = _status['accessibility'] == true;

    // Clear restricted helper automatically if the active row is now enabled
    if ((_restrictedRowKey == 'overlay' && overlayOk) ||
        (_restrictedRowKey == 'notif' && notifAccessOk) ||
        (_restrictedRowKey == 'a11y' && accessOk)) {
      setState(() => _restrictedRowKey = null);
    }

    if (row == 'battery' && !batteryOk && hasBatterySettings) {
      setState(() {
        _highlightBattery = true;
        _warnText = OnbStrings.batteryRequiredWarn(widget.lang);
      });
      widget.onPlayCue(OnbCues.accessBattery);
      return;
    }

    if (batteryOk && _highlightBattery) {
      setState(() {
        _highlightBattery = false;
        _warnText = null;
      });
    }

    // ONLY for the 3 Restricted Settings toggles: Display Over Other Apps, Notification Access, Accessibility
    final returnedOffRestrictedRow = (row == 'overlay' && !overlayOk) ||
        (row == 'notif' && !notifAccessOk) ||
        (row == 'a11y' && !accessOk);

    if (returnedOffRestrictedRow) {
      setState(() => _restrictedRowKey = row);
      widget.onPlayCue(OnbCues.restrictedHelp);
    }
  }

  Future<void> _runChainedVoice() async {
    final doneSay = await widget.onPlayCueAndWait(OnbCues.accessSay);
    if (!mounted || !doneSay || _finishing) return;
    await widget.onPlayCueAndWait(OnbCues.accessTrust);
  }

  Future<void> _refresh() async {
    final s = await widget.bridge.getStatus();
    if (!mounted) return;
    setState(() => _status = s);
  }

  Future<void> _completeSetup() async {
    if (_finishing || _waitingWarn) return;
    await _refresh();
    if (!mounted) return;

    final batteryOk = _status['battery_ok'] == true;
    final hasBatterySettings = _status['has_battery_settings'] != false;

    if (!batteryOk && hasBatterySettings) {
      setState(() {
        _waitingWarn = true;
        _highlightBattery = true;
        _warnText = OnbStrings.batteryRequiredWarn(widget.lang);
      });
      await widget.onPlayCueAndWait(OnbCues.accessBattery, clearPending: true);
      if (!mounted) return;
      setState(() => _waitingWarn = false);
      if (!_promptedBatteryOnce) {
        _promptedBatteryOnce = true;
        _pendingRow = 'battery';
        await widget.bridge.requestBatteryExemption();
      }
      return;
    }

    setState(() {
      _finishing = true;
      _highlightBattery = false;
      _warnText = null;
    });

    await widget.bridge.markSetupDone();
    await widget.onPlayCueAndWait(OnbCues.accessDone, clearPending: true);
    if (!mounted) return;
    widget.onFinish();
  }

  Widget _buildRestrictedInlineCard(String l) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: FrostedGlassContainer(
        accentColor: OnbColors.gold,
        tintColor: OnbColors.gold.withOpacity(0.12),
        borderRadius: 16,
        padding: const EdgeInsets.all(13),
        showGlow: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(
                  Icons.shield_outlined,
                  size: 17,
                  color: OnbColors.gold,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    OnbStrings.restrictedTitle(l),
                    style: OnbType.label.copyWith(
                      fontWeight: FontWeight.w700,
                      color: OnbColors.gold,
                    ),
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _restrictedRowKey = null),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: OnbColors.soft,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              OnbStrings.restrictedBody(l),
              style: OnbType.label.copyWith(
                fontSize: 12.2,
                color: OnbColors.white.withOpacity(0.90),
                height: 1.38,
              ),
            ),
            const SizedBox(height: 10),
            GlassSecondaryPill(
              label: OnbStrings.openAppInfo(l),
              icon: Icons.settings_applications_rounded,
              accentColor: OnbColors.gold,
              compact: true,
              onTap: widget.bridge.openAppInfo,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.lang;
    const palette = OnbPalettes.access;

    final batteryOk = _status['battery_ok'] == true;
    final overlayOk = _status['overlay'] == true;
    final notifAccessOk = _status['notif_listener'] == true;
    final accessOk = _status['accessibility'] == true;
    final assistantOk = _status['default_assistant'] == true;

    final ctaLabel = (_finishing || _waitingWarn) && widget.isAudioPlaying
        ? OnbStrings.audioWaitHint(l)
        : OnbStrings.finishSetup(l);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: SingleChildScrollView(
            controller: _scrollCtrl,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                widget.hudCaption,
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(OnbStrings.accessTitle(l), style: OnbType.cardTitle),
                      const SizedBox(height: 2),
                      Text(
                        OnbStrings.accessSub(l),
                        style: OnbType.label.copyWith(color: OnbColors.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                _CompactPermissionTile(
                  icon: Icons.battery_charging_full_rounded,
                  title: OnbStrings.accBatteryTitle(l),
                  desc: OnbStrings.accBatteryDesc(l),
                  granted: batteryOk,
                  highlighted: _highlightBattery && !batteryOk,
                  accentColor: palette.accentSoft,
                  tintColor: palette.glassTint,
                  badgeText: OnbStrings.requiredTag(l),
                  actionText: batteryOk
                      ? OnbStrings.allowedTag(l)
                      : OnbStrings.tapToAllow(l),
                  onTap: () async {
                    _pendingRow = 'battery';
                    if (!batteryOk) {
                      widget.onPlayCue(OnbCues.accessBattery);
                    }
                    await widget.bridge.requestBatteryExemption();
                  },
                ),
                const SizedBox(height: 8),

                _CompactPermissionTile(
                  icon: Icons.layers_rounded,
                  title: OnbStrings.accOverlayTitle(l),
                  desc: OnbStrings.accOverlayDesc(l),
                  granted: overlayOk,
                  highlighted: _restrictedRowKey == 'overlay' && !overlayOk,
                  accentColor: palette.accentSoft,
                  tintColor: palette.glassTint,
                  actionText: overlayOk
                      ? OnbStrings.allowedTag(l)
                      : OnbStrings.tapToAllow(l),
                  onTap: () async {
                    _pendingRow = 'overlay';
                    await widget.bridge.openOverlaySettings();
                  },
                ),
                if (_restrictedRowKey == 'overlay' && !overlayOk)
                  _buildRestrictedInlineCard(l),
                const SizedBox(height: 8),

                _CompactPermissionTile(
                  icon: Icons.mark_chat_read_rounded,
                  title: OnbStrings.accNotifTitle(l),
                  desc: OnbStrings.accNotifDesc(l),
                  granted: notifAccessOk,
                  highlighted: _restrictedRowKey == 'notif' && !notifAccessOk,
                  accentColor: palette.accentSoft,
                  tintColor: palette.glassTint,
                  actionText: notifAccessOk
                      ? OnbStrings.allowedTag(l)
                      : OnbStrings.tapToAllow(l),
                  onTap: () async {
                    _pendingRow = 'notif';
                    await widget.bridge.openNotificationAccess();
                  },
                ),
                if (_restrictedRowKey == 'notif' && !notifAccessOk)
                  _buildRestrictedInlineCard(l),
                const SizedBox(height: 8),

                _CompactPermissionTile(
                  icon: Icons.accessibility_new_rounded,
                  title: OnbStrings.accAccessTitle(l),
                  desc: OnbStrings.accAccessDesc(l),
                  granted: accessOk,
                  highlighted: _restrictedRowKey == 'a11y' && !accessOk,
                  accentColor: palette.accentSoft,
                  tintColor: palette.glassTint,
                  actionText: accessOk
                      ? OnbStrings.allowedTag(l)
                      : OnbStrings.tapToAllow(l),
                  onTap: () async {
                    _pendingRow = 'a11y';
                    await widget.bridge.openAccessibility();
                  },
                ),
                if (_restrictedRowKey == 'a11y' && !accessOk)
                  _buildRestrictedInlineCard(l),
                const SizedBox(height: 8),

                _CompactPermissionTile(
                  icon: Icons.assistant_rounded,
                  title: OnbStrings.accAssistantTitle(l),
                  desc: OnbStrings.accAssistantDesc(l),
                  granted: assistantOk,
                  accentColor: palette.accentSoft,
                  tintColor: palette.glassTint,
                  badgeText: OnbStrings.optionalTag(l),
                  badgeIsOptional: true,
                  actionText: assistantOk
                      ? OnbStrings.allowedTag(l)
                      : OnbStrings.tapToAllow(l),
                  onTap: () async {
                    _pendingRow = 'assistant';
                    await widget.bridge.setDefaultAssistant();
                  },
                ),

                if (_warnText != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    _warnText!,
                    textAlign: TextAlign.center,
                    style: OnbType.label.copyWith(color: OnbColors.coral),
                  ),
                ],
              ],
            ),
          ),
        ),

        const SizedBox(height: 8),
        GlowingGlassButton(
          label: ctaLabel,
          palette: palette,
          busy: _finishing || _waitingWarn,
          icon: Icons.check_circle_outline_rounded,
          onTap: _completeSetup,
        ),
      ],
    );
  }
}

/// Sleek, compact holographic glass permission card allowing full list visibility
/// without bulky vertical bloat.
class _CompactPermissionTile extends StatelessWidget {
  const _CompactPermissionTile({
    required this.icon,
    required this.title,
    required this.desc,
    required this.granted,
    required this.accentColor,
    required this.tintColor,
    required this.actionText,
    required this.onTap,
    this.highlighted = false,
    this.badgeText,
    this.badgeIsOptional = false,
  });

  final IconData icon;
  final String title;
  final String desc;
  final bool granted;
  final bool highlighted;
  final Color accentColor;
  final Color tintColor;
  final String actionText;
  final VoidCallback onTap;
  final String? badgeText;
  final bool badgeIsOptional;

  @override
  Widget build(BuildContext context) {
    final borderAccent = granted
        ? OnbColors.mint
        : (highlighted ? OnbColors.gold : accentColor);
    final tint = granted
        ? OnbColors.mint.withOpacity(0.10)
        : (highlighted ? OnbColors.gold.withOpacity(0.11) : tintColor);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: FrostedGlassContainer(
          accentColor: borderAccent,
          tintColor: tint,
          borderRadius: 16,
          blurSigma: 12,
          borderWidth: highlighted ? 1.55 : 1.15,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          showGlow: highlighted,
          child: Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: borderAccent.withOpacity(0.15),
                  border: Border.all(
                    color: borderAccent.withOpacity(0.48),
                  ),
                ),
                child: Icon(
                  granted ? Icons.check_rounded : icon,
                  size: 17,
                  color: granted ? OnbColors.mint : OnbColors.white,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: OnbType.body.copyWith(
                              fontSize: 13.8,
                              fontWeight: FontWeight.w700,
                              color: OnbColors.white,
                            ),
                          ),
                        ),
                        if (badgeText != null && !granted) ...<Widget>[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: (badgeIsOptional
                                      ? Colors.white
                                      : OnbColors.pending)
                                  .withOpacity(badgeIsOptional ? 0.10 : 0.20),
                              border: Border.all(
                                color: (badgeIsOptional
                                        ? Colors.white
                                        : OnbColors.pending)
                                    .withOpacity(badgeIsOptional ? 0.25 : 0.65),
                              ),
                            ),
                            child: Text(
                              badgeText!,
                              style: TextStyle(
                                fontSize: 9.2,
                                fontWeight: FontWeight.w700,
                                color: badgeIsOptional
                                    ? OnbColors.muted
                                    : OnbColors.pending,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      desc,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: OnbType.label.copyWith(
                        fontSize: 11.6,
                        color: OnbColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4.5,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  color: borderAccent.withOpacity(0.14),
                  border: Border.all(
                    color: borderAccent.withOpacity(0.55),
                  ),
                ),
                child: Text(
                  actionText,
                  style: TextStyle(
                    fontSize: 10.8,
                    fontWeight: FontWeight.w700,
                    color: granted ? OnbColors.mint : OnbColors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
