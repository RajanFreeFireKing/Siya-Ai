import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bridge/siya_bridge.dart';
import 'onboarding_theme.dart';

/// Callback signature allowing steps to trigger pre-recorded voice cues & synchronized HUD captions.
typedef CueTrigger = void Function(OnbCueSpec cue);

/// Shared dark-glass card container used across Steps 1-3.
class _GlassCard extends StatelessWidget {
  const _GlassCard({
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.highlighted = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: highlighted ? const Color(0x221795FD) : OnbColors.cardFill,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: highlighted ? OnbColors.ice.withOpacity(0.55) : OnbColors.cardBorder,
          width: highlighted ? 1.2 : 1.0,
        ),
      ),
      child: child,
    );
  }
}

class _PrimaryWizardButton extends StatelessWidget {
  const _PrimaryWizardButton({
    required this.label,
    required this.enabled,
    required this.onTap,
    this.loading = false,
    this.icon,
  });

  final String label;
  final bool enabled;
  final bool loading;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: loading ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: enabled
              ? const LinearGradient(colors: [Color(0xFF1795FD), Color(0xFF3CB5FF)])
              : null,
          color: enabled ? null : OnbColors.subtleFill,
          border: Border.all(
            color: enabled ? OnbColors.ice.withOpacity(0.65) : OnbColors.border,
          ),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: OnbColors.primary.withOpacity(0.32),
                    blurRadius: 18,
                    offset: const Offset(0, 5),
                  ),
                ]
              : null,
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
              Icon(icon, size: 18, color: enabled ? OnbColors.white : OnbColors.muted),
            ],
          ],
        ),
      ),
    );
  }
}

class _SecondaryWizardButton extends StatelessWidget {
  const _SecondaryWizardButton({
    required this.label,
    required this.onTap,
    this.icon,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(23),
          color: OnbColors.subtleFill,
          border: Border.all(color: OnbColors.border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 17, color: OnbColors.ice),
              const SizedBox(width: 7),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OnbType.label.copyWith(
                  fontSize: 14,
                  color: OnbColors.soft,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// STEP 1: Gemini API Key setup with AI Studio guide, live verification, and skip fallback.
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

  Future<void> _handleSkip() async {
    widget.playCue(OnbCues.keySkip);
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (mounted) widget.onNext();
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    final hasInput = _controller.text.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _GlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.auto_awesome_rounded, color: OnbColors.gold, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(OnbStrings.keyTitle(lang), style: OnbType.cardTitle),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _NumberedGuideRow(numText: '1', text: OnbStrings.keyStep1(lang)),
              const SizedBox(height: 8),
              _NumberedGuideRow(numText: '2', text: OnbStrings.keyStep2(lang)),
              const SizedBox(height: 8),
              _NumberedGuideRow(numText: '3', text: OnbStrings.keyStep3(lang)),
              const SizedBox(height: 8),
              _NumberedGuideRow(numText: '4', text: OnbStrings.keyStep4(lang)),
              const SizedBox(height: 12),
              _SecondaryWizardButton(
                label: OnbStrings.getFreeKey(lang),
                icon: Icons.open_in_new_rounded,
                onTap: _openAiStudio,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _GlassCard(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 12),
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
                      style: OnbType.body.copyWith(color: OnbColors.white, fontSize: 15),
                      cursorColor: OnbColors.ice,
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        hintText: OnbStrings.keyHint(lang),
                        hintStyle: OnbType.body.copyWith(color: OnbColors.dimMuted, fontSize: 14),
                        isDense: true,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _obscure ? OnbStrings.showKey(lang) : OnbStrings.hideKey(lang),
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                      color: OnbColors.muted,
                      size: 20,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: _pasteFromClipboard,
                    style: TextButton.styleFrom(
                      foregroundColor: OnbColors.ice,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      minimumSize: const Size(0, 34),
                    ),
                    icon: const Icon(Icons.content_paste_rounded, size: 16),
                    label: Text(OnbStrings.pasteKey(lang), style: OnbType.label.copyWith(color: OnbColors.ice)),
                  ),
                  const Spacer(),
                  if (hasInput)
                    Text(
                      _looksLikeGeminiKey(_controller.text) ? 'Format OK' : 'AIza...',
                      style: OnbType.label.copyWith(
                        fontSize: 12,
                        color: _looksLikeGeminiKey(_controller.text) ? OnbColors.ice : OnbColors.pending,
                      ),
                    ),
                ],
              ),
              if (_statusMsg != null) ...[
                const SizedBox(height: 6),
                Text(
                  _statusMsg!,
                  style: OnbType.label.copyWith(
                    color: _statusIsError ? OnbColors.error : OnbColors.ice,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        _PrimaryWizardButton(
          label: _testing ? OnbStrings.testingKey(lang) : OnbStrings.saveAndContinue(lang),
          enabled: hasInput,
          loading: _testing,
          icon: Icons.arrow_forward_rounded,
          onTap: _verifyAndSave,
        ),
        if (_showDirectSave && hasInput) ...[
          const SizedBox(height: 10),
          _SecondaryWizardButton(
            label: OnbStrings.saveWithoutCheck(lang),
            icon: Icons.save_outlined,
            onTap: _saveDirect,
          ),
        ],
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: _handleAlreadyHave,
              child: Text(
                OnbStrings.alreadyEnteredKey(lang),
                style: OnbType.label.copyWith(color: OnbColors.muted, fontSize: 12.5),
              ),
            ),
            TextButton(
              onPressed: _handleSkip,
              child: Text(
                OnbStrings.skipForNow(lang),
                style: OnbType.label.copyWith(color: OnbColors.ice, fontSize: 13),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _NumberedGuideRow extends StatelessWidget {
  const _NumberedGuideRow({required this.numText, required this.text});
  final String numText;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: OnbColors.primary.withOpacity(0.22),
            border: Border.all(color: OnbColors.ice.withOpacity(0.45)),
          ),
          child: Text(
            numText,
            style: OnbType.label.copyWith(fontSize: 12, color: OnbColors.ice, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: OnbType.body.copyWith(fontSize: 13.5))),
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

/// STEP 2: 10-permission interactive checklist (Microphone mandatory).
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(OnbStrings.permTitle(lang), style: OnbType.cardTitle),
                    Text(OnbStrings.permSub(lang), style: OnbType.label.copyWith(fontSize: 12)),
                  ],
                ),
              ),
              if (missingAny)
                TextButton(
                  onPressed: _requestAll,
                  style: TextButton.styleFrom(
                    backgroundColor: OnbColors.primary.withOpacity(0.18),
                    foregroundColor: OnbColors.ice,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                      side: BorderSide(color: OnbColors.ice.withOpacity(0.45)),
                    ),
                  ),
                  child: Text(OnbStrings.allowAll(lang), style: OnbType.label.copyWith(color: OnbColors.ice)),
                ),
            ],
          ),
        ),
        for (final spec in _kPermissionSpecs) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _StatusToggleCard(
              icon: spec.icon,
              title: lang == 'en' ? spec.titleEn : spec.titleHi,
              subtitle: lang == 'en' ? spec.descEn : spec.descHi,
              granted: _isGranted(spec.statusKey),
              requiredBadge: spec.requiredPerm ? OnbStrings.requiredTag(lang) : null,
              actionLabel: _isGranted(spec.statusKey) ? OnbStrings.allowedTag(lang) : OnbStrings.tapToAllow(lang),
              onTap: () => _requestOne(spec.group),
            ),
          ),
        ],
        const SizedBox(height: 8),
        _PrimaryWizardButton(
          label: OnbStrings.nextStep(lang),
          enabled: micOk,
          icon: Icons.arrow_forward_rounded,
          onTap: _handleNext,
        ),
      ],
    );
  }
}

