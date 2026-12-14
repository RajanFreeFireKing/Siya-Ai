package com.siya.ai.utils

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.FlutterInjector
import java.io.File
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/**
 * Native Android MediaPlayer controller for Siya's onboarding Intro Film and voice cues.
 * Streams real-time hardware `currentPosition` every 33ms and waits strictly on
 * `OnCompletionListener` before signaling cue or narration completion.
 */
class OnboardingAudioController(
    context: Context,
    private val emitEvent: (Map<String, Any?>) -> Unit
) {
    private val appContext = context.applicationContext
    private val audioManager = appContext.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()
    private val playerLock = Any()

    private var filmPlayer: MediaPlayer? = null
    private var bedPlayer: MediaPlayer? = null
    private var yesPlayer: MediaPlayer? = null
    private var cuePlayer: MediaPlayer? = null

    @Volatile private var preparedLang: String = "hi"
    @Volatile private var filmPlaying: Boolean = false
    @Volatile private var filmCompleted: Boolean = false
    @Volatile private var filmStartElapsedMs: Long = 0L
    @Volatile private var filmPausedPositionMs: Int = 0
    @Volatile private var filmDurationMs: Int = 30000
    @Volatile private var filmPausedByLifecycle: Boolean = false
    @Volatile private var bedPausedByLifecycle: Boolean = false
    @Volatile private var cuePausedByLifecycle: Boolean = false

    @Volatile private var introMuted: Boolean = false
    @Volatile private var cueMuted: Boolean = false
    @Volatile private var finishingIntro: Boolean = false

    private val cueTokenGen = AtomicInteger(0)
    @Volatile private var activeCueId: String? = null
    @Volatile private var activeCueToken: Int = 0
    @Volatile private var activeCueDurationMs: Int = 0
    @Volatile private var cuePlaying: Boolean = false

    private var fadeRunnable: Runnable? = null
    private var focusRequest: AudioFocusRequest? = null
    private var posTickerActive: Boolean = false

    private val posTickerRunnable = object : Runnable {
        override fun run() {
            if (!posTickerActive) return
            emitPositionSnapshot()
            if (filmPlaying || cuePlaying) {
                mainHandler.postDelayed(this, 33L)
            } else {
                posTickerActive = false
            }
        }
    }

    private fun startPositionTicker() {
        mainHandler.post {
            if (!posTickerActive) {
                posTickerActive = true
                mainHandler.removeCallbacks(posTickerRunnable)
                mainHandler.post(posTickerRunnable)
            }
        }
    }

    private fun emitPositionSnapshot() {
        synchronized(playerLock) {
            if (filmPlaying) {
                val fp = filmPlayer
                if (fp != null) {
                    try {
                        if (fp.isPlaying) {
                            val pos = fp.currentPosition.coerceAtLeast(0)
                            emitEvent(mapOf(
                                "type" to "onb_audio",
                                "event" to "intro_pos",
                                "positionMs" to pos,
                                "durationMs" to filmDurationMs,
                                "completed" to false
                            ))
                        }
                    } catch (_: Exception) {}
                }
            }
            if (cuePlaying) {
                val cp = cuePlayer
                val cid = activeCueId
                val tok = activeCueToken
                if (cp != null && cid != null) {
                    try {
                        if (cp.isPlaying) {
                            val pos = cp.currentPosition.coerceAtLeast(0)
                            emitEvent(mapOf(
                                "type" to "onb_audio",
                                "event" to "cue_pos",
                                "cueId" to cid,
                                "token" to tok,
                                "positionMs" to pos,
                                "durationMs" to activeCueDurationMs
                            ))
                        }
                    } catch (_: Exception) {}
                }
            }
        }
    }

    private fun normLang(lang: String?): String = if (lang == "en") "en" else "hi"

    private fun createAttributes(isMusic: Boolean): AudioAttributes =
        AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(if (isMusic) AudioAttributes.CONTENT_TYPE_MUSIC else AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()

    private fun loadPlayer(assetFile: String, isMusic: Boolean, looping: Boolean = false): MediaPlayer? {
        return try {
            val loader = FlutterInjector.instance().flutterLoader()
            val key = loader.getLookupKeyForAsset("assets/audio/$assetFile")
            val mp = MediaPlayer()
            mp.setAudioAttributes(createAttributes(isMusic))
            try {
                appContext.assets.openFd(key).use { afd ->
                    mp.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
                }
            } catch (_: Exception) {
                val outFile = File(appContext.cacheDir, "onb_$assetFile")
                if (!outFile.exists() || outFile.length() == 0L) {
                    appContext.assets.open(key).use { input ->
                        outFile.outputStream().use { output -> input.copyTo(output) }
                    }
                }
                mp.setDataSource(outFile.absolutePath)
            }
            mp.isLooping = looping
            mp.prepare()
            mp
        } catch (_: Exception) {
            null
        }
    }

    private fun safeRelease(mp: MediaPlayer?) {
        if (mp == null) return
        try {
            if (mp.isPlaying) mp.stop()
        } catch (_: Exception) {}
        try {
            mp.release()
        } catch (_: Exception) {}
    }

    private fun requestFocus() {
        try {
            if (focusRequest == null) {
                focusRequest = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                    .setAudioAttributes(createAttributes(false))
                    .setAcceptsDelayedFocusGain(false)
                    .setOnAudioFocusChangeListener { change ->
                        if (change == AudioManager.AUDIOFOCUS_LOSS || change == AudioManager.AUDIOFOCUS_LOSS_TRANSIENT) {
                            onActivityPaused()
                        } else if (change == AudioManager.AUDIOFOCUS_GAIN) {
                            onActivityResumed()
                        }
                    }
                    .build()
            }
            focusRequest?.let { audioManager.requestAudioFocus(it) }
        } catch (_: Exception) {}
    }

    private fun abandonFocus() {
        try {
            focusRequest?.let { audioManager.abandonAudioFocusRequest(it) }
        } catch (_: Exception) {}
    }

    private fun cancelFade() {
        fadeRunnable?.let { mainHandler.removeCallbacks(it) }
        fadeRunnable = null
    }

    private fun handleFilmCompleted() {
        filmPlaying = false
        filmCompleted = true
        if (!finishingIntro) {
            executor.execute {
                val bed = synchronized(playerLock) { bedPlayer }
                if (bed != null && !finishingIntro) {
                    try {
                        val vol = if (introMuted) 0f else 0.42f
                        bed.setVolume(vol, vol)
                        if (!bed.isPlaying) bed.start()
                    } catch (_: Exception) {}
                }
            }
            mainHandler.post {
                emitEvent(mapOf(
                    "type" to "onb_audio",
                    "event" to "intro_pos",
                    "positionMs" to filmDurationMs,
                    "durationMs" to filmDurationMs,
                    "completed" to true
                ))
                emitEvent(mapOf("type" to "onb_audio", "event" to "intro_film_done"))
            }
        }
    }

    private fun prepareIntroInternal(lang: String) {
        val oldFilm: MediaPlayer?
        val oldBed: MediaPlayer?
        synchronized(playerLock) {
            if (filmPlayer != null && preparedLang == lang && !finishingIntro) return
            oldFilm = filmPlayer
            oldBed = bedPlayer
            filmPlayer = null
            bedPlayer = null
        }
        safeRelease(oldFilm)
        safeRelease(oldBed)

        val newFilm = loadPlayer("intro_film_$lang.m4a", isMusic = false)
        val newBed = loadPlayer("intro_bed.m4a", isMusic = true, looping = true)

        if (newFilm != null) {
            filmDurationMs = try { newFilm.duration.coerceAtLeast(1000) } catch (_: Exception) { 30000 }
            newFilm.setOnCompletionListener { handleFilmCompleted() }
        }

        synchronized(playerLock) {
            filmPlayer = newFilm
            bedPlayer = newBed
            preparedLang = lang
            finishingIntro = false
        }
    }

    fun prepareIntro(lang: String?) {
        val norm = normLang(lang)
        executor.execute { prepareIntroInternal(norm) }
    }

    fun startIntro(lang: String?) {
        val norm = normLang(lang)
        mainHandler.post { cancelFade() }
        executor.execute {
            stopCueInternal(emitDone = false)
            finishingIntro = false
            filmCompleted = false
            filmPausedPositionMs = 0
            filmPausedByLifecycle = false
            bedPausedByLifecycle = false

            prepareIntroInternal(norm)
            requestFocus()

            val fp = synchronized(playerLock) { filmPlayer }
            if (fp != null) {
                try {
                    fp.seekTo(0)
                    val v = if (introMuted) 0f else 1f
                    fp.setVolume(v, v)
                    fp.start()
                    filmPlaying = true
                    filmStartElapsedMs = SystemClock.elapsedRealtime()
                    mainHandler.post {
                        emitEvent(mapOf(
                            "type" to "onb_audio",
                            "event" to "intro_started",
                            "lang" to norm,
                            "durationMs" to filmDurationMs
                        ))
                        emitEvent(mapOf(
                            "type" to "onb_audio",
                            "event" to "intro_pos",
                            "positionMs" to 0,
                            "durationMs" to filmDurationMs,
                            "completed" to false
                        ))
                    }
                    startPositionTicker()
                } catch (_: Exception) {
                    filmPlaying = false
                    handleFilmCompleted()
                }
            } else {
                filmPlaying = false
                handleFilmCompleted()
            }
        }
    }

    fun switchIntroLanguage(lang: String?) {
        val norm = normLang(lang)
        if (norm == preparedLang) return
        executor.execute {
            val wasPlaying = filmPlaying && !filmCompleted && !finishingIntro
            val currentPos = if (wasPlaying) {
                synchronized(playerLock) {
                    try { filmPlayer?.currentPosition ?: 0 } catch (_: Exception) { 0 }
                }
            } else 0

            val oldFilm = synchronized(playerLock) { filmPlayer.also { filmPlayer = null } }
            safeRelease(oldFilm)

            val newFilm = loadPlayer("intro_film_$norm.m4a", isMusic = false)
            if (newFilm != null) {
                filmDurationMs = try { newFilm.duration.coerceAtLeast(1000) } catch (_: Exception) { 30000 }
                newFilm.setOnCompletionListener { handleFilmCompleted() }
            }

            synchronized(playerLock) {
                filmPlayer = newFilm
                preparedLang = norm
            }

            if (wasPlaying && newFilm != null) {
                try {
                    if (currentPos > 0) newFilm.seekTo(currentPos)
                    val v = if (introMuted) 0f else 1f
                    newFilm.setVolume(v, v)
                    newFilm.start()
                    filmPlaying = true
                    filmStartElapsedMs = SystemClock.elapsedRealtime() - currentPos.toLong()
                    startPositionTicker()
                } catch (_: Exception) {}
            }
        }
    }

    fun setIntroMuted(muted: Boolean) {
        introMuted = muted
        executor.execute {
            val fVol = if (muted) 0f else 1f
            val bVol = if (muted) 0f else 0.42f
            synchronized(playerLock) {
                try { filmPlayer?.setVolume(fVol, fVol) } catch (_: Exception) {}
                try { bedPlayer?.setVolume(bVol, bVol) } catch (_: Exception) {}
            }
        }
    }

    fun getIntroPositionMs(): Long {
        if (filmStartElapsedMs == 0L) return 0L
        if (filmCompleted) {
            return (SystemClock.elapsedRealtime() - filmStartElapsedMs).coerceAtLeast(filmDurationMs.toLong())
        }
        synchronized(playerLock) {
            val fp = filmPlayer
            if (fp != null) {
                try {
                    if (fp.isPlaying) {
                        val pos = fp.currentPosition
                        if (pos >= 0) return pos.toLong()
                    }
                } catch (_: Exception) {}
            }
        }
        return if (filmPausedByLifecycle) filmPausedPositionMs.toLong()
        else (SystemClock.elapsedRealtime() - filmStartElapsedMs).coerceAtLeast(0L)
    }

    fun finishIntro() {
        if (finishingIntro) return
        finishingIntro = true
        filmPlaying = false
        executor.execute {
            val oldYes = synchronized(playerLock) { yesPlayer.also { yesPlayer = null } }
            safeRelease(oldYes)

            val yp = loadPlayer("intro_yes.m4a", isMusic = false)
            yp?.setOnCompletionListener { mp ->
                executor.execute {
                    synchronized(playerLock) { if (yesPlayer === mp) yesPlayer = null }
                    safeRelease(mp)
                }
            }
            if (yp != null) {
                try {
                    val v = if (introMuted) 0f else 0.95f
                    yp.setVolume(v, v)
                    yp.start()
                    synchronized(playerLock) { yesPlayer = yp }
                } catch (_: Exception) {
                    safeRelease(yp)
                }
            }
        }

        mainHandler.post {
            cancelFade()
            val startAt = SystemClock.elapsedRealtime()
            val fadeMs = 1600L
            val stepMs = 64L
            val runnable = object : Runnable {
                override fun run() {
                    val t = ((SystemClock.elapsedRealtime() - startAt).toFloat() / fadeMs).coerceIn(0f, 1f)
                    val factor = (1f - t) * (1f - t)
                    executor.execute {
                        val fVol = if (introMuted) 0f else factor
                        val bVol = if (introMuted) 0f else 0.42f * factor
                        synchronized(playerLock) {
                            try { filmPlayer?.setVolume(fVol, fVol) } catch (_: Exception) {}
                            try { bedPlayer?.setVolume(bVol, bVol) } catch (_: Exception) {}
                        }
                    }
                    if (t < 1f && finishingIntro) {
                        mainHandler.postDelayed(this, stepMs)
                    } else {
                        fadeRunnable = null
                        stopIntroPlayers()
                    }
                }
            }
            fadeRunnable = runnable
            mainHandler.postDelayed(runnable, stepMs)
        }
    }

    private fun stopIntroPlayers() {
        executor.execute {
            val fp: MediaPlayer?
            val bp: MediaPlayer?
            synchronized(playerLock) {
                fp = filmPlayer
                bp = bedPlayer
                filmPlayer = null
                bedPlayer = null
                filmPlaying = false
                finishingIntro = false
            }
            safeRelease(fp)
            safeRelease(bp)
        }
    }

    fun playCue(cueId: String, lang: String?) {
        val norm = normLang(lang)
        val token = cueTokenGen.incrementAndGet()
        executor.execute {
            stopCueInternal(emitDone = true)
            requestFocus()
            activeCueId = cueId
            activeCueToken = token
            cuePausedByLifecycle = false

            val mp = loadPlayer("onb_${norm}_$cueId.m4a", isMusic = false)
            if (mp == null || token != cueTokenGen.get()) {
                safeRelease(mp)
                if (token == cueTokenGen.get()) {
                    activeCueId = null
                    activeCueToken = 0
                    cuePlaying = false
                    mainHandler.post {
                        emitEvent(mapOf(
                            "type" to "onb_audio",
                            "event" to "cue_error",
                            "cueId" to cueId,
                            "token" to token
                        ))
                    }
                }
                return@execute
            }

            val durMs = try { mp.duration.coerceAtLeast(1) } catch (_: Exception) { 1000 }
            activeCueDurationMs = durMs
            mp.setOnCompletionListener { finishedMp ->
                executor.execute {
                    if (token == cueTokenGen.get()) {
                        cuePlaying = false
                        synchronized(playerLock) { if (cuePlayer === finishedMp) cuePlayer = null }
                        activeCueId = null
                        mainHandler.post {
                            emitEvent(mapOf(
                                "type" to "onb_audio",
                                "event" to "cue_pos",
                                "cueId" to cueId,
                                "token" to token,
                                "positionMs" to durMs,
                                "durationMs" to durMs
                            ))
                            emitEvent(mapOf(
                                "type" to "onb_audio",
                                "event" to "cue_done",
                                "cueId" to cueId,
                                "token" to token,
                                "completed" to true
                            ))
                        }
                    }
                    safeRelease(finishedMp)
                }
            }

            try {
                val vol = if (cueMuted) 0f else 1f
                mp.setVolume(vol, vol)
                synchronized(playerLock) { cuePlayer = mp }
                mp.start()
                cuePlaying = true
                mainHandler.post {
                    emitEvent(mapOf(
                        "type" to "onb_audio",
                        "event" to "cue_start",
                        "cueId" to cueId,
                        "token" to token,
                        "positionMs" to 0,
                        "durationMs" to durMs
                    ))
                }
                startPositionTicker()
            } catch (_: Exception) {
                cuePlaying = false
                safeRelease(mp)
                if (token == cueTokenGen.get()) {
                    activeCueId = null
                    mainHandler.post {
                        emitEvent(mapOf(
                            "type" to "onb_audio",
                            "event" to "cue_error",
                            "cueId" to cueId,
                            "token" to token
                        ))
                    }
                }
            }
        }
    }

    fun setCueMuted(muted: Boolean) {
        cueMuted = muted
        executor.execute {
            val vol = if (muted) 0f else 1f
            synchronized(playerLock) {
                try { cuePlayer?.setVolume(vol, vol) } catch (_: Exception) {}
            }
        }
    }

    private fun stopCueInternal(emitDone: Boolean) {
        cuePlaying = false
        val oldCue = synchronized(playerLock) { cuePlayer.also { cuePlayer = null } }
        val prevId = activeCueId
        val prevTok = activeCueToken
        activeCueId = null
        activeCueToken = 0
        cuePausedByLifecycle = false
        safeRelease(oldCue)
        if (emitDone && prevId != null) {
            mainHandler.post {
                emitEvent(mapOf(
                    "type" to "onb_audio",
                    "event" to "cue_done",
                    "cueId" to prevId,
                    "token" to prevTok,
                    "completed" to false
                ))
            }
        }
    }

    fun stopCue() {
        cueTokenGen.incrementAndGet()
        executor.execute { stopCueInternal(emitDone = true) }
    }

    fun onActivityPaused() {
        executor.execute {
            synchronized(playerLock) {
                filmPlayer?.let { fp ->
                    try {
                        if (fp.isPlaying) {
                            filmPausedPositionMs = fp.currentPosition
                            fp.pause()
                            filmPausedByLifecycle = true
                            filmPlaying = false
                        }
                    } catch (_: Exception) {}
                }
                bedPlayer?.let { bp ->
                    try {
                        if (bp.isPlaying) {
                            bp.pause()
                            bedPausedByLifecycle = true
                        }
                    } catch (_: Exception) {}
                }
                cuePlayer?.let { cp ->
                    try {
                        if (cp.isPlaying) {
                            cp.pause()
                            cuePausedByLifecycle = true
                            cuePlaying = false
                        }
                    } catch (_: Exception) {}
                }
            }
        }
    }

    fun onActivityResumed() {
        executor.execute {
            var resumedAny = false
            synchronized(playerLock) {
                if (filmPausedByLifecycle && !finishingIntro) {
                    filmPlayer?.let { fp ->
                        try {
                            val v = if (introMuted) 0f else 1f
                            fp.setVolume(v, v)
                            fp.start()
                            filmPlaying = true
                            filmStartElapsedMs = SystemClock.elapsedRealtime() - filmPausedPositionMs.toLong()
                            resumedAny = true
                        } catch (_: Exception) {}
                    }
                    filmPausedByLifecycle = false
                }
                if (bedPausedByLifecycle && !finishingIntro) {
                    bedPlayer?.let { bp ->
                        try {
                            val v = if (introMuted) 0f else 0.42f
                            bp.setVolume(v, v)
                            bp.start()
                        } catch (_: Exception) {}
                    }
                    bedPausedByLifecycle = false
                }
                if (cuePausedByLifecycle) {
                    cuePlayer?.let { cp ->
                        try {
                            val v = if (cueMuted) 0f else 1f
                            cp.setVolume(v, v)
                            cp.start()
                            cuePlaying = true
                            resumedAny = true
                        } catch (_: Exception) {}
                    }
                    cuePausedByLifecycle = false
                }
            }
            if (resumedAny) startPositionTicker()
        }
    }

    fun stopAll() {
        cueTokenGen.incrementAndGet()
        mainHandler.post {
            posTickerActive = false
            mainHandler.removeCallbacks(posTickerRunnable)
            cancelFade()
        }
        executor.execute {
            val fp: MediaPlayer?
            val bp: MediaPlayer?
            val yp: MediaPlayer?
            val cp: MediaPlayer?
            synchronized(playerLock) {
                fp = filmPlayer
                bp = bedPlayer
                yp = yesPlayer
                cp = cuePlayer
                filmPlayer = null
                bedPlayer = null
                yesPlayer = null
                cuePlayer = null
                filmPlaying = false
                cuePlaying = false
                filmCompleted = false
                finishingIntro = false
                filmPausedByLifecycle = false
                bedPausedByLifecycle = false
                cuePausedByLifecycle = false
                activeCueId = null
                activeCueToken = 0
            }
            safeRelease(fp)
            safeRelease(bp)
            safeRelease(yp)
            safeRelease(cp)
            abandonFocus()
        }
    }

    fun release() {
        stopAll()
        try {
            executor.shutdown()
        } catch (_: Exception) {}
    }
}
