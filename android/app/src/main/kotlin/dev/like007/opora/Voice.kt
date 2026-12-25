package dev.like007.opora

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.ToneGenerator
import android.speech.tts.TextToSpeech
import java.util.Locale

/** Голос и сигналы тренировки: системный синтез речи, без сторонних библиотек. */
object Voice : TextToSpeech.OnInitListener {
    private var tts: TextToSpeech? = null
    private var ready: Boolean? = null
    private var pending: String? = null
    private var tone: ToneGenerator? = null
    private val waiting = mutableListOf<(Boolean) -> Unit>()

    private var lang = "ru-RU"

    private fun use(tag: String) {
        if (tag == lang) return
        lang = tag
        val t = tts ?: return
        if (ready != null) ready = t.setLanguage(Locale.forLanguageTag(tag)) >= TextToSpeech.LANG_AVAILABLE
    }

    /** Есть ли в телефоне голос нужного языка. Ответ приходит после запуска синтезатора. */
    fun check(c: Context, tag: String, f: (Boolean) -> Unit) {
        use(tag)
        ready?.let { return f(it) }
        waiting.add(f)
        start(c)
    }

    fun say(c: Context, text: String, tag: String) {
        use(tag)
        when (ready) {
            true -> tts?.speak(text, TextToSpeech.QUEUE_FLUSH, null, "cue")
            false -> {}
            null -> {
                pending = text
                start(c)
            }
        }
    }

    private fun start(c: Context) {
        if (tts == null) tts = TextToSpeech(c.applicationContext, this)
    }

    override fun onInit(status: Int) {
        val t = tts ?: return
        val ok = status == TextToSpeech.SUCCESS &&
            t.setLanguage(Locale.forLanguageTag(lang)) >= TextToSpeech.LANG_AVAILABLE
        if (ok) {
            t.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
            )
            pending?.let { t.speak(it, TextToSpeech.QUEUE_FLUSH, null, "cue") }
        }
        ready = ok
        pending = null
        waiting.forEach { it(ok) }
        waiting.clear()
    }

    /** Короткий сигнал отсчёта или длинный в конце. Идёт по каналу музыки, поэтому слышен в наушниках. */
    fun beep(long: Boolean) {
        try {
            val g = tone ?: ToneGenerator(AudioManager.STREAM_MUSIC, 70).also { tone = it }
            g.startTone(if (long) ToneGenerator.TONE_PROP_BEEP2 else ToneGenerator.TONE_PROP_BEEP, if (long) 450 else 110)
        } catch (_: RuntimeException) {
            tone = null
        }
    }

    fun hush() {
        pending = null
        tts?.stop()
    }

    fun release() {
        tts?.shutdown()
        tts = null
        ready = null
        pending = null
        waiting.clear()
        tone?.release()
        tone = null
    }
}
