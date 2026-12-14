import 'dart:async';

import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Flutter <-> Kotlin bridge.
/// Saara logic Kotlin (SiyaService, SiyaSession, PhoneController, MemoryStore) mein hai;
/// yahan sirf channel calls aur events hain.
class SiyaBridge extends ChangeNotifier {
  static const MethodChannel _method = MethodChannel('siya/engine');
  static const EventChannel _events = EventChannel('siya/events');

  /// idle | listening | processing | speaking | waiting
  String state = 'idle';
  String status = '';
  bool micMuted = false;
  final ValueNotifier<double> amp = ValueNotifier<double>(0);
  final ValueNotifier<double> enrollmentAmp = ValueNotifier<double>(0);
  final ValueNotifier<String> transcript = ValueNotifier<String>('');

  /// Active assistant name: 'SIYA' or 'KIYON'
  final ValueNotifier<String> assistantName = ValueNotifier<String>('SIYA');

  /// OSINT Search Results (image lookup, name lookup)
  final ValueNotifier<Map<String, dynamic>?> osintResult = ValueNotifier<Map<String, dynamic>?>(null);

  /// Universal Popup Data (OSINT, gallery image viewer, app in popup, web research)
  final ValueNotifier<Map<String, dynamic>?> universalPopupData = ValueNotifier<Map<String, dynamic>?>(null);

  /// Autonomous Living Companion Emotional Core State
  final ValueNotifier<Map<String, dynamic>> emotionalState = ValueNotifier<Map<String, dynamic>>({
    'attachment': 70,
    'hurt': 5,
    'anger': 0,
    'energy': 80,
    'bpm': 72,
    'glow': '#FF4D91',
  });

  /// Native se aayi error ka code (no_key, no_mic, connection...). UI dikhane ke baad null kar deta hai.
  final ValueNotifier<String?> error = ValueNotifier<String?>(null);

  /// Settings save hone par bump hota hai taaki pre-mounted SettingsScreen turant reload ho.
  final ValueNotifier<int> settingsRevision = ValueNotifier<int>(0);

  /// Onboarding Intro Film aur Setup Wizard voice cues ke events (`onb_audio`).
  final StreamController<Map<String, dynamic>> onboardingAudioEvents =
      StreamController<Map<String, dynamic>>.broadcast();

  StreamSubscription<dynamic>? _sub;
  bool _initStarted = false;

  bool get isActive => state != 'idle';

  /// Events sunna turant shuru (halka). Baaki init background mein.
  void listen() {
    _sub ??= _events.receiveBroadcastStream().listen(_onEvent, onError: (_) {});
  }

  Future<void> init() async {
    if (_initStarted) return;
    _initStarted = true;
    listen();
    try {
      await _method.invokeMethod<bool>('init');
      final s = await getSettings();
      final name = (s['assistant_name'] as String?) ?? 'Siya';
      assistantName.value = name.trim().toUpperCase();
      notifyListeners();
    } on PlatformException {
      // ignore
    }
  }

  void _onEvent(dynamic e) {
    if (e is! Map) return;
    switch (e['type']) {
      case 'state':
        state = (e['state'] as String?) ?? 'idle';
        if (state == 'idle') amp.value = 0;
        notifyListeners();
        break;
      case 'micMuted':
        micMuted = (e['muted'] as bool?) ?? false;
        notifyListeners();
        break;
      case 'status':
        status = (e['text'] as String?) ?? '';
        notifyListeners();
        break;
      case 'transcript':
      case 'caption':
        String raw = (e['text'] as String?) ?? '';
        raw = raw.replaceAll(RegExp(r'\b(Ajay|ajay)\b', caseSensitive: false), '').trim();
        transcript.value = raw;
        notifyListeners();
        break;
      case 'amp':
        amp.value = ((e['v'] as num?) ?? 0).toDouble().clamp(0.0, 1.0);
        break;
      case 'enrollment_amp':
        enrollmentAmp.value = ((e['v'] as num?) ?? 0).toDouble().clamp(0.0, 1.0);
        break;
      case 'error':
        error.value = e['code'] as String?;
        break;
      case 'osint_result':
        try {
          final m = Map<String, dynamic>.from(e);
          osintResult.value = m;
          universalPopupData.value = m;
          notifyListeners();
        } catch (_) {}
        break;
      case 'universal_popup':
        try {
          final m = Map<String, dynamic>.from(e);
          universalPopupData.value = m;
          notifyListeners();
        } catch (_) {}
        break;
      case 'emotional_state':
        try {
          emotionalState.value = Map<String, dynamic>.from(e);
          notifyListeners();
        } catch (_) {}
        break;
      case 'onb_audio':
        try {
          onboardingAudioEvents.add(Map<String, dynamic>.from(e));
        } catch (_) {}
        break;
    }
  }

