package com.musicd.mallard

import android.os.Handler
import androidx.annotation.OptIn
import android.os.Looper
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.DecoderReuseEvaluation
import androidx.media3.exoplayer.analytics.AnalyticsListener
import com.musicd.mallard.client.LocalQuality
import com.musicd.mallard.client.OpusGain
import com.musicd.mallard.client.PcmWords
import com.musicd.mallard.client.PhoneSeen
import com.musicd.mallard.client.PhoneStream
import com.musicd.mallard.client.ServerClient
import com.musicd.mallard.client.SignalNow
import com.musicd.mallard.client.phonePath
import java.util.concurrent.Executors

/**
 * THE PHONE'S HALF OF THE SIGNAL PATH (item 180, owner: "the phone can verify and confirm this back to the plugin"): what
 * the phone itself did, measured where it happens — the decoder Android chose and what it was given (the player's
 * analytics), what came out of it (WordsSink), the Opus header gain the item carries, the ReplayGain applied (TrackGain),
 * where the sound went (UsbAudioSink: the DAC's own stream, or Android's audio) and where the header gain was given back.
 * A few seconds into each track the plugin is told, and its answer (the whole path, ticked only when the phone's copy is
 * the plugin's file, byte for byte) is what Now playing shows. Only a track played from the plugin's own file
 * (/api/phone/file) is confirmed: Lyrion's bytes say nothing of a file.
 * ITEM 278: the decoder and the input (its OpusHead, its comments) are kept PER MEDIA PERIOD and read for the period that
 * plays — gapless, the next track's decoder is made before this one ends, so a value kept from the last decoder made
 * described the wrong track; and the phone's copy is sent once it is whole (asked again until then).
 */
