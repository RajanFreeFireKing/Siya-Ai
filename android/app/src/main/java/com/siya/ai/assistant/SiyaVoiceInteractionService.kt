package com.siya.ai.assistant

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.service.voice.VoiceInteractionService
import android.service.voice.VoiceInteractionSession
import android.service.voice.VoiceInteractionSessionService
import com.siya.ai.service.SiyaService
import com.siya.ai.ui.main.MainActivity

/**
 * Registers Siya cleanly as an Android Digital Assistant (`ROLE_ASSISTANT`)
 * so Android Settings -> Default Digital Assistant App lists and binds Siya.
 */
class SiyaVoiceInteractionService : VoiceInteractionService() {
    companion object {
        @Volatile
        var isBoundReady: Boolean = false
    }

    override fun onReady() {
        super.onReady()
        isBoundReady = true
    }

    override fun onShutdown() {
        isBoundReady = false
        super.onShutdown()
    }
}

class SiyaVoiceInteractionSessionService : VoiceInteractionSessionService() {
    override fun onNewSession(args: Bundle?): VoiceInteractionSession {
        return SiyaVoiceInteractionSession(this)
    }
}

class SiyaVoiceInteractionSession(private val hostContext: Context) : VoiceInteractionSession(hostContext) {
    override fun onShow(args: Bundle?, showFlags: Int) {
        super.onShow(args, showFlags)
        val started = SiyaService.send(hostContext, SiyaService.ACTION_START, "assist")
        if (!started) {
            try {
                hostContext.startActivity(
                    Intent(hostContext, MainActivity::class.java)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                )
            } catch (_: Exception) {}
        }
        hide()
    }
}