  void closeUniversalPopup() {
    universalPopupData.value = null;
    osintResult.value = null;
    notifyListeners();
  }

  Future<void> showUniversalPopup(Map<String, dynamic> data) async {
    try {
      universalPopupData.value = data;
      notifyListeners();
      await _method.invokeMethod<bool>('showUniversalPopup', data);
    } on PlatformException {
      // ignore
    }
  }

  Future<void> speakHindiText(String text) async {
    try {
      await _method.invokeMethod<void>('speakHindiText', {'text': text});
    } on PlatformException {
      // ignore
    }
  }

  Future<void> stopSpeaking() async {
    try {
      await _method.invokeMethod<void>('stopSpeaking');
    } on PlatformException {
      // ignore
    }
  }

  Future<void> shareImage(String path) async {
    try {
      await _method.invokeMethod<void>('shareImage', {'path': path});
    } on PlatformException {
      // ignore
    }
  }

  Future<bool> launchAppFreeform(String pkg) async {
    try {
      return (await _method.invokeMethod<bool>('launchAppFreeform', {'package': pkg})) ?? false;
    } on PlatformException {
      return false;
    }
  }

  // ── AI Boss (Biometric Voiceprint Lock) ───────────────────
  Future<Map<String, dynamic>> getBossProfileStatus() async {
    try {
      return (await _method.invokeMapMethod<String, dynamic>('getBossProfileStatus')) ?? {};
    } on PlatformException {
      return {};
    }
  }

  Future<int> enrollBossVoiceSample() async {
    try {
      return (await _method.invokeMethod<int>('enrollBossVoiceSample')) ?? -1;
    } on PlatformException {
      return -1;
    }
  }

