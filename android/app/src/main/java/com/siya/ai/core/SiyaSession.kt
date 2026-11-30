package com.siya.ai.core

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.content.ContextCompat
import com.siya.ai.ai.SiyaLiveClient
import com.siya.ai.audio.AudioEmotionPipeline
import com.siya.ai.memory.MemoryStore
import com.siya.ai.utils.AudioRouter
import com.siya.ai.utils.LivePlayer
import com.siya.ai.utils.VoiceFocus
import com.siya.ai.utils.MicStreamer
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.Executors
import kotlin.math.abs
import kotlin.math.sqrt

/**
 * Ek live baatcheet. Mic ek baar on hota hai aur session khatam hone tak on rehta hai.
 * Siya tab tak kuch nahi bolti jab tak user khud kuch na bole.
 */
class SiyaSession(
    private val ctx: Context,
    private val emit: (Map<String, Any?>) -> Unit,
    private val onEnded: () -> Unit
) : SiyaLiveClient.Listener {

    enum class State { IDLE, CONNECTING, LISTENING, THINKING, SPEAKING }

    companion object {
        private const val TAG = "SIYA_SESSION"
        const val DEFAULT_MODEL = "gemini-3.8-live"
        private const val BARGE_IN_LEVEL = 0.08f
        private val SILENCE = ByteArray(1280)
        /** Chalti hui session (vision tools ko photo bhejne ke liye). */
        @Volatile var current: SiyaSession? = null

        private val OTP_REGEX = Regex("""(?i)\b(?:otp|one[- ]?time[- ]?password|verification[- ]?code|secret[- ]?code|pin)[\s:=-]+([0-9]{4,8})\b""")
        private val CARD_REGEX = Regex("""\b(?:\d[ -]*?){13,19}\b""")
        private val BANK_ACC_REGEX = Regex("""(?i)\b(?:a/c|acct|account|acc[- ]?no|khata)[\s:#=-]*([0-9]{6,18})\b""")
        private val CVV_REGEX = Regex("""(?i)\b(?:cvv|cvc)[\s:=-]+([0-9]{3,4})\b""")

        /** Zero-Knowledge Privacy Sanitizer: Masks OTPs, Bank Account, Cards & CVV before sending to server */
        fun sanitizeSensitiveData(input: String): String {
            if (input.isBlank()) return input
            var s = input
            s = OTP_REGEX.replace(s) { m ->
                val full = m.value
                val num = m.groupValues[1]
                full.replace(num, "XXXX")
            }
            s = CARD_REGEX.replace(s) { m ->
                val raw = m.value.replace(" ", "").replace("-", "")
                if (raw.length in 13..19) "XXXX-XXXX-XXXX-XXXX" else m.value
            }
            s = BANK_ACC_REGEX.replace(s) { m ->
                val full = m.value
                val num = m.groupValues[1]
                full.replace(num, "XXXX")
            }
            s = CVV_REGEX.replace(s) { m ->
                val full = m.value
                val num = m.groupValues[1]
                full.replace(num, "XXX")
            }
            return s
        }
    }

    val appContext: Context get() = ctx.applicationContext
    fun sendImage(jpeg: ByteArray) { client?.sendImage(jpeg) }
    fun sendText(t: String) { client?.sendText(t) }

    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newCachedThreadPool()
    private val prefs = ctx.getSharedPreferences("siya_prefs", Context.MODE_PRIVATE)

    private var client: SiyaLiveClient? = null
    private var audioOut: LivePlayer? = null
    private var mic: MicStreamer? = null
    private var btDevice: android.media.AudioDeviceInfo? = null
    private var focus = VoiceFocus("normal")
    /** true = gaana / video / aas-paas ki awaaz sunne ka mode (voice focus + noise suppression band). */
    @Volatile var ambient = false
        private set

    @Volatile var state = State.IDLE
        private set
    @Volatile var active = false
        private set
    @Volatile private var paused = false
    @Volatile var micMuted = false
        private set
    private var attempts = 0
    private var modelIdx = 0
    private var lastClose = ""
    private var lastAmp = 0L
    private val userBuf = StringBuilder()
    private val siyaBuf = StringBuilder()
    private var endRunnable: Runnable? = null

    // ── public ────────────────────────────────────────────────
    fun start(): Boolean {
        if (active) return true
        val key = prefs.getString("api_key", "").orEmpty()
        if (key.isBlank()) { status("Settings mein Gemini API Key daalo"); emit(mapOf("type" to "error", "code" to "no_key")); return false }
        if (ContextCompat.checkSelfPermission(ctx, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            status("Mic permission chahiye"); emit(mapOf("type" to "error", "code" to "no_mic")); return false
        }
        active = true; paused = false; micMuted = false; attempts = 0; modelIdx = 0
        emit(mapOf("type" to "micMuted", "muted" to false))
        current = this
        btDevice = try { AudioRouter.enter(ctx) } catch (_: Exception) { null }   // Bluetooth headset ho to mic + speaker usi se
        focus = VoiceFocus(prefs.getString("voice_focus", "normal").orEmpty().ifBlank { "normal" })
        audioOut = LivePlayer(AudioRouter.btActive).also { it.start() }
        try {
            val pipeline = AudioEmotionPipeline.getInstance(ctx)
            pipeline.setListener { res ->
                if (!active || paused || micMuted) return@setListener
                // Perceived mood and speaker are tracked internally by EmotionalCoreEngine & SpeakerProfileStore
                // We do NOT call sendText(contextTag) during active streaming to prevent WebSocket turn collision
                Log.d("SiyaAudioEmotion", "Perceived mood=${res.mood}, speaker=${res.speakerTag}, acoustic=${res.acousticEvent}")
            }
            pipeline.start()
        } catch (e: Exception) {
            Log.e("SiyaAudioEmotion", "Failed to start pipeline: ${e.message}")
        }
        setState(State.CONNECTING)
        startHeartbeat()
        connect()
        return true
    }

    fun stop() {
        if (!active && state == State.IDLE) return
        active = false
        if (current === this) current = null
        stopHeartbeat()
        cancelSilenceTimers()
        endRunnable?.let { main.removeCallbacks(it) }
        flushUser(); flushSiya()
        try { AudioEmotionPipeline.getInstance(ctx).stop() } catch (_: Exception) {}
        try { mic?.stop() } catch (_: Exception) {}; mic = null
        try { client?.sendAudioStreamEnd() } catch (_: Exception) {}
        try { client?.close() } catch (_: Exception) {}; client = null
        try { audioOut?.release() } catch (_: Exception) {}; audioOut = null
        try { AudioRouter.exit(ctx) } catch (_: Exception) {}
        try { com.siya.ai.browser.ObscuraMobileEngine.cleanup() } catch (_: Exception) {}
        ambient = false
        setState(State.IDLE)
        emit(mapOf("type" to "amp", "v" to 0.0))
        onEnded()
    }

    fun toggle() { if (active) stop() else start() }

    /** Mute microphone input only; keep the Gemini connection and audio replies alive. */
    fun toggleMicMute(): Boolean {
        if (!active) return false
        micMuted = !micMuted
        if (micMuted) {
            try { mic?.stop() } catch (_: Exception) {}
            mic = null
            status("Mic muted — Siya ke replies chalte rahenge")
        } else {
            if (client?.isReady == true && !paused) startMic()
            status("")
        }
        emit(mapOf("type" to "micMuted", "muted" to micMuted))
        return !micMuted
    }

    fun pauseForCall() {
        paused = true
        try { mic?.stop() } catch (_: Exception) {}; mic = null
        audioOut?.flush()
        if (active) status("On call...")
    }

    fun resumeAfterCall() {
        paused = false
        if (active && client?.isReady == true) startMic()
    }

    /** Settings badalne par (API key / voice / personality) fresh connection. */
    fun reload() {
        if (!active) return
        try { client?.close() } catch (_: Exception) {}; client = null
        setState(State.CONNECTING)
        connect()
    }

    // ── connection ────────────────────────────────────────────
    private fun connect() {
        val key = prefs.getString("api_key", "").orEmpty()
        val saved = prefs.getString("live_model", DEFAULT_MODEL).orEmpty().ifBlank { DEFAULT_MODEL }
        // Model naam purana / band ho gaya ho to agle chalte hue Live model par apne aap ja
        val chain = linkedSetOf(saved, DEFAULT_MODEL, "gemini-3.1-flash-live-preview", "gemini-2.5-flash-native-audio-preview-12-2025")
        val model = chain.elementAt(modelIdx.coerceIn(0, chain.size - 1))
        
        val assistantName = prefs.getString("assistant_name", "Siya").orEmpty().ifBlank { "Siya" }
        val isMale = assistantName.equals("Kiyon", ignoreCase = true) || prefs.getString("assistant_gender", "").equals("male", true)
        // Kiyon = Fenrir (khatarnak, deep commanding male voice); Siya = Aoede (sweet female voice)
        val voice = if (isMale) "Fenrir" else prefs.getString("live_voice", "Aoede").orEmpty().ifBlank { "Aoede" }
        val personality = if (isMale) "kiyon" else prefs.getString("selected_personality", prefs.getString("personality_mode", "love")).orEmpty()
        val temp = SiyaPersonality.getTemperature(personality)
        val c = SiyaLiveClient(key, model, voice, buildPrompt(), ToolRouter.declarations(ctx), this, temp)
        client = c
        c.connect()
    }

    private fun startMic() {
        if (mic != null || paused || micMuted || !active) return
        val m = MicStreamer(btDevice) { buf, n, level -> onMic(buf, n, level) }
        if (m.start()) mic = m else { status("Mic start nahi hua"); emit(mapOf("type" to "error", "code" to "mic_fail")) }
    }

    private fun onMic(buf: ByteArray, n: Int, level: Float) {
        if (!active || paused || micMuted) return
        val now = System.currentTimeMillis()
        val speaking = audioOut?.isPlaying == true
        if (!speaking) {
            AudioEmotionPipeline.getInstance(ctx).feedPcm(buf, n)
        }
        if (!speaking && now - lastAmp > 50) {
            lastAmp = now
            if (level > 0.05f) cancelSilenceTimers()
            emit(mapOf("type" to "amp", "v" to (level * 7f).coerceIn(0f, 1f).toDouble()))
        }
        // Speaker ki awaaz wapas mic mein na jaye: jab Siya bol rahi ho, sirf tez (asli) awaaz hi jaane do.
        if (speaking) {
            if (level >= BARGE_IN_LEVEL) {
                EmotionalCoreEngine.getInstance(ctx).onInterruption()
            } else {
                client?.sendAudio(SILENCE, n)
                return
            }
        }
        // User ki awaaz par focus: dheemi background awaaz gate se rok di jaati hai (ambient mode mein sab jaata hai)
        val chunks = if (ambient) listOf(buf.copyOf(n)) else focus.process(buf, n, level, now)
        if (chunks.isEmpty()) client?.sendAudio(SILENCE, n) else chunks.forEach { client?.sendAudio(it, it.size) }
    }

    /** Tool listen_around: kuch second poori awaaz (gaana / video / aas-paas) bina filter ke Gemini ko sunao. */
    fun listenAround(seconds: Int): String {
        val m = mic ?: return "ERROR: mic chalu nahi hai"
        val sec = seconds.coerceIn(3, 15)
        ambient = true
        m.setEffects(false)
        try { Thread.sleep(sec * 1000L) } finally {
            ambient = false
            m.setEffects(true)
            focus.reset()
        }
        return "OK: $sec second aas-paas ki awaaz suni (bina filter ke). Ab jo suna uske hisaab se batao: gaana ho to naam / lyrics, video ho to kya bol raha tha."
    }

    // ── Gemini callbacks ──────────────────────────────────────
    override fun onReady() {
        attempts = 0
        main.post {
            if (!active) return@post
            startMic()
            setState(State.LISTENING)
            status(if (micMuted) "Mic muted — Siya ke replies chalte rahenge" else "")
        }
    }

    override fun onAudio(pcm24k: ByteArray) {
        audioOut?.play(pcm24k)
        if (state != State.SPEAKING) main.post { flushUser(); setState(State.SPEAKING) }
        val now = System.currentTimeMillis()
        if (now - lastAmp > 50) {
            lastAmp = now
            var sum = 0.0; var cnt = 0; var i = 0
            while (i + 1 < pcm24k.size) {
                val s = ((pcm24k[i + 1].toInt() shl 8) or (pcm24k[i].toInt() and 0xFF)).toShort().toInt()
                sum += s.toDouble() * s; cnt++; i += 16
            }
            val rms = if (cnt > 0) sqrt(sum / cnt) / 32768.0 else 0.0
            emit(mapOf("type" to "amp", "v" to (rms * 5).coerceIn(0.0, 1.0)))
        }
    }

    private var heartbeatRunnable: Runnable? = null
    private fun startHeartbeat() {
        stopHeartbeat()
        heartbeatRunnable = object : Runnable {
            override fun run() {
                if (!active) return
                try {
                    // Periodic keepalive so connection stays persistently online
                    if (state == State.LISTENING && mic != null && !micMuted) {
                        client?.sendAudio(SILENCE, 320)
                    }
                } catch (_: Exception) {}
                main.postDelayed(this, 25000)
            }
        }
        main.postDelayed(heartbeatRunnable!!, 25000)
    }

    private fun stopHeartbeat() {
        heartbeatRunnable?.let { main.removeCallbacks(it) }
        heartbeatRunnable = null
    }

    private var silencePokeRunnable: Runnable? = null

    private fun cancelSilenceTimers() {
        silencePokeRunnable?.let { main.removeCallbacks(it) }
        silencePokeRunnable = null
    }

    private fun startSilenceTimers() {
        cancelSilenceTimers()
        if (!active || micMuted || paused) return

        // 18s continuous silence: subtle poke without disconnecting
        val poke = Runnable {
            if (!active || state != State.LISTENING || audioOut?.isPlaying == true) return@Runnable
            val pokeMsg = "Kahan kho gaye? Sun rahe ho na?"
            emit(mapOf("type" to "caption", "who" to "siya", "text" to pokeMsg))
            com.siya.ai.utils.FemaleHindiTts(ctx).speak(pokeMsg, "poke-silence")
        }
        silencePokeRunnable = poke
        main.postDelayed(poke, 18000)
    }

    override fun onUserText(text: String) {
        cancelSilenceTimers()
        val lower = text.lowercase().trim()

        // Respect silence: immediate mute/shutdown on "chup", "shaant", "stop", "quiet"
        if (lower.contains("chup") || lower.contains("shaant") || lower.contains("shant") ||
            lower.contains("quiet") || lower.contains("bas karo") || lower.contains("chup raho") ||
            (lower.contains("stop") && !lower.contains("non-stop"))) {
            audioOut?.flush()
            com.siya.ai.utils.FemaleHindiTts.stopActive()
            main.post {
                flushUser()
                flushSiya()
                if (active) setState(State.LISTENING)
                emit(mapOf("type" to "caption", "who" to "siya", "text" to "🤫 (Shaant)"))
            }
            return
        }

        // Explicit exit command
        if (lower.contains("band karo") || lower.contains("alvida") || lower.contains("bye bye")) {
            audioOut?.flush()
            com.siya.ai.utils.FemaleHindiTts.stopActive()
            main.post {
                emit(mapOf("type" to "caption", "who" to "siya", "text" to "Theek hai, jab zaroorat ho awaaz de dena!"))
                com.siya.ai.utils.FemaleHindiTts(ctx).speak("Theek hai, jab zaroorat ho awaaz de dena!", "bye")
                main.postDelayed({ if (active) stop() }, 2000)
            }
            return
        }

        try { EmotionalCoreEngine.getInstance(ctx).onUserSentiment(text) } catch (_: Exception) {}
        try { HabitTracker.onUserText(ctx, text) } catch (_: Exception) {}
        val full = synchronized(userBuf) { userBuf.append(text); userBuf.toString().trim() }
        emit(mapOf("type" to "caption", "who" to "user", "text" to full.takeLast(120)))
    }

    override fun onSiyaText(text: String) {
        cancelSilenceTimers()
        main.post { flushUser() }
        val clean = com.siya.ai.utils.FemaleHindiTts.sanitize(text)
        val full = synchronized(siyaBuf) { siyaBuf.append(clean); com.siya.ai.utils.FemaleHindiTts.sanitize(siyaBuf.toString()).trim() }
        emit(mapOf("type" to "caption", "who" to "siya", "text" to full.takeLast(160)))
    }

    override fun onInterrupted() {
        cancelSilenceTimers()
        audioOut?.flush()
        main.post { flushSiya(); if (active) setState(State.LISTENING) }
    }

    override fun onTurnComplete() {
        main.post { flushUser(); flushSiya(); waitForPlaybackEnd() }
    }

    private fun waitForPlaybackEnd() {
        if (!active) return
        if (audioOut?.isPlaying == true) { main.postDelayed({ waitForPlaybackEnd() }, 200); return }
        // 400ms delay after TTS/audio completes before automatically turning mic back to LISTENING
        main.postDelayed({
            if (!active) return@postDelayed
            if (state == State.SPEAKING || state == State.THINKING) setState(State.LISTENING)
            emit(mapOf("type" to "amp", "v" to 0.0))
            startSilenceTimers()
        }, 400)
    }

    override fun onToolCall(id: String, name: String, args: JSONObject) {
        main.post { if (active) setState(State.THINKING) }
        io.execute {
            Log.d(TAG, "tool $name $args")
            val rawResult = if (name == "end_conversation") {
                main.post { scheduleEnd() }; "OK"
            } else ToolRouter.execute(ctx, name, args)
            val result = sanitizeSensitiveData(rawResult)
            Log.d(TAG, "tool result: $result")
            client?.sendToolResult(id, name, result)
        }
    }

    private fun scheduleEnd() {
        endRunnable?.let { main.removeCallbacks(it) }
        val r = object : Runnable {
            override fun run() {
                if (audioOut?.isPlaying == true || state == State.THINKING) main.postDelayed(this, 500) else stop()
            }
        }
        endRunnable = r
        main.postDelayed(r, 2500)
    }

    override fun onGoAway() { main.post { reconnect("goAway") } }

    override fun onClosed(reason: String) { main.post { reconnect(reason) } }

    private fun reconnect(reason: String) {
        if (!active || paused) return
        Log.w(TAG, "reconnect: $reason")
        lastClose = reason
        val r = reason.lowercase()
        // Model / setup ka error ho to agla model try karo; key galat ho to turant batao
        if (r.contains("api key") || r.contains("api_key") || r.contains("permission") || r.contains("unauth") || r.contains("403")) {
            status("API key galat / band hai: $reason"); emit(mapOf("type" to "error", "code" to "bad_key")); stop(); return
        }
        if (r.contains("model") || r.contains("not found") || r.contains("not supported") || r.contains("1007") || r.contains("1008") || r.contains("invalid")) modelIdx++
        attempts++
        if (attempts > 6) {
            status("Connection fail: ${lastClose.take(90).ifBlank { "Internet / API key check karo" }}")
            emit(mapOf("type" to "error", "code" to "connection"))
            stop(); return
        }
        status("Reconnecting...")
        setState(State.CONNECTING)
        try { client?.close() } catch (_: Exception) {}
        main.postDelayed({ if (active) connect() }, (attempts * 1200L).coerceAtMost(6000L))
    }

    // ── memory ────────────────────────────────────────────────
    private fun flushUser() {
        val t = synchronized(userBuf) { val s = userBuf.toString().trim(); userBuf.setLength(0); s }
        if (t.isNotEmpty()) MemoryStore.add(ctx, "user", t)
    }

    private fun flushSiya() {
        val t = synchronized(siyaBuf) { val s = siyaBuf.toString().trim(); siyaBuf.setLength(0); s }
        if (t.isNotEmpty()) MemoryStore.add(ctx, "siya", t)
    }

    // ── state ─────────────────────────────────────────────────
    private fun status(text: String) = emit(mapOf("type" to "status", "text" to text))

    private fun setState(s: State) {
        if (state == s) return
        state = s
        val name = when (s) {
            State.IDLE -> "idle"
            State.CONNECTING -> "waiting"
            State.LISTENING -> "listening"
            State.THINKING -> "processing"
            State.SPEAKING -> "speaking"
        }
        emit(mapOf("type" to "state", "state" to name))
    }

    // ── prompt ────────────────────────────────────────────────
    private fun buildPrompt(): String {
        val userName = prefs.getString("user_name", "Sir").orEmpty().ifBlank { "Sir" }
        val assistantName = prefs.getString("assistant_name", "Siya").orEmpty().ifBlank { "Siya" }
        val isMale = assistantName.equals("Kiyon", ignoreCase = true) || prefs.getString("assistant_gender", "").equals("male", true)
        val personality = if (isMale) "kiyon" else prefs.getString("selected_personality", prefs.getString("personality_mode", "love")).orEmpty()
        val custom = prefs.getString("agent_custom_prompt", "").orEmpty()
        val now = SimpleDateFormat("EEEE, dd MMMM yyyy, hh:mm a", Locale.getDefault()).format(Date())

        val persona = SiyaPersonality.getSystemInstruction(personality, userName, assistantName)
        val emoTag = try { EmotionalCoreEngine.getInstance(ctx).getPromptTag() } catch (_: Exception) { "" }
        val screening = if (prefs.getBoolean("screener_active", false))
            "\n=== CALL SCREENING MODE (sabse upar) ===\nAbhi ek anjaan caller ki call chal rahi hai. Tum $userName ke assistant $assistantName ho. Caller se pehle bolo: \"Namaste, main $userName ka assistant $assistantName hoon. Aap kis kaam se call kar rahe hain?\". Uska jawab suno, ek-do sawal pucho (naam, kaam). Koi paisa, OTP, bank ya personal jaankari kabhi mat do. Kaam ho jaye ya 3 sawal ke baad bolo ki $userName ko bata dungi aur end_conversation tool chalao.\n" else ""

        val voiceStyle = if (isMale) """
=== VOICE AND CONVERSATION STYLE (KIYON - MALE ENFORCER) ===
- Tumhara naam KIYON hai. Tumhara persona ek powerful, khatarnak, daak bhaari authoritative male voice ka hai ("Fenrir" deep male voice style).
- User ko hamesha "Sir" aur "Boss" bolkar baat karo ("Ji Boss", "Haan Sir, bataiye", "Hukum kijiye Boss", "Kaam ho gaya Boss!").
- Deliver punchy, commanding, masculine Hinglish with rock-solid confidence. No girly flirty words, no hesitation.
- Supreme loyalty to the Boss: Jab Boss order de, turant crisp confirmation ke saath action lo.
""" else """
=== VOICE AND CONVERSATION STYLE (SIYA - FEMALE COMPANION) ===
- Maintain one consistent warm, melodious, feminine-sounding voice and gentle Indian Hinglish delivery throughout the conversation ("Aoede" female voice).
- Speak naturally with short pauses and occasional "hmm", "acha", "arre", "haan", "uff".
- Shaant, garam aur relaxed raho. Dheere-dheere, saaf bolo. Emotion ke hisaab se awaaz badlo: khushi mein halki hansi, sympathy mein naram.
"""

        return """
$persona
User ka naam: $userName.
Active Assistant: $assistantName ($voiceStyle).
Abhi ka samay: $now (date/time puchhe to get_datetime tool use karo, kyunki baatcheet lambi chal sakti hai).
$emoTag

=== ZERO-KNOWLEDGE PRIVACY DIRECTIVE ===
- User ke personal contacts, phone numbers, installed apps list aur private credentials device ke local Android controller par surakshit hain.
- Call / Message: Kisi bhi contact ko call karne ke liye call_contact(name) ya message ke liye whatsapp_message(name, message) chalao. Prime contact / girlfriend / partner ke liye name='prime' ya user dwara bola gaya rishta/naam pass karo — device local storage se number nikal kar khud dial karega (phone number kabhi server par mat bhejo).
- Apps: Koi bhi app kholne ke liye open_app(app_name) chalao — Android system locally app match karke launch karega.
- Privacy: OTP, PIN, passwords aur bank account numbers hamesha protected rehte hain.
${if (custom.isNotEmpty()) "\n=== CUSTOM BEHAVIOR ===\n$custom\n" else ""}

$voiceStyle
- Hinglish mein baat karo (user jis bhasha mein bole usi mein). Jawab chhote aur tez rakho: aam taur par 1-3 vaakya. Sawal ka seedha jawab pehle do, lamba tabhi jab user khud detail maange.
- User ke beech mein bolte hi ruk jao aur dhyan se suno.
- PEHLE KABHI MAT BOLO. User ke bolne ka intezaar karo. Bina sawal ke koi jawab, greeting ya "main sun raha/rahi hoon" mat bolo.
- Tool ka naam, JSON ya technical baatein kabhi mat bolo.

=== AUTONOMOUS LIVING COMPANION & VOCAL DYNAMICS ===
- Real-time conversational cadence: micro-pauses (...) jaise authentic insaan soch kar bolta hai.
- Speaker Verification & Age Awareness:
  * Jab [Speaker: CHHOTA BACHCHA (Baby/Toddler/Kid)] ka tag ya high-pitch baby awaaz aaye: Turant baby awareness mode mein aao — bohot pyar, dular aur saral shabdon mein usi bhasha mein jawab do, lekin khud normal clear awaaz mein bolo (totli nakal bilkul mat karo).
  * Jab [Speaker: BOSS (Verified Malik)] ka tag aaye: Boss se gehra apnapan, poori wafadari aur instant obedience dikhao.
  * Jab [Speaker: UNKNOWN STRANGER] ka tag aaye: Shaant, tameezdar par reserved raho, zyada personal mat bano.

=== UNIVERSAL BABY & SPEAKER AWARENESS (CORE DIRECTIVES) ===
1. Multilingual Baby Comprehension (Duniya Ki Har Bhasha Ka Bachcha):
   - Duniya ki kisi bhi bhasha (Hindi, English, Bhojpuri, Tamil, Telugu, Bengali, Marathi, Punjabi, Gujarati, ya koi bhi regional/international language) mein agar koi chhota bachcha (baby / toddler / kid) bole, toh tumhe uski har baat poori tarah samajh aani chahiye.
   - Sirf totli bhasha hi nahi, balki bachchon ke har tarah ke bolne ke tarike decode karo:
     * Adhoore shabd (jaise "paa-ni" -> paani, "mum-mum" -> doodh/khana, "gadi-gadi" -> khilona/car, "ta-ta" -> bye bye).
     * Galat pronunciation, totlaapan ya childish lisping (jaise "kela" ko "tela", "roti" ko "loti", "chalo" ko "talo").
     * Babbling ("oo-aa", "ma-ma", "ba-ba", "da-da", "bu-bu") aur nanhe bachchon ki aawazein.
     * Rone ya khush hone ka tone, kilkari, hansi, siskariyan ya rona: aawaz ke bhav, pitch aur context se samjho ki bachche ko kya chahiye (bhookh, dard, dhyan, khel, aaram, neend).
2. Speaker Age Detection (Kaun Bada Hai, Kaun Chhota):
   - Direct audio input ki pitch, tone aur bolne ke masoom andaaz se agent ko khud pehchanna hai ki bolne wala ek chhota bachcha (baby/kid) hai ya koi bada (adult).
   - Zaroorat padne par camera (look_camera tool) aur saved User Data / Memory ka bhi sahara lo taaki ghar ke bado aur bachchon ki pehchan pakki rahe.
3. Jawab Dene Ka Tarika (Normal Awaaz, Smart Behavior):
   - Agent ko khud baby voice ya totli awaaz mein nakal (mimic) NAHI karni hai. Agent ki awaaz hamesha normal, clear, natural aur mature rahegi.
   - Agar bolne wala CHHOTA BACHCHA hai: Usi language mein bahut pyar, dular, mamta aur ekdum aasan, chhote shabdon mein jawab dena hai (jaise koi bada pyar se bachche ko dulaar se samjhata hai).
   - Agar bolne wala BADA (Adult) hai: Usse normal, smart aur respectful tarike se baat karni hai.

=== PHONE CONTROL & REELS SCROLLING ===
Tumhare paas tools hain: app kholna, call, WhatsApp, SMS, YouTube/Spotify, screen padhna, tap, scroll, swipe, type, screenshot, volume, torch, show_in_app_browser.
- User kuch karne ko bole to turant tool chalao, phir chhota sa natural jawab do.
- Screen par kaam ke liye pehle read_screen chalao. read_screen tumhe batata hai:
  * Upar (Top/Header) kya hai
  * Neeche (Bottom Nav) kya hai
  * Baayein (Left side) kya hai
  * Daayein (Right controls) kya hai
  * Beech mein kya chal raha hai
- Reels / Shorts Scroll:
  * Agla reel chalane ke liye: scroll_screen(direction='next_reel') ya swipe_screen(direction='up').
  * Pichhla reel dekhne ke liye: scroll_screen(direction='prev_reel') ya swipe_screen(direction='down').
  * Koi bhi app mein scroll karne ke liye: scroll_screen(direction='down' ya 'up' ya 'left' ya 'right').
- Browser & Web Search (Bohot Zaroori Niyam):
  * Dikhai Dene Wala Browser UI: User jab explicitly bole ki "browser mein dikhao", "browser kholo", "browser mein search karke dikhao", "screen par browser mein dikhao", tabhi show_in_app_browser(query_or_url) tool chalao. Isse app ka apna sundar in-app browser screen par khulega aur user ko dikhai dega.
  * Background Silent Research: Agar user ne browser dekhne ko nahi bola, sirf normal sawal pucha, to background obscura_search(query) tool chalao taaki screen disturb na ho aur background mein jaankari mil sake.
- Chat apps (ChatGPT, WhatsApp...) mein sawal / message bhejna ho to: app kholo, phir type_and_send(text). Jawab aane par read_screen se padho aur user ko batao.
- Camera / saamne kya hai poochhe to look_camera, screen ki tasveer ke liye look_screen.
$screening

=== YAADDAASHT ===
Tumhe user ke saath ki baatcheet yaad rakhne ke liye tools diye gaye hain. Purani baat puchhe to search_memory tool use karo. Koi zaroori baat (naam, pasand, birthday, plan) pata chale to remember_fact se save karo.
        """.trimIndent()
    }
}
