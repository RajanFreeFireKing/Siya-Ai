import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bridge/siya_bridge.dart';
import 'onboarding_theme.dart';

/// Callback signature allowing steps to trigger pre-recorded voice cues & synchronized HUD captions.
typedef CueTrigger = void Function(OnbCueSpec cue);

class _SecondaryGlassButton extends StatelessWidget {
  const _SecondaryGlassButton({
    required this.label,
    required this.accentColor,
    required this.onTap,
    this.icon,
  });

  final String label;
  final Color accentColor;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: FrostedGlassContainer(
        borderRadius: 24,
        blurSigma: 18,
        fillOpacity: 0.08,
        accentColor: accentColor,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 17, color: accentColor),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OnbType.label.copyWith(
                  fontSize: 14,
                  color: OnbColors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// STEP 1: Gemini API Key setup with frosted Glassmorphism cards (no skip buttons).
class GeminiKeyStep extends StatefulWidget {
  const GeminiKeyStep({
    super.key,
    required this.bridge,
    required this.lang,
    required this.playCue,
    required this.onNext,
    this.initialKey = '',
  });

  final SiyaBridge bridge;
  final String lang;
  final CueTrigger playCue;
  final VoidCallback onNext;
  final String initialKey;

  @override
  State<GeminiKeyStep> createState() => _GeminiKeyStepState();
}

class _GeminiKeyStepState extends State<GeminiKeyStep> {
  late final TextEditingController _controller;
  final FocusNode _focus = FocusNode();
  bool _obscure = true;
  bool _testing = false;
  bool _showDirectSave = false;
  String? _statusMsg;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialKey);
    _controller.addListener(_onTextChanged);
    _focus.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  bool _looksLikeGeminiKey(String k) {
    final t = k.trim();
    return RegExp(r'^AIza[0-9A-Za-z_\-]{25,}$').hasMatch(t);
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final raw = (data?.text ?? '').trim();
    if (!mounted) return;
    if (raw.isEmpty) {
      setState(() {
        _statusIsError = true;
        _statusMsg = widget.lang == 'en' ? 'Clipboard is empty' : 'Clipboard khaali hai';
      });
      return;
    }
    _controller.text = raw;
    _controller.selection = TextSelection.collapsed(offset: raw.length);
    setState(() {
      _statusMsg = null;
      _statusIsError = false;
    });
  }

  Future<void> _openAiStudio() async {
    await widget.bridge.openUrl('https://aistudio.google.com/apikey');
  }

  Future<void> _verifyAndSave() async {
    final key = _controller.text.trim();
    if (key.isEmpty || _testing) return;
    _focus.unfocus();

    if (!_looksLikeGeminiKey(key)) {
      widget.playCue(OnbCues.keyBad);
      setState(() {
        _statusIsError = true;
        _statusMsg = widget.lang == 'en'
            ? 'Key usually starts with AIza... Check once more or save directly.'
            : 'Key aam taur par AIza... se shuru hoti hai — dobara check karo ya seedhe save karo.';
        _showDirectSave = true;
      });
      return;
    }

    setState(() {
      _testing = true;
      _statusMsg = null;
      _statusIsError = false;
    });

    try {
      final dio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 6),
        receiveTimeout: const Duration(seconds: 6),
        validateStatus: (_) => true,
      ));
      final res = await dio.get<dynamic>(
        'https://generativelanguage.googleapis.com/v1beta/models',
        queryParameters: {'key': key},
      );
      if (!mounted) return;
      final code = res.statusCode ?? 0;
      if (code >= 200 && code < 300) {
        await widget.bridge.saveSettings({'api_key': key});
        widget.playCue(OnbCues.keyOk);
        setState(() {
          _testing = false;
          _statusIsError = false;
          _statusMsg = widget.lang == 'en' ? 'Key verified & saved!' : 'Key verified — save ho gayi!';
        });
        await Future<void>.delayed(const Duration(milliseconds: 1150));
        if (mounted) widget.onNext();
      } else {
        widget.playCue(OnbCues.keyBad);
        setState(() {
          _testing = false;
          _statusIsError = true;
          _showDirectSave = true;
          _statusMsg = widget.lang == 'en'
              ? 'Server returned status $code. Double-check key or save anyway.'
              : 'Key check fail (code $code). Check karo ya bina check ke save karo.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _statusIsError = true;
        _showDirectSave = true;
        _statusMsg = widget.lang == 'en'
            ? 'Network unavailable — you can still save without verifying.'
            : 'Internet slow/band hai — aap bina check kiye bhi save kar sakte ho.';
      });
    }
  }

  Future<void> _saveDirect() async {
    final key = _controller.text.trim();
    if (key.isEmpty) return;
    await widget.bridge.saveSettings({'api_key': key});
    widget.playCue(OnbCues.keyOk);
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (mounted) widget.onNext();
  }

  Future<void> _handleAlreadyHave() async {
    widget.playCue(OnbCues.keyHave);
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (mounted) widget.onNext();
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _focus.removeListener(_onTextChanged);
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    final hasInput = _controller.text.trim().isNotEmpty;
    const palette = OnbPalettes.key;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FrostedGlassContainer(
          borderRadius: 22,
          padding: const EdgeInsets.all(16),
          accentColor: palette.accent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: palette.accent.withOpacity(0.22),
                      border: Border.all(color: palette.accentSoft.withOpacity(0.5)),
                    ),
                    child: const Icon(Icons.auto_awesome_rounded, color: OnbColors.gold, size: 16),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(OnbStrings.keyTitle(lang), style: OnbType.cardTitle),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _NumberedGuideRow(numText: '1', text: OnbStrings.keyStep1(lang), accentColor: palette.accentSoft),
              const SizedBox(height: 9),
              _NumberedGuideRow(numText: '2', text: OnbStrings.keyStep2(lang), accentColor: palette.accentSoft),
              const SizedBox(height: 9),
              _NumberedGuideRow(numText: '3', text: OnbStrings.keyStep3(lang), accentColor: palette.accentSoft),
              const SizedBox(height: 9),
              _NumberedGuideRow(numText: '4', text: OnbStrings.keyStep4(lang), accentColor: palette.accentSoft),
              const SizedBox(height: 14),
              _SecondaryGlassButton(
                label: OnbStrings.getFreeKey(lang),
                accentColor: palette.accentSoft,
                icon: Icons.open_in_new_rounded,
                onTap: _openAiStudio,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        FrostedGlassContainer(
          borderRadius: 20,
          padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
          accentColor: palette.accent,
          highlighted: _focus.hasFocus || hasInput,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      focusNode: _focus,
                      obscureText: _obscure,
                      style: OnbType.body.copyWith(
                        color: OnbColors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                      cursorColor: palette.accentSoft,
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        hintText: OnbStrings.keyHint(lang),
                        hintStyle: OnbType.body.copyWith(color: OnbColors.muted, fontSize: 14),
                        isDense: true,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _obscure ? OnbStrings.showKey(lang) : OnbStrings.hideKey(lang),
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                      color: OnbColors.soft,
                      size: 20,
                    ),
                  ),
                ],
              ),
              const Divider(height: 12, thickness: 0.7, color: Color(0x28FFFFFF)),
              Row(
                children: [
                  GestureDetector(
                    onTap: _pasteFromClipboard,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: palette.accent.withOpacity(0.20),
                        border: Border.all(color: palette.accentSoft.withOpacity(0.45)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.content_paste_rounded, size: 15, color: palette.accentSoft),
                          const SizedBox(width: 6),
                          Text(
                            OnbStrings.pasteKey(lang),
                            style: OnbType.label.copyWith(color: OnbColors.white, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (hasInput)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: (_looksLikeGeminiKey(_controller.text)
                                ? palette.accentSoft
                                : OnbColors.pending)
                            .withOpacity(0.18),
                      ),
                      child: Text(
                        _looksLikeGeminiKey(_controller.text) ? 'Format OK' : 'AIza...',
                        style: OnbType.label.copyWith(
                          fontSize: 12,
                          color: _looksLikeGeminiKey(_controller.text)
                              ? palette.accentSoft
                              : OnbColors.pending,
                        ),
                      ),
                    ),
                ],
              ),
              if (_statusMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  _statusMsg!,
                  style: OnbType.label.copyWith(
                    color: _statusIsError ? OnbColors.error : palette.accentSoft,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        GlowingGlassButton(
          label: _testing ? OnbStrings.testingKey(lang) : OnbStrings.saveAndContinue(lang),
          enabled: hasInput,
          loading: _testing,
          accentColor: palette.accent,
          deepColor: palette.accentDeep,
          icon: Icons.arrow_forward_rounded,
          onTap: _verifyAndSave,
        ),
        if (_showDirectSave && hasInput) ...[
          const SizedBox(height: 10),
          _SecondaryGlassButton(
            label: OnbStrings.saveWithoutCheck(lang),
            accentColor: palette.accentSoft,
            icon: Icons.save_outlined,
            onTap: _saveDirect,
          ),
        ],
        const SizedBox(height: 10),
        Center(
          child: TextButton(
            onPressed: _handleAlreadyHave,
            child: Text(
              OnbStrings.alreadyEnteredKey(lang),
              style: OnbType.label.copyWith(color: OnbColors.soft, fontSize: 13),
            ),
          ),
        ),
      ],
    );
  }
}

