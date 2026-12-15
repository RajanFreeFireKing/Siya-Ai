package com.siya.ai.ui.main

import android.Manifest
import android.app.Activity
import android.app.NotificationManager
import android.app.admin.DevicePolicyManager
import android.content.ClipData
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.provider.ContactsContract
import android.provider.Settings
import android.view.WindowManager
import android.widget.Toast
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import com.siya.ai.core.FileTools
import com.siya.ai.core.MediaTools
import com.siya.ai.core.PhoneController
import com.siya.ai.data.FaceSearch
import com.siya.ai.data.LocationHelper
import com.siya.ai.data.MediaHelper
import com.siya.ai.data.PeopleStore
import com.siya.ai.memory.MemoryStore
import com.siya.ai.service.PorcupineWakeEngine
import com.siya.ai.security.BiometricManager
import com.siya.ai.security.SecuritySettingsActivity
import com.siya.ai.service.AccessibilityHelperService
import com.siya.ai.service.CallMonitorService
import com.siya.ai.service.SiyaDeviceAdminReceiver
import com.siya.ai.service.SiyaNotificationListener
import com.siya.ai.service.SiyaService
import com.siya.ai.utils.OnboardingAudioController
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Flutter UI host. Yahan sirf bridge hai: logic SiyaService / SiyaSession / PhoneController / MemoryStore mein hai.
 * MethodChannel "siya/engine", EventChannel "siya/events".
 */
class MainActivity : FlutterFragmentActivity() {

    private val ui = Handler(Looper.getMainLooper())
    private var pendingContact: MethodChannel.Result? = null
    private var pendingPermissions: MethodChannel.Result? = null
    private var pendingPermissionList: MethodChannel.Result? = null
    private var lastPermRequestAtMs: Long = 0L
    private var lastRequestedPermissions: List<String> = emptyList()
    private var assistantRoleLaunchedAtMs: Long = 0L
    private var hindiTts: com.siya.ai.utils.FemaleHindiTts? = null