  Future<bool> finalizeBossEnrollment() async {
    try {
      return (await _method.invokeMethod<bool>('finalizeBossEnrollment')) ?? false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> clearBossVoiceProfile() async {
    try {
      await _method.invokeMethod<void>('clearBossVoiceProfile');
      notifyListeners();
    } on PlatformException {
      // ignore
    }
  }

  Future<void> obscuraCleanup() async {
    try {
      await _method.invokeMethod<void>('obscuraCleanup');
      osintResult.value = null;
      universalPopupData.value = null;
      notifyListeners();
    } on PlatformException {
      // ignore
    }
  }

  Future<void> toggleMic() async {
    try {
      await _method.invokeMethod<void>('toggleMic');
    } on PlatformException {
      // ignore
    }
  }

  Future<void> toggleMicMute() async {
    try {
      await _method.invokeMethod<void>('toggleMicMute');
    } on PlatformException {
      // Native session remains authoritative.
    }
  }

  Future<void> minimizeApp() async {
    try {
      await _method.invokeMethod<void>('minimizeApp');
    } on PlatformException {
      // Overlay mode is Android-only.
    }
  }

  Future<bool> consumeFirstRun() async =>
      (await _method.invokeMethod<bool>('consumeFirstRun')) ?? false;

  // ── Settings ──────────────────────────────────────────────
  Future<Map<String, dynamic>> getSettings() async =>
      (await _method.invokeMapMethod<String, dynamic>('getSettings')) ?? {};

  Future<void> saveSettings(Map<String, dynamic> s) async {
    if (s.containsKey('assistant_name')) {
      final name = (s['assistant_name'] as String?) ?? 'Siya';
      assistantName.value = name.trim().toUpperCase();
      notifyListeners();
    }
    await _method.invokeMethod<void>('saveSettings', s);
    settingsRevision.value++;
  }

  Future<Map<String, dynamic>> getStatus() async =>
      (await _method.invokeMapMethod<String, dynamic>('getStatus')) ?? {};

  Future<int> requestPermissions() async =>
      (await _method.invokeMethod<int>('requestPermissions')) ?? 0;

  Future<Map<String, String>?> pickContact() async =>
      _method.invokeMapMethod<String, String>('pickContact');

  // ── Smart Contacts & Nicknames ──────────────────────────
  Future<List<SmartContact>> getSmartContacts() async {
    final list = await _method.invokeListMethod<dynamic>('getSmartContacts');
    if (list == null) return [];
    return list.map((e) => SmartContact.fromMap(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<SmartContact?> saveSmartContact(SmartContact contact) async {
    final r = await _method.invokeMapMethod<String, dynamic>('saveSmartContact', contact.toMap());
    if (r == null) return null;
    return SmartContact.fromMap(Map<String, dynamic>.from(r));
  }

  Future<void> deleteSmartContact(String id) =>
      _method.invokeMethod<void>('deleteSmartContact', {'id': id});

  Future<bool> directCall(String number) async =>
      (await _method.invokeMethod<bool>('directCall', {'number': number})) ?? false;

  Future<void> openAccessibility() => _method.invokeMethod<void>('openAccessibility');
  Future<void> openOverlaySettings() => _method.invokeMethod<void>('openOverlaySettings');
  Future<void> requestBatteryExemption() => _method.invokeMethod<void>('requestBatteryExemption');
  Future<void> requestBatteryIgnore() => requestBatteryExemption();
  Future<void> toggleAdmin() => _method.invokeMethod<void>('toggleAdmin');
  Future<void> openSecurity() => _method.invokeMethod<void>('openSecurity');
  Future<void> setDefaultAssistant() => _method.invokeMethod<void>('setDefaultAssistant');

  // ── First-Launch Onboarding State, Native Audio & Granular Permissions ──
  Future<Map<String, dynamic>> getOnboardingState() async =>
      (await _method.invokeMapMethod<String, dynamic>('getOnboardingState')) ?? {};

  Future<void> markIntroStarted() => _method.invokeMethod<void>('markIntroStarted');
  Future<void> markIntroSeen() => _method.invokeMethod<void>('markIntroSeen');
  Future<void> markSetupDone() => _method.invokeMethod<void>('markSetupDone');
  Future<void> setOnboardingLang(String lang) =>
      _method.invokeMethod<void>('setOnboardingLang', {'lang': lang});

  Future<void> prepareIntroAudio(String lang) =>
      _method.invokeMethod<void>('onbPrepareIntro', {'lang': lang});
  Future<void> startIntroAudio(String lang) =>
      _method.invokeMethod<void>('onbStartIntro', {'lang': lang});
  Future<void> switchIntroLanguage(String lang) =>
      _method.invokeMethod<void>('onbSwitchIntroLang', {'lang': lang});
  Future<void> setIntroMuted(bool muted) =>
      _method.invokeMethod<void>('onbSetIntroMuted', {'muted': muted});
  Future<int> getIntroPositionMs() async =>
      (await _method.invokeMethod<int>('onbGetIntroPosition')) ?? 0;
  Future<void> finishIntroAudio() => _method.invokeMethod<void>('onbFinishIntro');
  Future<void> stopIntroAudio() => _method.invokeMethod<void>('onbStopAll');

  Future<void> playOnboardingCue(String cueId, String lang) =>
      _method.invokeMethod<void>('onbPlayCue', {'cueId': cueId, 'lang': lang});
  Future<void> setOnboardingCueMuted(bool muted) =>
      _method.invokeMethod<void>('onbSetCueMuted', {'muted': muted});
  Future<void> stopOnboardingCue() => _method.invokeMethod<void>('onbStopCue');
  Future<void> stopAllOnboardingAudio() => _method.invokeMethod<void>('onbStopAll');

  Future<bool> requestPermissionGroup(String group) async =>
      (await _method.invokeMethod<bool>('requestPermissionGroup', {'group': group})) ?? false;
  Future<void> openAppInfo() => _method.invokeMethod<void>('openAppInfo');
  Future<void> openNotificationSettings() =>
      _method.invokeMethod<void>('openNotificationSettings');

  // ── New: files, gallery, wallpaper, people, location, browser ──
  Future<void> openAllFilesSettings() => _method.invokeMethod<void>('openAllFilesSettings');

  /// Gallery se ek photo/video chuno; app ke andar copy hua path milta hai (cancel = null).
  Future<String?> pickMedia(String kind) =>
      _method.invokeMethod<String>('pickMedia', {'kind': kind});

  Future<List<MediaItem>> listMedia(String kind) async {
    final r = await _method.invokeListMethod<dynamic>('listMedia', {'kind': kind}) ?? const [];
    return r.map((e) => MediaItem.fromMap(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<Uint8List?> mediaThumb(String uri, String kind, {int size = 256}) =>
      _method.invokeMethod<Uint8List>('mediaThumb', {'uri': uri, 'kind': kind, 'size': size});

  Future<String?> setWallpaper({String? uri, String? path, required String kind}) =>
      _method.invokeMethod<String>('setWallpaper', {'uri': uri, 'path': path, 'kind': kind});

  Future<void> clearWallpaper() => _method.invokeMethod<void>('clearWallpaper');

  Future<List<Person>> getPeople() async {
    final r = await _method.invokeListMethod<dynamic>('getPeople') ?? const [];
    return r.map((e) => Person.fromMap(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<Person?> savePerson({String? id, required String name, required String relation, String? photo}) async {
    final r = await _method.invokeMapMethod<String, dynamic>(
        'savePerson', {'id': id, 'name': name, 'relation': relation, 'photo': photo});
    return r == null ? null : Person.fromMap(r);
  }

  Future<void> deletePerson(String id) => _method.invokeMethod<void>('deletePerson', {'id': id});

  /// Phone ki GPS location: {lat, lng, name} ya null.
  Future<Map<String, dynamic>?> getLocation() =>
      _method.invokeMapMethod<String, dynamic>('getLocation');

  /// Jagah ka naam -> {lat, lng, name} (null = nahi mili).
  Future<Map<String, dynamic>?> searchPlace(String q) =>
      _method.invokeMapMethod<String, dynamic>('searchPlace', {'q': q});

  // ── face search (gallery mein insaan ki photos) ──
  Future<void> faceSearchStart(String id, {int limit = 300}) =>
      _method.invokeMethod<void>('faceSearchStart', {'id': id, 'limit': limit});

  Future<FaceSearchStatus> faceSearchStatus(String id) async {
    final m = await _method.invokeMapMethod<String, dynamic>('faceSearchStatus', {'id': id}) ?? const {};
    final list = (m['matches'] as List?) ?? const [];
    return FaceSearchStatus(
      running: (m['running'] as bool?) ?? false,
      done: (m['done'] as int?) ?? 0,
      total: (m['total'] as int?) ?? 0,
      error: (m['error'] as String?) ?? '',
      matches: list.map((e) => MediaItem.fromMap({...Map<String, dynamic>.from(e as Map), 'kind': 'image'})).toList(),
    );
  }

  Future<void> faceSearchCancel() => _method.invokeMethod<void>('faceSearchCancel');

  Future<Uint8List?> mediaFull(String uri) => _method.invokeMethod<Uint8List>('mediaFull', {'uri': uri});

  Future<void> openNotificationAccess() => _method.invokeMethod<void>('openNotificationAccess');

  /// Launch Visible In-App Browser
  Future<bool> openBrowser([String? queryOrUrl]) async =>
      (await _method.invokeMethod<bool>(
        'openBrowser',
        queryOrUrl != null ? {'query': queryOrUrl, 'url': queryOrUrl} : null,
      )) ?? false;

  Future<Map<String, dynamic>> getSmsLedger() async =>
      (await _method.invokeMapMethod<String, dynamic>('getSmsLedger')) ?? {};

  Future<List<Map<String, dynamic>>> getCallLogs() async {
    final list = await _method.invokeListMethod<dynamic>('getCallLogs') ?? const [];
    return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> requestCallScreening() => _method.invokeMethod<void>('requestCallScreening');

  // ── AI Data / Memory ──────────────────────────────────────
  Future<MemoryData> getMemory() async {
    final r = await _method.invokeMapMethod<String, dynamic>('getMemory');
    if (r == null) return const MemoryData([], [], 0);
    final msgs = ((r['messages'] as List?) ?? const [])
        .map((e) => MemoryMsg.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
    final facts = ((r['facts'] as List?) ?? const []).map((e) => e.toString()).toList();
    return MemoryData(msgs, facts, (r['total'] as int?) ?? msgs.length);
  }

  Future<void> clearMemory() => _method.invokeMethod<void>('clearMemory');
  Future<void> copyMemory() => _method.invokeMethod<void>('copyMemory');

  Future<int> getAppVersionCode() async {
    try {
      final code = await _method.invokeMethod<int>('getAppVersionCode');
      return code ?? 1;
    } on PlatformException {
      return 1;
    } catch (_) {
      return 1;
    }
  }

  Future<bool> openUrl(String url) async {
    try {
      final ok = await _method.invokeMethod<bool>('openUrl', {'url': url});
      return ok ?? false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> getDeviceInfo() async {
    try {
      final res = await _method.invokeMapMethod<String, dynamic>('getDeviceInfo');
      return res ?? {};
    } on PlatformException {
      return {};
    } catch (_) {
      return {};
    }
  }

  Future<String> getCacheDir() async {
    try {
      final dir = await _method.invokeMethod<String>('getCacheDir');
      return dir ?? '';
    } on PlatformException {
      return '';
    } catch (_) {
      return '';
    }
  }

  Future<bool> installApk(String path) async {
    try {
      final ok = await _method.invokeMethod<bool>('installApk', {'path': path});
      return ok ?? false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    onboardingAudioEvents.close();
    amp.dispose();
    transcript.dispose();
    error.dispose();
    settingsRevision.dispose();
    super.dispose();
  }
}

class MemoryMsg {
  MemoryMsg({required this.time, required this.role, required this.text, required this.day, required this.clock});

  factory MemoryMsg.fromMap(Map<String, dynamic> m) => MemoryMsg(
        time: (m['time'] as num?)?.toInt() ?? 0,
        role: (m['role'] as String?) ?? 'user',
        text: (m['text'] as String?) ?? '',
        day: (m['day'] as String?) ?? '',
        clock: (m['clock'] as String?) ?? '',
      );

  final int time;
  final String role;
  final String text;
  final String day;
  final String clock;

  bool get isUser => role == 'user';
}

class MemoryData {
  const MemoryData(this.messages, this.facts, this.total);
  final List<MemoryMsg> messages;
  final List<String> facts;
  final int total;
}

class MediaItem {
  MediaItem({required this.uri, required this.name, required this.kind});

  factory MediaItem.fromMap(Map<String, dynamic> m) => MediaItem(
        uri: (m['uri'] as String?) ?? '',
        name: (m['name'] as String?) ?? '',
        kind: (m['kind'] as String?) ?? 'image',
      );

  final String uri;
  final String name;
  final String kind;
}

class Person {
  Person({required this.id, required this.name, required this.relation, required this.photo});

  factory Person.fromMap(Map<String, dynamic> m) => Person(
        id: (m['id'] as String?) ?? '',
        name: (m['name'] as String?) ?? '',
        relation: (m['relation'] as String?) ?? 'family',
        photo: (m['photo'] as String?) ?? '',
      );

  final String id;
  final String name;
  final String relation;
  final String photo;
}

class FaceSearchStatus {
  FaceSearchStatus({required this.running, required this.done, required this.total, required this.error, required this.matches});

  final bool running;
  final int done;
  final int total;
  final String error;
  final List<MediaItem> matches;
}

class SmartContact {
  SmartContact({
    required this.id,
    required this.name,
    required this.number,
    this.aliases = const [],
  });

  factory SmartContact.fromMap(Map<String, dynamic> m) {
    final aliasesRaw = m['aliases'];
    List<String> parsedAliases = [];
    if (aliasesRaw is List) {
      parsedAliases = aliasesRaw.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
    }
    return SmartContact(
      id: (m['id'] as String?) ?? '',
      name: (m['name'] as String?) ?? '',
      number: (m['number'] as String?) ?? '',
      aliases: parsedAliases,
    );
  }

  final String id;
  final String name;
  final String number;
  final List<String> aliases;

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'number': number,
        'aliases': aliases,
      };

  SmartContact copyWith({
    String? id,
    String? name,
    String? number,
    List<String>? aliases,
  }) {
    return SmartContact(
      id: id ?? this.id,
      name: name ?? this.name,
      number: number ?? this.number,
      aliases: aliases ?? this.aliases,
    );
  }
}