/// STEP 3: Special Background & System Control toggles + Android 13+ Restricted Settings guide.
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(OnbStrings.accessTitle(lang), style: OnbType.cardTitle),
              Text(OnbStrings.accessSub(lang), style: OnbType.label.copyWith(fontSize: 12)),
            ],
          ),
        ),
        if (hasBattery) ...[
          _StatusToggleCard(
            icon: Icons.battery_charging_full_rounded,
            title: lang == 'en' ? 'Unrestricted Battery' : 'Battery Optimization Off',
            subtitle: lang == 'en'
                ? 'Keeps Siya alive for wake-word & reminders'
                : 'Android background mein Siya ko band nahi karega',
            granted: batteryOk,
            requiredBadge: OnbStrings.requiredTag(lang),
            actionLabel: batteryOk ? OnbStrings.allowedTag(lang) : OnbStrings.tapToAllow(lang),
            onTap: widget.bridge.requestBatteryExemption,
          ),
          const SizedBox(height: 8),
        ],
        _StatusToggleCard(
          icon: Icons.layers_rounded,
          title: lang == 'en' ? 'Display Over Apps' : 'Display Over Other Apps',
          subtitle: lang == 'en'
              ? 'Floating voice orb & smart confirmation popups'
              : 'Floating orb aur instant popups ke liye',
          granted: overlayOk,
          actionLabel: overlayOk ? OnbStrings.allowedTag(lang) : OnbStrings.tapToAllow(lang),
          onTap: widget.bridge.openOverlaySettings,
        ),
        const SizedBox(height: 8),
        _StatusToggleCard(
          icon: Icons.notifications_active_rounded,
          title: lang == 'en' ? 'Notification Access' : 'Notification Access',
          subtitle: lang == 'en'
              ? 'Read messages and announce calls hands-free'
              : 'Messages sunane aur smart alerts ke liye',
          granted: notifAccessOk,
          actionLabel: notifAccessOk ? OnbStrings.allowedTag(lang) : OnbStrings.tapToAllow(lang),
          onTap: widget.bridge.openNotificationAccess,
        ),
        const SizedBox(height: 8),
        _StatusToggleCard(
          icon: Icons.accessibility_new_rounded,
          title: lang == 'en' ? 'Accessibility Control' : 'Accessibility Service',
          subtitle: lang == 'en'
              ? 'Tap, scroll, and control apps when you ask'
              : 'Bolne par screen dekhne aur click/scroll karne ke liye',
          granted: accessOk,
          actionLabel: accessOk ? OnbStrings.allowedTag(lang) : OnbStrings.tapToAllow(lang),
          onTap: widget.bridge.openAccessibility,
        ),
        const SizedBox(height: 6),
        if (!accessOk)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _toggleRestrictedGuide,
              icon: Icon(
                _restrictedExpanded ? Icons.expand_less_rounded : Icons.help_outline_rounded,
                size: 17,
                color: OnbColors.gold,
              ),
              label: Text(
                OnbStrings.restrictedTitle(lang),
                style: OnbType.label.copyWith(color: OnbColors.gold, fontSize: 13),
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
            padding: const EdgeInsets.only(bottom: 10),
            child: _GlassCard(
              highlighted: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _NumberedGuideRow(
                    numText: '1',
                    text: lang == 'en' ? 'Tap "Open App info" below' : 'Neeche "App info kholo" par tap karo',
                  ),
                  const SizedBox(height: 6),
                  _NumberedGuideRow(
                    numText: '2',
                    text: lang == 'en'
                        ? 'Tap the 3 dots (⋮) in the top right corner'
                        : 'Upar right corner mein 3 dots (⋮) dabao',
                  ),
                  const SizedBox(height: 6),
                  _NumberedGuideRow(
                    numText: '3',
                    text: lang == 'en'
                        ? 'Select "Allow restricted settings"'
                        : '"Allow restricted settings" par tap karo',
                  ),
                  const SizedBox(height: 6),
                  _NumberedGuideRow(
                    numText: '4',
                    text: lang == 'en'
                        ? 'Return here & turn on Siya Accessibility'
                        : 'Wapas aakar Siya Accessibility ON kar do',
                  ),
                  const SizedBox(height: 10),
                  _SecondaryWizardButton(
                    label: OnbStrings.openAppInfo(lang),
                    icon: Icons.settings_applications_rounded,
                    onTap: widget.bridge.openAppInfo,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        _StatusToggleCard(
          icon: Icons.assistant_rounded,
          title: lang == 'en' ? 'Default Digital Assistant' : 'Default Assistant',
          subtitle: lang == 'en'
              ? 'Launch Siya cleanly from side-button or swipe gesture'
              : 'Power/Home hold se turant Siya kholne ke liye',
          granted: assistantOk,
          actionLabel: assistantOk ? OnbStrings.allowedTag(lang) : OnbStrings.tapToAllow(lang),
          onTap: widget.bridge.setDefaultAssistant,
        ),
        const SizedBox(height: 16),
        _PrimaryWizardButton(
          label: OnbStrings.finishSetup(lang),
          enabled: canFinish,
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
    required this.actionLabel,
    required this.onTap,
    this.requiredBadge,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool granted;
  final String actionLabel;
  final VoidCallback onTap;
  final String? requiredBadge;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: _GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        highlighted: granted,
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: granted ? OnbColors.primary.withOpacity(0.28) : OnbColors.subtleFill,
                border: Border.all(
                  color: granted ? OnbColors.ice.withOpacity(0.7) : OnbColors.border,
                ),
              ),
              child: Icon(
                granted ? Icons.check_rounded : icon,
                color: granted ? OnbColors.ice : OnbColors.soft,
                size: 19,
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
                          style: OnbType.cardTitle.copyWith(fontSize: 15),
                        ),
                      ),
                      if (requiredBadge != null && !granted) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            color: OnbColors.pending.withOpacity(0.18),
                            border: Border.all(color: OnbColors.pending.withOpacity(0.55)),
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
                    style: OnbType.label.copyWith(fontSize: 12.2, color: OnbColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: granted ? OnbColors.ice.withOpacity(0.16) : OnbColors.primary.withOpacity(0.20),
                border: Border.all(
                  color: granted ? OnbColors.ice.withOpacity(0.5) : OnbColors.primary.withOpacity(0.55),
                ),
              ),
              child: Text(
                actionLabel,
                style: OnbType.label.copyWith(
                  fontSize: 12,
                  color: granted ? OnbColors.ice : OnbColors.white,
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
