package com.musicd.mallard

import android.os.Handler
import android.os.Looper
import androidx.media3.common.MediaItem
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.MediaSource
import com.musicd.mallard.client.FormChange
import java.util.concurrent.CopyOnWriteArraySet

/**
 * The form tracks come in changing (item 302): off Lyrion's own subnet Opus, on it the files (Store.transcode, set by Away).
 * What fetches tracks listens, on the main thread: the tracks kept ahead are asked again at once in the new form (a fetch
 * in the old one given up), and the tracks queued after the playing one are queued again in it ([requeue]).
 */
internal object FormWatch {
    private val main = Handler(Looper.getMainLooper())
    private val listeners = CopyOnWriteArraySet<Runnable>()

    fun add(l: Runnable) { listeners.add(l) }
    fun remove(l: Runnable) { listeners.remove(l) }
    /** Store.transcode changed (Away). */
    fun changed() { for (l in listeners) main.post(l) }

    /**
     * Each track queued after the one playing in [p] that asks for another form than [form] (null: the file) and isn't held
     * whole in the phone's cache ([held], FormChange.again): put back in its place as [again] makes it (null: left as it is).
     * The number queued again.
     */
    fun requeue(p: ExoPlayer, form: String?, held: (String) -> Boolean, again: (MediaItem) -> MediaSource?): Int {
        var n = 0
        for (i in p.mediaItemCount - 1 downTo p.currentMediaItemIndex + 1) {
            val item = p.getMediaItemAt(i)
            val path = item.localConfiguration?.uri?.toString() ?: continue
            if (!FormChange.again(path, form, held)) continue
            val source = again(item) ?: continue
            p.removeMediaItem(i); p.addMediaSource(i, source); n++
        }
        return n
    }
}
