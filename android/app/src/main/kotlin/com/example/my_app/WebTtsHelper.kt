package com.ibrix.app

import android.content.Context
import android.media.AudioAttributes
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import java.util.Locale

class WebTtsHelper(
    context: Context,
    private val onEvent: (utteranceId: String, event: String) -> Unit
) : TextToSpeech.OnInitListener {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val appContext = context.applicationContext
    private var tts: TextToSpeech? = null
    private var initialized = false
    private var pendingSpeak: PendingSpeak? = null

    private data class PendingSpeak(
        val id: String,
        val text: String,
        val lang: String,
        val rate: Float,
        val pitch: Float,
        val volume: Float
    )

    init {
        try {
            tts = TextToSpeech(appContext, this)
        } catch (_: Exception) {
            tts = null
        }
    }

    override fun onInit(status: Int) {
        if (status != TextToSpeech.SUCCESS) {
            initialized = false
            pendingSpeak?.let {
                notifyEvent(it.id, "error")
                pendingSpeak = null
            }
            return
        }
        val engine = tts ?: return
        initialized = true
        try {
            engine.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
            )
        } catch (_: Exception) {
            // Keep default audio attributes if device rejects override.
        }
        engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(utteranceId: String?) {
                if (utteranceId != null) notifyEvent(utteranceId, "start")
            }

            override fun onDone(utteranceId: String?) {
                if (utteranceId != null) notifyEvent(utteranceId, "end")
            }

            @Deprecated("Deprecated in Java")
            override fun onError(utteranceId: String?) {
                if (utteranceId != null) notifyEvent(utteranceId, "error")
            }

            override fun onError(utteranceId: String?, errorCode: Int) {
                if (utteranceId != null) notifyEvent(utteranceId, "error")
            }

            override fun onStop(utteranceId: String?, interrupted: Boolean) {
                if (utteranceId != null) notifyEvent(utteranceId, "end")
            }
        })

        val queued = pendingSpeak
        pendingSpeak = null
        if (queued != null) {
            speakInternal(queued)
        }
    }

    fun speak(
        id: String,
        text: String,
        lang: String,
        rate: Float,
        pitch: Float,
        volume: Float
    ): Boolean {
        val cleaned = text.trim()
        if (cleaned.isEmpty()) {
            notifyEvent(id, "end")
            return true
        }
        val request = PendingSpeak(
            id = id,
            text = cleaned,
            lang = lang.trim(),
            rate = rate.coerceIn(0.2f, 3.0f),
            pitch = pitch.coerceIn(0.5f, 2.0f),
            volume = volume.coerceIn(0.0f, 1.0f)
        )
        if (tts == null) {
            try {
                tts = TextToSpeech(appContext, this)
            } catch (_: Exception) {
                notifyEvent(id, "error")
                return false
            }
        }
        if (!initialized) {
            pendingSpeak = request
            return true
        }
        return speakInternal(request)
    }

    private fun speakInternal(request: PendingSpeak): Boolean {
        val engine = tts ?: run {
            notifyEvent(request.id, "error")
            return false
        }
        return try {
            val locale = resolveLocale(engine, request.lang, request.text)
            if (locale != null) {
                engine.language = locale
            }
            engine.setSpeechRate(request.rate)
            engine.setPitch(request.pitch)
            val params = android.os.Bundle().apply {
                putFloat(TextToSpeech.Engine.KEY_PARAM_VOLUME, request.volume)
            }
            val result = engine.speak(
                request.text,
                TextToSpeech.QUEUE_FLUSH,
                params,
                request.id
            )
            if (result != TextToSpeech.SUCCESS) {
                notifyEvent(request.id, "error")
                false
            } else {
                true
            }
        } catch (_: Exception) {
            notifyEvent(request.id, "error")
            false
        }
    }

    private fun resolveLocale(
        engine: TextToSpeech,
        requestedLang: String,
        text: String
    ): Locale? {
        val candidates = mutableListOf<Locale>()
        if (requestedLang.isNotEmpty()) {
            val normalized = requestedLang.replace('_', '-')
            candidates.add(Locale.forLanguageTag(normalized))
            val primary = normalized.substringBefore('-').lowercase(Locale.ROOT)
            if (primary == "en") {
                candidates.add(Locale.US)
                candidates.add(Locale.UK)
                candidates.add(Locale.ENGLISH)
            } else if (primary == "ar") {
                candidates.add(Locale.forLanguageTag("ar-SA"))
                candidates.add(Locale.forLanguageTag("ar"))
            }
        }
        val hasArabic = text.any { it in '\u0600'..'\u06FF' }
        if (hasArabic) {
            candidates.add(Locale.forLanguageTag("ar-SA"))
            candidates.add(Locale.forLanguageTag("ar"))
        } else {
            candidates.add(Locale.US)
            candidates.add(Locale.ENGLISH)
        }
        for (locale in candidates) {
            val status = try {
                engine.isLanguageAvailable(locale)
            } catch (_: Exception) {
                TextToSpeech.LANG_NOT_SUPPORTED
            }
            if (status >= TextToSpeech.LANG_AVAILABLE) {
                return locale
            }
        }
        return null
    }

    fun stop() {
        pendingSpeak = null
        try {
            tts?.stop()
        } catch (_: Exception) {
            // Ignore stop failures during teardown.
        }
    }

    fun getVoices(): List<Map<String, Any>> {
        val engine = tts
        val voices = try {
            if (initialized && engine != null) engine.voices else null
        } catch (_: Exception) {
            null
        }
        if (voices.isNullOrEmpty()) {
            return listOf(
                mapOf(
                    "name" to "IBRIX English",
                    "lang" to "en-US",
                    "default" to true
                ),
                mapOf(
                    "name" to "IBRIX Arabic",
                    "lang" to "ar-SA",
                    "default" to false
                )
            )
        }
        return voices
            .filter { !it.isNetworkConnectionRequired }
            .take(24)
            .mapIndexed { index, voice ->
                mapOf(
                    "name" to voice.name,
                    "lang" to voice.locale.toLanguageTag(),
                    "default" to (index == 0)
                )
            }
    }

    fun dispose() {
        stop()
        try {
            tts?.shutdown()
        } catch (_: Exception) {
            // Ignore shutdown errors.
        }
        tts = null
        initialized = false
    }

    private fun notifyEvent(id: String, event: String) {
        mainHandler.post { onEvent(id, event) }
    }
}