class _NumberedGuideRow extends StatelessWidget {
  const _NumberedGuideRow({
    required this.numText,
    required this.text,
    required this.accentColor,
  });

  final String numText;
  final String text;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: accentColor.withOpacity(0.22),
            border: Border.all(color: accentColor.withOpacity(0.55)),
          ),
          child: Text(
            numText,
            style: OnbType.label.copyWith(
              fontSize: 12.5,
              color: OnbColors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Text(
            text,
            style: OnbType.body.copyWith(fontSize: 14, color: OnbColors.soft),
          ),
        ),
      ],
    );
  }
}

class _PermItemSpec {
  const _PermItemSpec({
    required this.group,
    required this.statusKey,
    required this.icon,
    required this.titleHi,
    required this.titleEn,
    required this.descHi,
    required this.descEn,
    this.requiredPerm = false,
  });

  final String group;
  final String statusKey;
  final IconData icon;
  final String titleHi;
  final String titleEn;
  final String descHi;
  final String descEn;
  final bool requiredPerm;
}

const List<_PermItemSpec> _kPermissionSpecs = [
  _PermItemSpec(
    group: 'mic',
    statusKey: 'mic_perm',
    icon: Icons.mic_rounded,
    titleHi: 'Microphone',
    titleEn: 'Microphone',
    descHi: 'Aawaz sunne aur voice chat ke liye',
    descEn: 'Hear your voice and talk with you',
    requiredPerm: true,
  ),
  _PermItemSpec(
    group: 'notifications',
    statusKey: 'notifications',
    icon: Icons.notifications_rounded,
    titleHi: 'Notifications',
    titleEn: 'Notifications',
    descHi: 'Reminders aur foreground status ke liye',
    descEn: 'Reminders and active background status',
  ),
  _PermItemSpec(
    group: 'camera',
    statusKey: 'camera_perm',
    icon: Icons.camera_alt_rounded,
    titleHi: 'Camera',
    titleEn: 'Camera',
    descHi: 'Pooche jaane par aas-paas dekhne ke liye',
    descEn: 'See what you point at when asked',
  ),
  _PermItemSpec(
    group: 'call_phone',
    statusKey: 'call_phone_perm',
    icon: Icons.call_rounded,
    titleHi: 'Phone & Calls',
    titleEn: 'Phone & Calls',
    descHi: 'Aapke bolne par call milane ke liye',
    descEn: 'Place calls when you ask',
  ),
  _PermItemSpec(
    group: 'contacts',
    statusKey: 'contacts_perm',
    icon: Icons.contacts_rounded,
    titleHi: 'Contacts',
    titleEn: 'Contacts',
    descHi: 'Naam bolkar sahi number dhundhne ke liye',
    descEn: 'Match spoken names cleanly',
  ),
  _PermItemSpec(
    group: 'sms',
    statusKey: 'send_sms_perm',
    icon: Icons.sms_rounded,
    titleHi: 'SMS Messages',
    titleEn: 'SMS Messages',
    descHi: 'Bolkar message bhejne ke liye',
    descEn: 'Send texts on command',
  ),
  _PermItemSpec(
    group: 'location',
    statusKey: 'location_perm',
    icon: Icons.location_on_rounded,
    titleHi: 'Location',
    titleEn: 'Location',
    descHi: 'Mausam aur aas-paas ki jankari ke liye',
    descEn: 'Weather and nearby places',
  ),
  _PermItemSpec(
    group: 'media',
    statusKey: 'media_access',
    icon: Icons.photo_library_rounded,
    titleHi: 'Gallery & Files',
    titleEn: 'Gallery & Files',
    descHi: 'Photos aur media search ke liye',
    descEn: 'Find and share media on request',
  ),
  _PermItemSpec(
    group: 'answer_calls',
    statusKey: 'answer_calls_perm',
    icon: Icons.phone_callback_rounded,
    titleHi: 'Answer Calls',
    titleEn: 'Answer & Manage Calls',
    descHi: 'Incoming calls manage karne ke liye',
    descEn: 'Answer or screen incoming calls',
  ),
  _PermItemSpec(
    group: 'bluetooth',
    statusKey: 'bluetooth_perm',
    icon: Icons.bluetooth_audio_rounded,
    titleHi: 'Bluetooth Audio',
    titleEn: 'Bluetooth Devices',
    descHi: 'Earbuds aur headset ke saath baat karne ke liye',
    descEn: 'Hands-free audio on headsets',
  ),
];