@OptIn(UnstableApi::class)
internal object SignalCheck {
    /** One track's decoding: the decoder made for it and what it was given (sample format, OpusHead, comments). */
    private class Period { @Volatile var decoder: String? = null; @Volatile var input: Format? = null }
    private val periods = object : LinkedHashMap<Any, Period>(8, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<Any, Period>?) = size > 8
    }
    private fun periodOf(t: AnalyticsListener.EventTime): Period? {
        val uid = t.mediaPeriodId?.periodUid ?: return null
        return synchronized(periods) { periods.getOrPut(uid) { Period() } }
    }

    @Volatile private var pcm: String? = null
    @Volatile private var rate: Int? = null
    @Volatile private var channels: Int? = null
    @Volatile private var usb = false
    @Volatile private var outRate: Int? = null
    @Volatile private var outBits: Int? = null
    /** The samples held at full scale before the track decoding now began (PcmWords.clipped). */
    @Volatile private var clipBase = 0L
    /** The USB sink: where it gave the header gain back (UsbAudioSink.gainBack). */
    @Volatile var usbSink: UsbAudioSink? = null

    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()
    private var pending: Runnable? = null
    @Volatile private var asked: String? = null
    private var triesFor: String? = null
    private var tries = 0

    /** The decoder Android chose for each track, and what it was given. */
    val analytics = object : AnalyticsListener {
        override fun onAudioDecoderInitialized(eventTime: AnalyticsListener.EventTime, decoderName: String, initializedTimestampMs: Long, initializationDurationMs: Long) {
            periodOf(eventTime)?.decoder = nameOf(decoderName)
        }
        override fun onAudioInputFormatChanged(eventTime: AnalyticsListener.EventTime, format: Format, decoderReuseEvaluation: DecoderReuseEvaluation?) {
            val now = periodOf(eventTime) ?: return
            now.input = format
            // A decoder kept for this track (gapless, the same kind): no new one is made, so its name comes from here.
            decoderReuseEvaluation?.takeIf { it.result != DecoderReuseEvaluation.REUSE_RESULT_NO }?.let { now.decoder = nameOf(it.decoderName) }
        }
    }

    /** media3 names our libopus "libopus" + its version, "libopus 1.5.2". */
    private fun nameOf(decoder: String) = if (decoder.startsWith("libopuslibopus")) decoder.removePrefix("libopus") else decoder

    /** What came out of the decoder (WordsSink.configure). */
    fun decoded(f: Format) {
        pcm = PhoneSeen.pcmOf(f.pcmEncoding == C.ENCODING_PCM_FLOAT, when (f.pcmEncoding) {
            C.ENCODING_PCM_8BIT -> 8
            C.ENCODING_PCM_16BIT, C.ENCODING_PCM_16BIT_BIG_ENDIAN -> 16
            C.ENCODING_PCM_24BIT, C.ENCODING_PCM_24BIT_BIG_ENDIAN -> 24
            C.ENCODING_PCM_32BIT, C.ENCODING_PCM_32BIT_BIG_ENDIAN -> 32
            else -> null
        })
        rate = f.sampleRate.takeIf { it > 0 }; channels = f.channelCount.takeIf { it > 0 }
        clipBase = PcmWords.clipped
    }

    /** Where the sound went (UsbAudioSink.configure): the DAC's stream at [r]/[bits], or Android's audio at [r]. */
    fun out(toUsb: Boolean, r: Int?, bits: Int?) { usb = toUsb; outRate = r?.takeIf { it > 0 }; outBits = if (toUsb) bits else null }

    /**
     * What the phone did with what [p] plays now, from that track's own decoding (null until it is known); for Opus, the
     * MALLARD comment of the very copy it plays (item 184) and its header gain, said only by Mallard's own libopus.
     */
    fun seen(p: Player): PhoneSeen? {
        val tl = p.currentTimeline
        if (tl.isEmpty || p.currentPeriodIndex !in 0 until tl.periodCount) return null
        val now = synchronized(periods) { periods[tl.getUidOfPeriod(p.currentPeriodIndex)] } ?: return null
        val d = now.decoder ?: return null
        val f = now.input
        val opus = f?.sampleMimeType == MimeTypes.AUDIO_OPUS || d.contains("opus", ignoreCase = true)
        val head = if (opus && PhoneSeen.ownOpus(d)) PhoneSeen.headerGainDb(f?.initializationData?.firstOrNull()) else null
        val back = if (head == null || head == 0.0) null else if (usb) usbSink?.gainBack() else OpusGain.FLOAT to head
        return PhoneSeen(d, pcm, rate, channels, head, PhoneSeen.db(TrackGain.gain), usb, outRate, outBits,
            if (opus) PhoneSeen.markOf(comments(f)) else null, clipped = (PcmWords.clipped - clipBase).coerceAtLeast(0),
            gainBy = back?.first, gainBackDb = back?.second)
    }

    /** An Ogg file's comments ("KEY=value"), as Media3's Ogg reader passes them up in the format's metadata. */
    private fun comments(f: Format?): List<String> {
        val m = f?.metadata ?: return emptyList()
        return (0 until m.length()).mapNotNull { (m.get(it) as? androidx.media3.extractor.metadata.vorbis.VorbisComment)?.let { c -> "${c.key}=${c.value}" } }
    }

    /** A file of the phone's own (Music on Phone, a download): its actual quality, no path (item 180). */
    fun local(p: Player, id: String): SignalNow.Held? {
        val mime = (p as? androidx.media3.exoplayer.ExoPlayer)?.audioFormat?.sampleMimeType
        val text = LocalQuality.text(mime, pcm, rate) ?: return null
        val kind = if (text.startsWith("FLAC") || text.startsWith("ALAC") || text.startsWith("WAV")) "lossless" else "lossy"
        return SignalNow.Held(id, com.musicd.mallard.client.Format(kind, text), null)
    }

    /**
     * A few seconds into what [p] plays (its decoders settled on this track): the plugin told what the phone did, if the
     * track is the plugin's own file; [then] once its answer is held. Called on the main thread, at each change.
     */
    fun soon(p: Player, playerId: () -> String?, trackId: (MediaItem) -> String?, client: () -> ServerClient?, then: () -> Unit) {
        pending?.let { main.removeCallbacks(it) }
        val r = Runnable { pending = null; check(p, playerId, trackId, client, then) }
        pending = r
        main.postDelayed(r, SETTLE_MS)
    }

    private fun check(p: Player, playerId: () -> String?, trackId: (MediaItem) -> String?, client: () -> ServerClient?, then: () -> Unit) {
        if (!p.isPlaying) return
        val item = p.currentMediaItem ?: return
        val uri = item.localConfiguration?.uri?.toString() ?: return
        val form = SignalNow.formOf(uri) ?: return
        val tid = trackId(item) ?: return
        val key = "${item.mediaId}|$uri"
        if (key == asked) return
        if (p.duration > 0 && p.duration - p.currentPosition < 1_500) return   // its last moment: the decoders are on the next
        val player = playerId() ?: return
        val c = client() ?: return
        val again = { later(key, p, playerId, trackId, client, then) }
        val seen = seen(p) ?: return again()   // this track's decoder not known yet
        asked = key
        val cacheKey = PhoneStream.cacheKey(uri)
        io.execute {
            val whole = cacheKey?.let { StreamCache.copyOf(it) }
            runCatching { SignalNow.take(tid, c.phonePath(player, tid, form, seen.copy(whole = whole))) }
                .onSuccess { h ->
                    AppLog.line("SIGNAL", "track $tid as $form: ${h.signal?.lines?.firstOrNull() ?: "no path from the plugin"}" + if (whole == null) " (its copy not whole yet)" else "")
                    main.post(then)
                    if (whole == null) main.post { asked = null; again() }   // asked again once the copy is whole
                }
                .onFailure { asked = null; AppLog.line("SIGNAL", "the plugin wasn't told how track $tid plays: ${it.message}") }
        }
    }

    /** [key] asked again in a while (its decoder not known yet, or its copy not whole), a few times at most. Main thread. */
    private fun later(key: String, p: Player, playerId: () -> String?, trackId: (MediaItem) -> String?, client: () -> ServerClient?, then: () -> Unit) {
        if (triesFor != key) { triesFor = key; tries = 0 }
        if (++tries > MAX_TRIES) return
        pending?.let { main.removeCallbacks(it) }
        val r = Runnable { pending = null; check(p, playerId, trackId, client, then) }
        pending = r
        main.postDelayed(r, AGAIN_MS)
    }

    private const val SETTLE_MS = 2_500L
    private const val AGAIN_MS = 15_000L
    private const val MAX_TRIES = 20
}