    private val assistantRoleLauncher = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        val elapsed = SystemClock.elapsedRealtime() - assistantRoleLaunchedAtMs
        if (!isDefaultAssistant() && result.resultCode != Activity.RESULT_OK && elapsed < 1200L) {
            openAssistantSettingsPageFallback()
        }
    }

    private val onboardingAudio by lazy {
        OnboardingAudioController(this) { payload ->
            ui.post { SiyaService.eventSink?.invoke(payload) }
        }
    }

    private val prefs by lazy { getSharedPreferences("siya_prefs", Context.MODE_PRIVATE) }
    private val adminComponent by lazy { ComponentName(this, SiyaDeviceAdminReceiver::class.java) }
    private val dpm by lazy { getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager }

    private val contactPicker = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        val pending = pendingContact
        pendingContact = null
        val uri = result.data?.data
        if (result.resultCode != Activity.RESULT_OK || uri == null) { pending?.success(null); return@registerForActivityResult }
        var out: Map<String, String>? = null
        contentResolver.query(uri, null, null, null, null)?.use { c ->
            if (c.moveToFirst()) {
                val n = c.getColumnIndex(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME)
                val p = c.getColumnIndex(ContactsContract.CommonDataKinds.Phone.NUMBER)
                out = mapOf(
                    "name" to (if (n >= 0) c.getString(n) ?: "" else ""),
                    "number" to (if (p >= 0) (c.getString(p) ?: "").replace(" ", "") else "")
                )
            }
        }
        pending?.success(out)
    }

    private var pendingPick: MethodChannel.Result? = null
    private val mediaPicker = registerForActivityResult(ActivityResultContracts.GetContent()) { uri ->
        val r = pendingPick
        pendingPick = null
        if (uri == null) { r?.success(null); return@registerForActivityResult }
        Thread {
            val path = MediaHelper.copyIn(this, uri.toString(), "picked", "pick_${System.currentTimeMillis()}")
            ui.post { r?.success(path) }
        }.start()
    }

    private val allPermissions: Array<String> by lazy {
        val l = arrayListOf(
            Manifest.permission.RECORD_AUDIO, Manifest.permission.READ_CONTACTS,
            Manifest.permission.WRITE_CONTACTS, Manifest.permission.READ_PHONE_STATE,
            Manifest.permission.READ_CALL_LOG, Manifest.permission.CALL_PHONE,
            Manifest.permission.SEND_SMS, Manifest.permission.ANSWER_PHONE_CALLS,
            Manifest.permission.CAMERA, Manifest.permission.MODIFY_AUDIO_SETTINGS
        )
        l.add(Manifest.permission.ACCESS_FINE_LOCATION); l.add(Manifest.permission.ACCESS_COARSE_LOCATION)
        l.add(Manifest.permission.RECEIVE_SMS); l.add(Manifest.permission.READ_SMS)   // UPI kharcha ledger
        if (Build.VERSION.SDK_INT >= 31) l.add(Manifest.permission.BLUETOOTH_CONNECT)   // Bluetooth headset se command ke liye
        if (Build.VERSION.SDK_INT >= 33) {
            l.add(0, Manifest.permission.POST_NOTIFICATIONS)
            l.add(Manifest.permission.READ_MEDIA_IMAGES); l.add(Manifest.permission.READ_MEDIA_VIDEO)
        } else l.add(Manifest.permission.READ_EXTERNAL_STORAGE)
        l.toTypedArray()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true); setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        }
    }

    /** Screen tabhi on rakho jab AI chal rahi ho (aur setting ON ho); AI band to normal screen timeout. */
    private fun applyKeepAwake(state: String) {
        val on = state != "idle" && prefs.getBoolean("keep_screen_on", true)
        runOnUiThread {
            if (on) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }

    override fun onResume() {
        super.onResume()
        SiyaService.appVisible = true
        SiyaService.stateHook = { applyKeepAwake(it) }
        applyKeepAwake(SiyaService.lastState)
        onboardingAudio.onActivityResumed()
        // App khula hai: background "Hello Siya" mic chhod de (baar-baar khulna-band hona band)
        if (SiyaService.instance != null) SiyaService.send(this, SiyaService.ACTION_SYNC)
    }

    override fun onPause() {
        SiyaService.appVisible = false
        SiyaService.stateHook = null
        onboardingAudio.onActivityPaused()
        if (prefs.getBoolean("wake_word_enabled", false) || SiyaService.instance != null)
            SiyaService.send(this, SiyaService.ACTION_SYNC)
        super.onPause()
    }

    override fun onDestroy() {
        onboardingAudio.release()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        EventChannel(messenger, "siya/events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                SiyaService.eventSink = { m -> events?.success(m) }
                events?.success(mapOf("type" to "state", "state" to SiyaService.lastState))
                events?.success(mapOf("type" to "micMuted", "muted" to (SiyaService.instance?.isMicMuted() ?: false)))
            }
            override fun onCancel(arguments: Any?) { SiyaService.eventSink = null }
        })

        MethodChannel(messenger, "siya/engine").setMethodCallHandler { call, result ->
            when (call.method) {
                "init" -> initApp(result)
                "consumeFirstRun" -> {
                    val first = !prefs.getBoolean("first_run_done", false)
                    if (first) prefs.edit().putBoolean("first_run_done", true).apply()
                    result.success(first)
                }
                "toggleMic" -> { toggleMic(); result.success(null) }
                "toggleMicMute" -> {
                    if (SiyaService.instance?.isSessionActive() == true) {
                        SiyaService.send(this, SiyaService.ACTION_TOGGLE_MIC_MUTE)
                    } else {
                        SiyaService.send(this, SiyaService.ACTION_START, "app")
                    }
                    result.success(null)
                }
                "minimizeApp" -> {
                    if (Settings.canDrawOverlays(this)) {
                        SiyaService.send(this, SiyaService.ACTION_SHOW_OVERLAY, "app")
                    }
                    moveTaskToBack(true)
                    result.success(null)
                }
                "obscuraCleanup" -> {
                    com.siya.ai.browser.ObscuraMobileEngine.cleanup()
                    result.success(null)
                }
                "openBrowser" -> {
                    val query = call.argument<String>("query") ?: call.argument<String>("url") ?: ""
                    if (Settings.canDrawOverlays(this)) {
                        com.siya.ai.ui.widget.UniversalFloatingWindow.showBrowser(this, query)
                    } else {
                        val intent = Intent(this, com.siya.ai.browser.BrowserActivity::class.java).apply {
                            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                            putExtra("query_or_url", query)
                        }
                        startActivity(intent)
                    }
                    result.success(true)
                }
                "getBossProfileStatus" -> {
                    val engine = com.siya.ai.audio.SpeakerRecognitionEngine.getInstance(this)
                    result.success(mapOf(
                        "enrolled" to engine.isBossEnrolled(),
                        "sampleCount" to engine.getEnrolledSampleCount(),
                        "threshold" to com.siya.ai.audio.SpeakerRecognitionEngine.BOSS_MATCH_THRESHOLD
                    ))
                }
                "enrollBossVoiceSample" -> {
                    Thread {
                        val count = recordAndEnrollBossSample()
                        ui.post { result.success(count) }
                    }.start()
                }
                "finalizeBossEnrollment" -> {
                    val ok = com.siya.ai.audio.SpeakerRecognitionEngine.getInstance(this).finalizeEnrollment()
                    result.success(ok)
                }
                "clearBossVoiceProfile" -> {
                    com.siya.ai.audio.SpeakerRecognitionEngine.getInstance(this).clearBossProfile()
                    result.success(null)
                }
                "speakHindiText" -> {
                    val text = call.argument<String>("text") ?: ""
                    if (text.isNotBlank()) {
                        if (hindiTts == null) {
                            hindiTts = com.siya.ai.utils.FemaleHindiTts(this) { ready ->
                                if (ready) hindiTts?.speak(text)
                            }
                        } else {
                            hindiTts?.speak(text)
                        }
                    }
                    result.success(null)
                }
                "stopSpeaking" -> {
                    hindiTts?.stop()
                    result.success(null)
                }
                "showUniversalPopup" -> {
                    val m = call.arguments as? Map<String, Any?> ?: emptyMap()
                    val type = (m["type"] ?: m["popup_type"] ?: "web").toString()
                    val title = (m["title"] ?: "Siya Smart Popup").toString()
                    val content = (m["content"] ?: m["summary"] ?: "").toString()
                    val mediaUrl = (m["media_url"] ?: m["imagePath"] ?: m["image_path"] ?: m["url"] ?: "").toString()
                    val actionData = (m["action_data"] ?: m["package"] ?: m["packageName"] ?: "").toString()
                    val map = mapOf(
                        "type" to "universal_popup",
                        "popup_type" to type,
                        "title" to title,
                        "summary" to content,
                        "content" to content,
                        "media_url" to mediaUrl,
                        "imageUrl" to mediaUrl,
                        "imagePath" to mediaUrl,
                        "action_data" to actionData,
                        "package" to actionData
                    )
                    SiyaService.eventSink?.invoke(map)
                    result.success(true)
                }
                "launchAppFreeform" -> {
                    val pkg = call.argument<String>("package") ?: ""
                    val success = launchFreeformApp(pkg)
                    result.success(success)
                }
                "shareImage" -> {
                    val path = call.argument<String>("path") ?: ""
                    shareImagePath(path)
                    result.success(null)
                }
                "getSettings" -> result.success(readSettings())
                "saveSettings" -> {
                    @Suppress("UNCHECKED_CAST")
                    val m = call.arguments as Map<String, Any?>
                    saveSettings(m)
                    if (m.keys.any { it in reloadKeys }) SiyaService.instance?.reloadSession()
                    if (("wake_word_enabled" in m || "picovoice_key" in m) && (prefs.getBoolean("wake_word_enabled", false) || SiyaService.instance != null))
                        SiyaService.send(this, SiyaService.ACTION_SYNC)
                    if ("call_detect_enabled" in m) applyCallDetect()
                    if ("ghost_mode" in m) com.siya.ai.core.GhostMode.apply(this)
                    if ("game_hud" in m) { if (prefs.getBoolean("game_hud", false)) com.siya.ai.service.GameHud.show(this) else com.siya.ai.service.GameHud.hide() }
                    if (m["call_screener"] == true) requestCallScreeningRole()
                    result.success(null)
                }
                "faceSearchStart" -> {
                    FaceSearch.start(this, call.argument<String>("id") ?: "", call.argument<Int>("limit") ?: 300)
                    result.success(null)
                }
                "faceSearchStatus" -> result.success(FaceSearch.status(this, call.argument<String>("id") ?: ""))
                "faceSearchCancel" -> { FaceSearch.cancel(); result.success(null) }
                "mediaFull" -> {
                    val uri = call.argument<String>("uri") ?: ""
                    Thread { val b = MediaHelper.full(this, uri); ui.post { result.success(b) } }.start()
                }
                "openNotificationAccess" -> {
                    try { startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) {}
                    result.success(null)
                }
                "openAllFilesSettings" -> { openAllFiles(); result.success(null) }
                "pickMedia" -> {
                    pendingPick = result
                    mediaPicker.launch(if (call.argument<String>("kind") == "video") "video/*" else "image/*")
                }
                "listMedia" -> {
                    val kind = call.argument<String>("kind") ?: "image"
                    Thread { val l = MediaHelper.list(this, kind); ui.post { result.success(l) } }.start()
                }
                "mediaThumb" -> {
                    val uri = call.argument<String>("uri") ?: ""
                    val kind = call.argument<String>("kind") ?: "image"
                    val size = call.argument<Int>("size") ?: 256
                    Thread { val b = MediaHelper.thumbnail(this, uri, kind, size); ui.post { result.success(b) } }.start()
                }
                "setWallpaper" -> {
                    val uri = call.argument<String>("uri")
                    val path = call.argument<String>("path")
                    val kind = call.argument<String>("kind") ?: "image"
                    Thread {
                        val out = when {
                            uri != null -> MediaHelper.copyIn(this, uri, "wallpaper", "wall_${System.currentTimeMillis()}")
                            path != null -> MediaHelper.copyIn(this, Uri.fromFile(java.io.File(path)).toString(), "wallpaper", "wall_${System.currentTimeMillis()}")
                            else -> null
                        }
                        if (out != null) {
                            // purani wallpaper files hata do
                            java.io.File(filesDir, "wallpaper").listFiles()?.filter { it.absolutePath != out }?.forEach { it.delete() }
                            prefs.edit().putString("wallpaper_type", kind).putString("wallpaper_path", out).apply()
                        }
                        ui.post { result.success(out) }
                    }.start()
                }
                "clearWallpaper" -> {
                    java.io.File(filesDir, "wallpaper").listFiles()?.forEach { it.delete() }
                    prefs.edit().putString("wallpaper_type", "none").putString("wallpaper_path", "").apply()
                    result.success(null)
                }
                "getPeople" -> result.success(PeopleStore.toUi(this))
                "savePerson" -> {
                    val photo = call.argument<String>("photo")
                    val p = PeopleStore.save(this, call.argument<String>("id"), call.argument<String>("name") ?: "",
                        call.argument<String>("relation") ?: "family", photo)
                    if (!photo.isNullOrBlank() && photo.startsWith(java.io.File(filesDir, "picked").absolutePath)) java.io.File(photo).delete()
                    SiyaService.instance?.reloadSession()
                    result.success(mapOf("id" to p.id, "name" to p.name, "relation" to p.relation, "photo" to p.photo))
                }
                "deletePerson" -> { PeopleStore.delete(this, call.argument<String>("id") ?: ""); SiyaService.instance?.reloadSession(); result.success(null) }
                "getLocation" -> Thread {
                    val l = LocationHelper.device(this)
                    val m: Map<String, Any?>? = l?.let {
                        mapOf("lat" to it.latitude, "lng" to it.longitude, "name" to LocationHelper.placeName(this, it.latitude, it.longitude))
                    }
                    ui.post { result.success(m) }
                }.start()
                "searchPlace" -> {
                    val q = call.argument<String>("q") ?: ""
                    Thread { val m = LocationHelper.search(this, q); ui.post { result.success(m) } }.start()
                }
                "openBrowser" -> {
                    val url = call.argument<String>("url") ?: "https://www.google.com"
                    Thread { com.siya.ai.browser.ObscuraMobileEngine.open(this, url); ui.post { result.success(true) } }.start()
                }
                "getSmsLedger" -> Thread {
                    val data = com.siya.ai.data.SmsLedger.getLedgerData(this)
                    ui.post {
                        result.success(data)
                    }
                }.start()
                "getCallLogs" -> Thread {
                    val list = ArrayList<Map<String, Any>>()
                    if (ContextCompat.checkSelfPermission(this, Manifest.permission.READ_CALL_LOG) == PackageManager.PERMISSION_GRANTED) {
                        try {
                            contentResolver.query(
                                android.provider.CallLog.Calls.CONTENT_URI,
                                arrayOf(
                                    android.provider.CallLog.Calls.CACHED_NAME,
                                    android.provider.CallLog.Calls.NUMBER,
                                    android.provider.CallLog.Calls.DATE,
                                    android.provider.CallLog.Calls.DURATION,
                                    android.provider.CallLog.Calls.TYPE
                                ),
                                null, null, "${android.provider.CallLog.Calls.DATE} DESC LIMIT 40"
                            )?.use { c ->
                                while (c.moveToNext()) {
                                    list.add(mapOf(
                                        "name" to (c.getString(0) ?: ""),
                                        "number" to (c.getString(1) ?: ""),
                                        "date" to c.getLong(2),
                                        "duration" to c.getLong(3),
                                        "type" to c.getInt(4)
                                    ))
                                }
                            }
                        } catch (_: Exception) {}
                    }
                    ui.post { result.success(list) }
                }.start()
                "getStatus" -> result.success(readStatus())
                "requestPermissions" -> requestAllPermissions(result)
                "openAccessibility" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    } catch (_: Exception) {
                        try { startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) {}
                    }
                    result.success(null)
                }
                "openOverlaySettings" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    } catch (_: Exception) {
                        try { startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) } catch (_: Exception) {}
                    }
                    result.success(null)
                }
                "requestBatteryExemption" -> { requestBatteryExemption(); result.success(null) }
                "toggleAdmin" -> { toggleAdmin(); result.success(null) }
                "requestCallScreening" -> { requestCallScreeningRole(); result.success(null) }
                "openUsageAccess" -> { try { startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)) } catch (_: Exception) {}; result.success(null) }
                "openSecurity" -> { startActivity(Intent(this, SecuritySettingsActivity::class.java)); result.success(null) }
                "setDefaultAssistant" -> { openAssistantSettings(); result.success(null) }
                "pickContact" -> {
                    pendingContact = result
                    contactPicker.launch(Intent(Intent.ACTION_PICK, ContactsContract.CommonDataKinds.Phone.CONTENT_URI))
                }
                // ── Smart Contacts & Nickname Caller ──
                "getSmartContacts" -> Thread {
                    val list = com.siya.ai.data.SmartContactsStore.list(this)
                    ui.post { result.success(list) }
                }.start()
                "saveSmartContact" -> Thread {
                    val id = call.argument<String>("id")
                    val name = call.argument<String>("name") ?: ""
                    val number = call.argument<String>("number") ?: ""
                    val aliases = call.argument<List<String>>("aliases") ?: emptyList()
                    val saved = com.siya.ai.data.SmartContactsStore.save(this, id, name, number, aliases)
                    ui.post { result.success(saved) }
                }.start()
                "deleteSmartContact" -> Thread {
                    val id = call.argument<String>("id") ?: ""
                    com.siya.ai.data.SmartContactsStore.delete(this, id)
                    ui.post { result.success(null) }
                }.start()
                "directCall" -> {
                    val number = call.argument<String>("number") ?: ""
                    val ok = PhoneController.directCall(this, number)
                    result.success(ok)
                }
                // ── AI Data / Memory ──
                "getMemory" -> Thread {
                    val l = MemoryStore.toUiList(this)
                    val f = MemoryStore.factList(this)
                    ui.post { result.success(mapOf("messages" to l, "facts" to f, "total" to MemoryStore.count(this))) }
                }.start()
                "clearMemory" -> { MemoryStore.clearAll(this); result.success(null) }
                "copyMemory" -> {
                    val cm = getSystemService(Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
                    cm.setPrimaryClip(ClipData.newPlainText("Siya chat", MemoryStore.exportText(this)))
                    result.success(null)
                }
                "getAppVersionCode" -> {
                    try {
                        val pInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            packageManager.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(0))
                        } else {
                            @Suppress("DEPRECATION")
                            packageManager.getPackageInfo(packageName, 0)
                        }
                        val vCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            pInfo.longVersionCode
                        } else {
                            @Suppress("DEPRECATION")
                            pInfo.versionCode.toLong()
                        }
                        result.success(vCode.toInt())
                    } catch (e: Exception) {
                        result.success(1)
                    }
                }
                "openUrl" -> {
                    val u = call.argument<String>("url") ?: ""
                    try {
                        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(u)).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "getDeviceInfo" -> {
                    try {
                        val androidId = Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID) ?: ""
                        val deviceId = if (androidId.isNotBlank()) androidId else {
                            val saved = prefs.getString("unique_device_uuid", null)
                            if (!saved.isNullOrBlank()) saved else {
                                val newUuid = java.util.UUID.randomUUID().toString().replace("-", "")
                                prefs.edit().putString("unique_device_uuid", newUuid).apply()
                                newUuid
                            }
                        }
                        val rawMan = Build.MANUFACTURER.orEmpty()
                        val manufacturer = if (rawMan.isNotEmpty()) rawMan.substring(0, 1).uppercase() + rawMan.substring(1) else "Android"
                        val model = Build.MODEL.orEmpty()
                        val rawBrand = Build.BRAND.orEmpty()
                        val brand = if (rawBrand.isNotEmpty()) rawBrand.substring(0, 1).uppercase() + rawBrand.substring(1) else manufacturer
                        val deviceName = if (model.startsWith(manufacturer, ignoreCase = true)) model else "$manufacturer $model"
                        val deviceModel = "$deviceName ($brand / ${Build.DEVICE})"
                        val androidRelease = Build.VERSION.RELEASE.orEmpty()
                        val sdkInt = Build.VERSION.SDK_INT
                        val buildDisplay = Build.DISPLAY.orEmpty()
                        val androidVersion = "Android $androidRelease (API $sdkInt)"

                        val pInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            packageManager.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(0))
                        } else {
                            @Suppress("DEPRECATION")
                            packageManager.getPackageInfo(packageName, 0)
                        }
                        val vCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                            pInfo.longVersionCode.toInt()
                        } else {
                            @Suppress("DEPRECATION")
                            pInfo.versionCode
                        }

                        result.success(mapOf(
                            "device_id" to deviceId,
                            "device_name" to deviceName,
                            "device_model" to deviceModel,
                            "manufacturer" to manufacturer,
                            "model" to model,
                            "brand" to brand,
                            "android_version" to androidVersion,
                            "android_release" to androidRelease,
                            "sdk_int" to sdkInt,
                            "build_display" to buildDisplay,
                            "app_version_code" to vCode
                        ))
                    } catch (e: Exception) {
                        result.error("DEVICE_INFO_ERROR", e.message, null)
                    }
                }
                "getCacheDir" -> {
                    result.success(cacheDir.absolutePath)
                }
                "installApk" -> {
                    val path = call.argument<String>("path") ?: ""
                    val file = java.io.File(path)
                    if (!file.exists()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            if (!packageManager.canRequestPackageInstalls()) {
                                try {
                                    startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")).apply {
                                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                    })
                                } catch (_: Exception) {}
                            }
                        }
                        val apkUri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
                        val intent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(apkUri, "application/vnd.android.package-archive")
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                // ── Onboarding State, Audio Choreography & Targeted Permissions ──
                "getOnboardingState" -> {
                    val apiKey = prefs.getString("api_key", "") ?: ""
                    val introSeen = prefs.getBoolean("intro_seen", false)
                    val setupDone = prefs.getBoolean("setup_done", false)
                    val introStarted = prefs.getBoolean("intro_started", false)
                    val firstRunDone = prefs.getBoolean("first_run_done", false)
                    val onbLang = prefs.getString("onb_lang", "hi") ?: "hi"
                    val needsOnboarding = (!setupDone && !(firstRunDone && apiKey.isNotBlank()))
                    result.success(mapOf(
                        "needs_onboarding" to needsOnboarding,
                        "intro_seen" to introSeen,
                        "setup_done" to setupDone,
                        "intro_started" to introStarted,
                        "has_api_key" to apiKey.isNotBlank(),
                        "api_key" to apiKey,
                        "lang" to onbLang
                    ))
                }
                "markIntroStarted" -> {
                    prefs.edit().putBoolean("intro_started", true).apply()
                    result.success(null)
                }
                "markIntroSeen" -> {
                    prefs.edit().putBoolean("intro_seen", true).putBoolean("intro_started", true).apply()
                    result.success(null)
                }
                "markSetupDone" -> {
                    prefs.edit()
                        .putBoolean("setup_done", true)
                        .putBoolean("first_run_done", true)
                        .putBoolean("intro_seen", true)
                        .putBoolean("intro_started", true)
                        .apply()
                    result.success(null)
                }
                "setOnboardingLang" -> {
                    val lang = if (call.argument<String>("lang") == "en") "en" else "hi"
                    prefs.edit().putString("onb_lang", lang).apply()
                    result.success(null)
                }
                "onbPrepareIntro" -> {
                    onboardingAudio.prepareIntro(call.argument<String>("lang"))
                    result.success(null)
                }
                "onbStartIntro" -> {
                    onboardingAudio.startIntro(call.argument<String>("lang"))
                    result.success(null)
                }
                "onbSwitchIntroLang" -> {
                    onboardingAudio.switchIntroLanguage(call.argument<String>("lang"))
                    result.success(null)
                }
                "onbSetIntroMuted" -> {
                    onboardingAudio.setIntroMuted(call.argument<Boolean>("muted") == true)
                    result.success(null)
                }
                "onbGetIntroPosition" -> {
                    result.success(onboardingAudio.getIntroPositionMs())
                }
                "onbFinishIntro" -> {
                    onboardingAudio.finishIntro()
                    result.success(null)
                }
                "onbPlayCue" -> {
                    val cueId = call.argument<String>("cueId") ?: ""
                    val lang = call.argument<String>("lang")
                    onboardingAudio.playCue(cueId, lang)
                    result.success(null)
                }
                "onbSetCueMuted" -> {
                    onboardingAudio.setCueMuted(call.argument<Boolean>("muted") == true)
                    result.success(null)
                }
                "onbStopCue" -> {
                    onboardingAudio.stopCue()
                    result.success(null)
                }
                "onbStopAll" -> {
                    onboardingAudio.stopAll()
                    result.success(null)
                }
                "requestPermissionGroup" -> {
                    val group = call.argument<String>("group") ?: "all"
                    requestPermissionGroup(group, result)
                }
                "openAppInfo" -> {
                    try {
                        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
                    } catch (_: Exception) {}
                    result.success(null)
                }
                "openNotificationSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                            putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        }
                        startActivity(intent)
                    } catch (_: Exception) {
                        try {
                            startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
                        } catch (_: Exception) {}
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    // ── App start (halka - UI pehle dikhta hai) ──────────────────────────
    private fun initApp(result: MethodChannel.Result) {
        var answered = false
        fun begin() {
            if (answered) return
            answered = true
            // Bhari cheezein UI ke baad, alag thread par
            Thread {
                // Call detect hamesha user ki marzi se: purane update se ON reh gaya ho to ek baar OFF kar do
                try {
                    if (!prefs.getBoolean("call_detect_reset_v3", false)) {
                        prefs.edit().putBoolean("call_detect_enabled", false).putBoolean("call_detect_reset_v3", true).apply()
                    }
                    if (!prefs.getBoolean("call_detect_enabled", false)) stopService(Intent(this, CallMonitorService::class.java))
                } catch (_: Exception) {}
                try {
                    if (prefs.getBoolean("call_detect_enabled", false) &&
                        ContextCompat.checkSelfPermission(this, Manifest.permission.READ_PHONE_STATE) == PackageManager.PERMISSION_GRANTED)
                        ContextCompat.startForegroundService(this, Intent(this, CallMonitorService::class.java))
                } catch (_: Exception) {}
                if (prefs.getBoolean("wake_word_enabled", false)) SiyaService.send(this, SiyaService.ACTION_SYNC)
            }.start()
            result.success(true)
        }
        BiometricManager.authenticate(this,
            onSuccess = { begin() },
            onError = { msg: String ->
                Toast.makeText(this, "Auth failed: $msg", Toast.LENGTH_LONG).show()
                if (!answered) { answered = true; result.success(false) }
            },
            onFallback = { begin() }
        )
    }

    private fun toggleMic() {
        Thread {
            if (!SiyaService.hasMic(this)) {
                ui.post { requestAllPermissions(null) }
                return@Thread
            }
            val svc = SiyaService.instance
            if (svc != null && svc.isSessionActive()) SiyaService.send(this, SiyaService.ACTION_STOP)
            else SiyaService.send(this, SiyaService.ACTION_START, "app")
        }.start()
    }

    // ── Permissions ─────────────────────────────────────────────────────
    private fun missingCount() = allPermissions.count {
        ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED
    }

    private fun requestAllPermissions(result: MethodChannel.Result?) {
        val missing = allPermissions.filter { ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED }
        if (missing.isEmpty()) { result?.success(0); return }
        pendingPermissions = result
        ActivityCompat.requestPermissions(this, missing.toTypedArray(), 200)
    }

    private fun permissionsForGroup(group: String): List<String> = when (group) {
        "all" -> allPermissions.toList()
        "mic" -> listOf(Manifest.permission.RECORD_AUDIO)
        "notifications" -> if (Build.VERSION.SDK_INT >= 33) listOf(Manifest.permission.POST_NOTIFICATIONS) else emptyList()
        "camera" -> listOf(Manifest.permission.CAMERA)
        "phone" -> listOf(
            Manifest.permission.READ_CONTACTS,
            Manifest.permission.WRITE_CONTACTS,
            Manifest.permission.CALL_PHONE,
            Manifest.permission.READ_PHONE_STATE,
            Manifest.permission.READ_CALL_LOG,
            Manifest.permission.ANSWER_PHONE_CALLS
        )
        "call_phone" -> listOf(Manifest.permission.CALL_PHONE, Manifest.permission.READ_PHONE_STATE)
        "contacts" -> listOf(Manifest.permission.READ_CONTACTS, Manifest.permission.WRITE_CONTACTS)
        "sms" -> listOf(Manifest.permission.SEND_SMS, Manifest.permission.RECEIVE_SMS, Manifest.permission.READ_SMS)
        "location" -> listOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION)
        "media" -> if (Build.VERSION.SDK_INT >= 33) {
            listOf(Manifest.permission.READ_MEDIA_IMAGES, Manifest.permission.READ_MEDIA_VIDEO)
        } else {
            listOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        }
        "answer_calls" -> listOf(
            Manifest.permission.ANSWER_PHONE_CALLS,
            Manifest.permission.READ_CALL_LOG,
            Manifest.permission.READ_PHONE_STATE
        )
        "bluetooth" -> if (Build.VERSION.SDK_INT >= 31) listOf(Manifest.permission.BLUETOOTH_CONNECT) else emptyList()
        else -> emptyList()
    }

    private fun requestPermissionGroup(group: String, result: MethodChannel.Result) {
        if (group == "notifications" && Build.VERSION.SDK_INT < 33) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (!nm.areNotificationsEnabled()) {
                try {
                    startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName))
                } catch (_: Exception) {}
                result.success(false)
                return
            }
            result.success(true)
            return
        }
        val missing = permissionsForGroup(group).filter {
            ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED
        }
        if (missing.isEmpty()) {
            result.success(true)
            return
        }
        pendingPermissionList?.success(false)
        pendingPermissionList = result
        lastPermRequestAtMs = SystemClock.elapsedRealtime()
        lastRequestedPermissions = missing
        ActivityCompat.requestPermissions(this, missing.toTypedArray(), 202)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 200) {
            pendingPermissions?.success(missingCount())
            pendingPermissions = null
            applyCallDetect()
        } else if (requestCode == 202) {
            val elapsed = SystemClock.elapsedRealtime() - lastPermRequestAtMs
            val stillDenied = lastRequestedPermissions.filter {
                ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED
            }
            val blockedBySystem = stillDenied.isNotEmpty() &&
                elapsed < 450L &&
                stillDenied.none { ActivityCompat.shouldShowRequestPermissionRationale(this, it) }
            if (blockedBySystem) {
                try {
                    startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    Toast.makeText(this, "Permissions me jaake Allow karo", Toast.LENGTH_LONG).show()
                } catch (_: Exception) {}
            }
            pendingPermissionList?.success(stillDenied.isEmpty())
            pendingPermissionList = null
            lastRequestedPermissions = emptyList()
            applyCallDetect()
        }
    }

    private fun requestBatteryExemption() {
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        if (pm.isIgnoringBatteryOptimizations(packageName)) {
            Toast.makeText(this, "Battery optimization pehle se off hai", Toast.LENGTH_SHORT).show(); return
        }
        try {
            startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName")))
        } catch (_: Exception) {
            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
        }
    }

    // ── Settings ────────────────────────────────────────────────────────
    private val defaults: Map<String, Any> = mapOf(
        "api_key" to "", "user_name" to "Sir", "prime_name" to "", "prime_number" to "",
        "assistant_name" to "Siya", "assistant_gender" to "female",
        "personality_mode" to "love", "selected_personality" to "love", "live_voice" to "Aoede",
        "memory_enabled" to true, "wake_word_enabled" to false,
        "call_detect_enabled" to false,          // call detect default BAND (privacy)
        "keep_screen_on" to true, "ai_browser_enabled" to false,
        "voice_focus" to "normal", "picovoice_key" to "",
        "wallpaper_type" to "none", "wallpaper_path" to "", "wallpaper_sound" to false, "wallpaper_dim" to 0.35,
        "loc_mode" to "device", "loc_name" to "", "loc_lat" to 0.0, "loc_lng" to 0.0,
        // naye features
        "wa_autoreply" to false, "wa_reply_names" to "", "call_screener" to false, "ledger_enabled" to true,
        "sos_volume_enabled" to false, "sos_contacts" to "", "ghost_mode" to false, "ghost_code" to "2580",
        "game_hud" to false, "spam_numbers" to "",
        "app_accent_color" to 0xFFFF2A6DL
    )

    /** In keys ke badalne par live session dobara connect hota hai. */
    private val reloadKeys = setOf("api_key", "user_name", "prime_name", "prime_number", "personality_mode",
        "selected_personality", "live_voice", "assistant_name", "assistant_gender", "memory_enabled", "ai_browser_enabled", "loc_mode", "loc_name", "voice_focus")

    private fun readSettings(): Map<String, Any?> {
        val out = HashMap<String, Any?>(defaults)
        prefs.all.forEach { (k, v) -> out[k] = if (v is Float) v.toDouble() else v }
        return out
    }

    /** Sirf bheje gaye keys save hote hain (Profile / Wallpaper / Location alag screens se aate hain). */
    private fun saveSettings(m: Map<String, Any?>) {
        prefs.edit().apply {
            for ((k, v) in m) {
                when (val d = defaults[k]) {
                    is Boolean -> putBoolean(k, v as? Boolean ?: d)
                    is String -> putString(k, (v?.toString() ?: d).trim())
                    is Double -> putFloat(k, (v as? Number)?.toFloat() ?: d.toFloat())
                    is Long -> putLong(k, (v as? Number)?.toLong() ?: d)
                    is Int -> putInt(k, (v as? Number)?.toInt() ?: d)
                    null -> {
                        when (v) {
                            is Boolean -> putBoolean(k, v)
                            is String -> putString(k, v.trim())
                            is Int -> putInt(k, v)
                            is Long -> putLong(k, v)
                            is Float -> putFloat(k, v)
                            is Double -> putFloat(k, v.toFloat())
                            is Number -> putLong(k, v.toLong())
                        }
                    }
                }
            }
        }.commit()
    }

    private fun applyCallDetect() {
        if (prefs.getBoolean("call_detect_enabled", false)) {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.READ_PHONE_STATE) == PackageManager.PERMISSION_GRANTED)
                try { ContextCompat.startForegroundService(this, Intent(this, CallMonitorService::class.java)) } catch (_: Exception) {}
        } else {
            try { stopService(Intent(this, CallMonitorService::class.java)) } catch (_: Exception) {}
        }
    }

    private fun openAllFiles() {
        if (Build.VERSION.SDK_INT >= 30) {
            try {
                startActivity(Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, Uri.parse("package:$packageName")))
            } catch (_: Exception) {
                startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
            }
        } else {
            ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE, Manifest.permission.WRITE_EXTERNAL_STORAGE), 201)
        }
    }

    private fun hasPerm(permission: String): Boolean =
        ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

    private fun isNotificationListenerEnabled(): Boolean {
        return try {
            val flat = Settings.Secure.getString(contentResolver, "enabled_notification_listeners") ?: ""
            val cn = ComponentName(this, SiyaNotificationListener::class.java)
            flat.split(":").any {
                it.equals(cn.flattenToString(), ignoreCase = true) ||
                    it.equals(cn.flattenToShortString(), ignoreCase = true)
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun isDefaultAssistant(): Boolean {
        return try {
            if (com.siya.ai.assistant.SiyaVoiceInteractionService.isBoundReady) return true
            if (Build.VERSION.SDK_INT >= 29) {
                val rm = getSystemService(android.app.role.RoleManager::class.java)
                if (rm != null && rm.isRoleHeld(android.app.role.RoleManager.ROLE_ASSISTANT)) return true
            }
            val assistant = Settings.Secure.getString(contentResolver, "assistant") ?: ""
            val voiceService = Settings.Secure.getString(contentResolver, "voice_interaction_service") ?: ""
            assistant.contains(packageName) || voiceService.contains(packageName)
        } catch (_: Exception) {
            false
        }
    }

    private fun hasBatterySettingsIntent(): Boolean {
        return try {
            val i1 = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName"))
            val i2 = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
            i1.resolveActivity(packageManager) != null || i2.resolveActivity(packageManager) != null
        } catch (_: Exception) {
            false
        }
    }

    private fun readStatus(): Map<String, Any?> {
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return mapOf(
            "accessibility" to AccessibilityHelperService.isEnabled(this),
            "admin" to dpm.isAdminActive(adminComponent),
            "missing_permissions" to missingCount(),
            "overlay" to Settings.canDrawOverlays(this),
            "battery_ok" to pm.isIgnoringBatteryOptimizations(packageName),
            "notifications" to nm.areNotificationsEnabled(),
            "memory_count" to MemoryStore.count(this),
            "all_files" to FileTools.hasAccess(),
            "media_access" to MediaTools.hasAccess(this),
            "ppn_model" to PorcupineWakeEngine.hasModel(this),
            "location_perm" to LocationHelper.hasPermission(this),
            "mic_perm" to hasPerm(Manifest.permission.RECORD_AUDIO),
            "camera_perm" to hasPerm(Manifest.permission.CAMERA),
            "contacts_perm" to hasPerm(Manifest.permission.READ_CONTACTS),
            "call_phone_perm" to hasPerm(Manifest.permission.CALL_PHONE),
            "phone_perm" to hasPerm(Manifest.permission.READ_PHONE_STATE),
            "call_log_perm" to hasPerm(Manifest.permission.READ_CALL_LOG),
            "sms_perm" to hasPerm(Manifest.permission.RECEIVE_SMS),
            "read_sms_perm" to hasPerm(Manifest.permission.READ_SMS),
            "send_sms_perm" to hasPerm(Manifest.permission.SEND_SMS),
            "answer_calls_perm" to hasPerm(Manifest.permission.ANSWER_PHONE_CALLS),
            "storage_media_perm" to if (Build.VERSION.SDK_INT >= 33) {
                hasPerm(Manifest.permission.READ_MEDIA_IMAGES) && hasPerm(Manifest.permission.READ_MEDIA_VIDEO)
            } else {
                hasPerm(Manifest.permission.READ_EXTERNAL_STORAGE)
            },
            "bluetooth_perm" to (Build.VERSION.SDK_INT < 31 || hasPerm(Manifest.permission.BLUETOOTH_CONNECT)),
            "notif_listener" to isNotificationListenerEnabled(),
            "default_assistant" to isDefaultAssistant(),
            "has_battery_settings" to hasBatterySettingsIntent(),
            "call_screener_role" to if (Build.VERSION.SDK_INT >= 29) {
                try {
                    val rm = getSystemService(android.app.role.RoleManager::class.java)
                    rm.isRoleHeld(android.app.role.RoleManager.ROLE_CALL_SCREENING)
                } catch (_: Exception) { false }
            } else false
        )
    }

    private fun toggleAdmin() {
        if (!dpm.isAdminActive(adminComponent)) {
            startActivity(Intent(DevicePolicyManager.ACTION_ADD_DEVICE_ADMIN).apply {
                putExtra(DevicePolicyManager.EXTRA_DEVICE_ADMIN, adminComponent)
                putExtra(DevicePolicyManager.EXTRA_ADD_EXPLANATION, "Siya needs admin to control system.")
            })
        } else {
            Toast.makeText(this, "Admin is already active", Toast.LENGTH_SHORT).show()
        }
    }

    /** Call Screening role: AI call screener + spam block + "Ramesh calling" alert ke liye zaroori. */
    @Suppress("DEPRECATION")
    private fun requestCallScreeningRole() {
        try {
            if (Build.VERSION.SDK_INT >= 29) {
                val rm = getSystemService(android.app.role.RoleManager::class.java)
                if (rm.isRoleAvailable(android.app.role.RoleManager.ROLE_CALL_SCREENING) && !rm.isRoleHeld(android.app.role.RoleManager.ROLE_CALL_SCREENING))
                    startActivityForResult(rm.createRequestRoleIntent(android.app.role.RoleManager.ROLE_CALL_SCREENING), 311)
            }
        } catch (_: Exception) {}
    }

    private fun openAssistantSettingsPageFallback() {
        val candidates = listOf(
            Intent(Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            Intent(Settings.ACTION_VOICE_INPUT_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            Intent("android.settings.VOICE_INPUT_SETTINGS").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
        for (intent in candidates) {
            try {
                startActivity(intent)
                Toast.makeText(this, "Default digital assistant app me Siya chuno", Toast.LENGTH_LONG).show()
                return
            } catch (_: Exception) {}
        }
        Toast.makeText(this, "Settings > Apps > Default apps > Digital assistant app > Siya", Toast.LENGTH_LONG).show()
    }

    private fun openAssistantSettings() {
        if (Build.VERSION.SDK_INT >= 29) {
            try {
                val rm = getSystemService(android.app.role.RoleManager::class.java)
                if (rm != null && rm.isRoleAvailable(android.app.role.RoleManager.ROLE_ASSISTANT) &&
                    !rm.isRoleHeld(android.app.role.RoleManager.ROLE_ASSISTANT)) {
                    assistantRoleLaunchedAtMs = SystemClock.elapsedRealtime()
                    assistantRoleLauncher.launch(rm.createRequestRoleIntent(android.app.role.RoleManager.ROLE_ASSISTANT))
                    return
                }
            } catch (_: Exception) {}
        }
        openAssistantSettingsPageFallback()
    }

    private fun recordAndEnrollBossSample(): Int {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            return -1
        }

        // Temporarily pause main service mic to prevent audio hardware collision
        try { SiyaService.instance?.pauseMicForEnrollment(true) } catch (_: Exception) {}
        try { Thread.sleep(250) } catch (_: Exception) {}

        val rate = 16000
        val durationMs = 3500L // 3.5 seconds free-speech audio sample
        val totalSamples = (rate * durationMs / 1000).toInt()
        val minBuf = android.media.AudioRecord.getMinBufferSize(rate, android.media.AudioFormat.CHANNEL_IN_MONO, android.media.AudioFormat.ENCODING_PCM_16BIT)

        val sources = intArrayOf(
            android.media.MediaRecorder.AudioSource.VOICE_RECOGNITION,
            android.media.MediaRecorder.AudioSource.MIC,
            android.media.MediaRecorder.AudioSource.VOICE_COMMUNICATION,
            android.media.MediaRecorder.AudioSource.DEFAULT
        )
        var record: android.media.AudioRecord? = null
        for (src in sources) {
            try {
                val rec = android.media.AudioRecord(
                    src,
                    rate,
                    android.media.AudioFormat.CHANNEL_IN_MONO,
                    android.media.AudioFormat.ENCODING_PCM_16BIT,
                    maxOf(minBuf, totalSamples * 2)
                )
                if (rec.state == android.media.AudioRecord.STATE_INITIALIZED) {
                    record = rec
                    break
                } else {
                    try { rec.release() } catch (_: Exception) {}
                }
            } catch (_: Exception) {}
        }

        if (record == null) {
            try { SiyaService.instance?.pauseMicForEnrollment(false) } catch (_: Exception) {}
            return -1
        }

        val floatSamples = FloatArray(totalSamples)
        val byteBuf = ByteArray(1024)
        var samplesRead = 0
        val startTime = System.currentTimeMillis()

        try {
            record.startRecording()
            while (samplesRead < totalSamples && (System.currentTimeMillis() - startTime) < (durationMs + 1500L)) {
                val toRead = minOf(byteBuf.size, (totalSamples - samplesRead) * 2)
                val n = record.read(byteBuf, 0, toRead)
                if (n <= 0) {
                    try { Thread.sleep(20) } catch (_: Exception) {}
                    continue
                }
                var i = 0
                var chunkSumSquares = 0.0
                while (i + 1 < n && samplesRead < totalSamples) {
                    val pcm = ((byteBuf[i + 1].toInt() shl 8) or (byteBuf[i].toInt() and 0xFF)).toShort()
                    val f = pcm / 32768.0f
                    floatSamples[samplesRead++] = f
                    chunkSumSquares += f * f
                    i += 2
                }
                // Post live amplitude level for Flutter UI waveform
                val rms = Math.sqrt(chunkSumSquares / Math.max(1, n / 2)).toFloat()
                val liveLevel = (rms * 8f).coerceIn(0f, 1f)
                ui.post {
                    SiyaService.eventSink?.invoke(mapOf("type" to "enrollment_amp", "v" to liveLevel.toDouble()))
                }
            }
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "Audio recording error: ${e.message}")
        } finally {
            try { record.stop() } catch (_: Exception) {}
            try { record.release() } catch (_: Exception) {}
            ui.post {
                SiyaService.eventSink?.invoke(mapOf("type" to "enrollment_amp", "v" to 0.0))
            }
            // Resume main service mic
            try { SiyaService.instance?.pauseMicForEnrollment(false) } catch (_: Exception) {}
        }

        if (samplesRead < 16000) {
            return -1
        }
        val actualSamples = if (samplesRead == totalSamples) floatSamples else floatSamples.copyOf(samplesRead)
        return com.siya.ai.audio.SpeakerRecognitionEngine.getInstance(this).addEnrollmentSample(actualSamples)
    }

    private fun launchFreeformApp(pkg: String): Boolean {
        return try {
            val intent = packageManager.getLaunchIntentForPackage(pkg) ?: return false
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                val options = android.app.ActivityOptions.makeBasic()
                try {
                    val dm = resources.displayMetrics
                    val bounds = android.graphics.Rect(dm.widthPixels / 10, dm.heightPixels / 5, dm.widthPixels * 9 / 10, dm.heightPixels * 4 / 5)
                    val m = android.app.ActivityOptions::class.java.getMethod("setLaunchBounds", android.graphics.Rect::class.java)
                    m.invoke(options, bounds)
                } catch (_: Exception) {}
                startActivity(intent, options.toBundle())
            } else {
                startActivity(intent)
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun shareImagePath(path: String) {
        try {
            val file = java.io.File(path)
            if (!file.exists()) return
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = "image/*"
                putExtra(Intent.EXTRA_STREAM, uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(Intent.createChooser(intent, "Share Image via").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (e: Exception) {
            android.util.Log.e("MainActivity", "Error sharing image: ${e.message}")
        }
    }
}