/// STEP 2: 10-permission interactive checklist (Emerald & Teal Glassmorphism theme).
class PermissionsStep extends StatefulWidget {
  const PermissionsStep({
    super.key,
    required this.bridge,
    required this.lang,
    required this.playCue,
    required this.onNext,
  });

  final SiyaBridge bridge;
  final String lang;
  final CueTrigger playCue;
  final VoidCallback onNext;

  @override
  State<PermissionsStep> createState() => _PermissionsStepState();
}

class _PermissionsStepState extends State<PermissionsStep> with WidgetsBindingObserver {
  Map<String, dynamic> _status = {};
  bool _trustPlayed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    Future<void>.delayed(const Duration(milliseconds: 5900), () {
      if (mounted && !_trustPlayed) {
        _trustPlayed = true;
        widget.playCue(OnbCues.permTrust);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    try {
      final s = await widget.bridge.getStatus();
      if (mounted) setState(() => _status = s);
    } catch (_) {}
  }

  bool _isGranted(String key) => _status[key] == true;

  Future<void> _requestOne(String group) async {
    await widget.bridge.requestPermissionGroup(group);
    await _refresh();
  }

  Future<void> _requestAll() async {
    await widget.bridge.requestPermissionGroup('all');
    await _refresh();
  }

  Future<void> _handleNext() async {
    if (!_isGranted('mic_perm')) {
      widget.playCue(OnbCues.permMicNo);
      return;
    }
    widget.playCue(OnbCues.permDone);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (mounted) widget.onNext();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    final micOk = _isGranted('mic_perm');
    final missingAny = _kPermissionSpecs.any((p) => !_isGranted(p.statusKey));
    const palette = OnbPalettes.permissions;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FrostedGlassContainer(
          borderRadius: 20,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          accentColor: palette.accent,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(OnbStrings.permTitle(lang), style: OnbType.cardTitle),
                    const SizedBox(height: 2),
                    Text(OnbStrings.permSub(lang), style: OnbType.label.copyWith(fontSize: 12.2, color: OnbColors.soft)),
                  ],
                ),
              ),
              if (missingAny)
                GestureDetector(
                  onTap: _requestAll,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: LinearGradient(
                        colors: [
                          palette.accent.withOpacity(0.35),
                          palette.accentDeep.withOpacity(0.42),
                        ],
                      ),
                      border: Border.all(color: palette.accentSoft.withOpacity(0.6)),
                    ),
                    child: Text(
                      OnbStrings.allowAll(lang),
                      style: OnbType.label.copyWith(color: OnbColors.white, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final spec in _kPermissionSpecs) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: _StatusToggleCard(
              icon: spec.icon,
              title: lang == 'en' ? spec.titleEn : spec.titleHi,
              subtitle: lang == 'en' ? spec.descEn : spec.descHi,
              granted: _isGranted(spec.statusKey),
              accentColor: palette.accent,
              accentSoft: palette.accentSoft,
              requiredBadge: spec.requiredPerm ? OnbStrings.requiredTag(lang) : null,
              actionLabel: _isGranted(spec.statusKey) ? OnbStrings.allowedTag(lang) : OnbStrings.tapToAllow(lang),
              onTap: () => _requestOne(spec.group),
            ),
          ),
        ],
        const SizedBox(height: 10),
        GlowingGlassButton(
          label: OnbStrings.nextStep(lang),
          enabled: micOk,
          accentColor: palette.accent,
          deepColor: palette.accentDeep,
          icon: Icons.arrow_forward_rounded,
          onTap: _handleNext,
        ),
      ],
    );
  }
}

/// STEP 3: Background & System Control toggles + Restricted Settings guide (Amber Gold theme).
class BackgroundAccessStep extends StatefulWidget {
  const BackgroundAccessStep({
    super.key,
    required this.bridge,
    required this.lang,
    required this.playCue,
    required this.onFinish,
  });

  final SiyaBridge bridge;
  final String lang;
  final CueTrigger playCue;
  final VoidCallback onFinish;

  @override
  State<BackgroundAccessStep> createState() => _BackgroundAccessStepState();
}

class _BackgroundAccessStepState extends State<BackgroundAccessStep>
    with WidgetsBindingObserver {
  Map<String, dynamic> _status = {};
  bool _restrictedExpanded = false;
  bool _trustPlayed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    Future<void>.delayed(const Duration(milliseconds: 5800), () {
      if (mounted && !_trustPlayed) {
        _trustPlayed = true;
        widget.playCue(OnbCues.accessTrust);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    try {
      final s = await widget.bridge.getStatus();
      if (mounted) setState(() => _status = s);
    } catch (_) {}
  }

  bool _flag(String k, {bool fallback = false}) {
    final v = _status[k];
    if (v is bool) return v;
    return fallback;
  }

  void _toggleRestrictedGuide() {
    final next = !_restrictedExpanded;
    setState(() => _restrictedExpanded = next);
    if (next) {
      widget.playCue(OnbCues.restrictedHelp);
    }
  }

  Future<void> _handleDone() async {
    final hasBattery = _flag('has_battery_settings', fallback: true);
    final batteryOk = _flag('battery_ok');
    if (hasBattery && !batteryOk) {
      widget.playCue(OnbCues.accessBattery);
      return;
    }
    widget.playCue(OnbCues.accessDone);
    await widget.bridge.markSetupDone();
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (mounted) widget.onFinish();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    final hasBattery = _flag('has_battery_settings', fallback: true);
    final batteryOk = _flag('battery_ok');
    final overlayOk = _flag('overlay');
    final notifAccessOk = _flag('notif_listener');
    final accessOk = _flag('accessibility');
    final assistantOk = _flag('default_assistant');
    final canFinish = batteryOk || !hasBattery;
    const palette = OnbPalettes.access;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FrostedGlassContainer(
          borderRadius: 20,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          accentColor: palette.accent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(OnbStrings.accessTitle(lang), style: OnbType.cardTitle),
              const SizedBox(height: 2),
              Text(OnbStrings.accessSub(lang), style: OnbType.label.copyWith(fontSize: 12.2, color: OnbColors.soft)),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (hasBattery) ...[
          _StatusToggleCard(
            icon: Icons.battery_charging_full_rounded,
            title: lang == 'en' ? 'Unrestricted Battery' : 'Battery Optimization Off',
            subtitle: lang == 'en'
                ? 'Keeps Siya alive for wake-word & reminders'
                : 'Android background mein Siya ko band nahi karega',
            granted: batteryOk,
            accentColor: palette.accent,
            accentSoft: palette.accentSoft,
            requiredBadge: OnbStrings.requiredTag(lang),
            actionLabel: batteryOk ? OnbStrings.allowedTag(lang) : OnbStrings.tapToAllow(lang),
            onTap: widget.bridge.requestBatteryExemption,
          ),
          const SizedBox(height: 9),
        ],
        _StatusToggleCard(
          icon: Icons.layers_rounded,
          title: lang == 'en' ? 'Display Over Apps' : 'Display Over Other Apps',
          subtitle: lang == 'en'
              ? 'Floating voice orb & smart confirmation popups'
              : 'Floating orb aur instant popups ke liye',
          granted: overlayOk,
          accentColor: palette.accent,
          accentSoft: palette.accentSoft,
          actionLabel: overlayOk ? OnbStrings.allowedTag(lang) : OnbStrings.tapToAllow(lang),
          onTap: widget.bridge.openOverlaySettings,
        ),
        const SizedBox(height: 9),
        _StatusToggleCard(
          icon: Icons.notifications_active_rounded,
          title: lang == 'en' ? 'Notification Access' : 'Notification Access',
          subtitle: lang == 'en'
              ? 'Read messages and announce calls hands-free'
              : 'Messages sunane aur smart alerts ke liye',
          granted: notifAccessOk,
          accentColor: palette.accent,
          accentSoft: palette.accentSoft,
          actionLabel: notifAccessOk ? OnbStrings.allowedTag(lang) : OnbStrings.tapToAllow(lang),
          onTap: widget.bridge.openNotificationAccess,
        ),
        const SizedBox(height: 9),
        _StatusToggleCard(
          icon: Icons.accessibility_new_rounded,
          title: lang == 'en' ? 'Accessibility Control' : 'Accessibility Service',
          subtitle: lang == 'en'
              ? 'Tap, scroll, and control apps when you ask'
              : 'Bolne par screen dekhne aur click/scroll karne ke liye',
          granted: accessOk,
          accentColor: palette.accent,
          accentSoft: palette.accentSoft,
          actionLabel: accessOk ? OnbStrings.allowedTag(lang) : OnbStrings.tapToAllow(lang),
          onTap: widget.bridge.openAccessibility,
        ),
        const SizedBox(height: 8),
        if (!accessOk)
          Align(
            alignment: Alignment.centerLeft,
            child: GestureDetector(
              onTap: _toggleRestrictedGuide,
              child: FrostedGlassContainer(
                borderRadius: 16,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                accentColor: palette.accent,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _restrictedExpanded ? Icons.expand_less_rounded : Icons.help_outline_rounded,
                      size: 17,
                      color: palette.accentSoft,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      OnbStrings.restrictedTitle(lang),
                      style: OnbType.label.copyWith(color: palette.accentSoft, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
          ),
        AnimatedCrossFade(
          duration: const Duration(milliseconds: 260),
          crossFadeState: _restrictedExpanded && !accessOk
              ? CrossFadeState.showSecond
              : CrossFadeState.showFirst,
          firstChild: const SizedBox.shrink(),
          secondChild: Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 10),
            child: FrostedGlassContainer(
              borderRadius: 20,
              padding: const EdgeInsets.all(15),
              accentColor: palette.accent,
              highlighted: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _NumberedGuideRow(
                    numText: '1',
                    text: lang == 'en' ? 'Tap "Open App info" below' : 'Neeche "App info kholo" par tap karo',
                    accentColor: palette.accentSoft,
                  ),
                  const SizedBox(height: 7),
                  _NumberedGuideRow(
                    numText: '2',
                    text: lang == 'en'
                        ? 'Tap the 3 dots (⋮) in the top right corner'
                        : 'Upar right corner mein 3 dots (⋮) dabao',
                    accentColor: palette.accentSoft,
                  ),
                  const SizedBox(height: 7),
                  _NumberedGuideRow(
                    numText: '3',
                    text: lang == 'en'
                        ? 'Select "Allow restricted settings"'
                        : '"Allow restricted settings" par tap karo',
                    accentColor: palette.accentSoft,
                  ),
                  const SizedBox(height: 7),
                  _NumberedGuideRow(
                    numText: '4',
                    text: lang == 'en'
                        ? 'Return here & turn on Siya Accessibility'
                        : 'Wapas aakar Siya Accessibility ON kar do',
                    accentColor: palette.accentSoft,
                  ),
                  const SizedBox(height: 12),
                  _SecondaryGlassButton(
                    label: OnbStrings.openAppInfo(lang),
                    accentColor: palette.accentSoft,
                    icon: Icons.settings_applications_rounded,
                    onTap: widget.bridge.openAppInfo,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 9),
        _StatusToggleCard(
          icon: Icons.assistant_rounded,
          title: lang == 'en' ? 'Default Digital Assistant' : 'Default Assistant',
          subtitle: lang == 'en'
              ? 'Launch Siya cleanly from side-button or swipe gesture'
              : 'Power/Home hold se turant Siya kholne ke liye',
          granted: assistantOk,
          accentColor: palette.accent,
          accentSoft: palette.accentSoft,
          actionLabel: assistantOk ? OnbStrings.allowedTag(lang) : OnbStrings.tapToAllow(lang),
          onTap: widget.bridge.setDefaultAssistant,
        ),
        const SizedBox(height: 16),
        GlowingGlassButton(
          label: OnbStrings.finishSetup(lang),
          enabled: canFinish,
          accentColor: palette.accent,
          deepColor: palette.accentDeep,
          icon: Icons.check_rounded,
          onTap: _handleDone,
        ),
      ],
    );
  }
}

class _StatusToggleCard extends StatelessWidget {
  const _StatusToggleCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.granted,
    required this.accentColor,
    required this.accentSoft,
    required this.actionLabel,
    required this.onTap,
    this.requiredBadge,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool granted;
  final Color accentColor;
  final Color accentSoft;
  final String actionLabel;
  final VoidCallback onTap;
  final String? requiredBadge;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: FrostedGlassContainer(
        borderRadius: 20,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        accentColor: accentColor,
        highlighted: granted,
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: granted ? accentColor.withOpacity(0.28) : Colors.white.withOpacity(0.08),
                border: Border.all(
                  color: granted ? accentSoft.withOpacity(0.75) : Colors.white.withOpacity(0.22),
                  width: 1.1,
                ),
              ),
              child: Icon(
                granted ? Icons.check_rounded : icon,
                color: granted ? accentSoft : OnbColors.white,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: OnbType.cardTitle.copyWith(fontSize: 15.5),
                        ),
                      ),
                      if (requiredBadge != null && !granted) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            color: OnbColors.pending.withOpacity(0.20),
                            border: Border.all(color: OnbColors.pending.withOpacity(0.65)),
                          ),
                          child: Text(
                            requiredBadge!,
                            style: OnbType.label.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: OnbColors.pending,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: OnbType.label.copyWith(fontSize: 12.5, color: OnbColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: granted ? accentColor.withOpacity(0.22) : Colors.white.withOpacity(0.10),
                border: Border.all(
                  color: granted ? accentSoft.withOpacity(0.6) : Colors.white.withOpacity(0.26),
                ),
              ),
              child: Text(
                actionLabel,
                style: OnbType.label.copyWith(
                  fontSize: 12,
                  color: granted ? accentSoft : OnbColors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
