package com.musicd.mallard

import android.content.Context
import android.util.Log
import androidx.annotation.OptIn
import androidx.media3.common.util.UnstableApi
import androidx.media3.database.StandaloneDatabaseProvider
import androidx.media3.datasource.cache.Cache
import androidx.media3.datasource.cache.CacheEvictor
import androidx.media3.datasource.cache.CacheSpan
import androidx.media3.datasource.cache.ContentMetadata
import androidx.media3.datasource.cache.SimpleCache
import com.musicd.mallard.client.PhoneSeen
import java.io.File
import java.security.MessageDigest
import java.util.TreeSet

/**
 * This phone playing: tracks kept on the phone ahead of time (Mandarin's StreamCache; PhoneAhead fetches into it, and
 * com.musicd.mallard.client.CachePlan says which). One cache for the app's process, in the app's own storage. Each track
 * is kept under its LMS id and form ("t12:orig", "t12:opus"). When the space chosen in Settings → Away from home → This
 * phone runs out, the tracks played longest ago go first; nothing else removes them, so a track played again is here.
 */
@OptIn(UnstableApi::class)
object StreamCache {
    private const val TAG = "StreamCache"
    private const val GB = 1024L * 1024 * 1024

    @Volatile private var cache: SimpleCache? = null
    private val evictor = LruEvictor()

    @Synchronized
    fun get(c: Context): SimpleCache {
        cache?.let { return it }
        val app = c.applicationContext
        evictor.maxBytes = Store.cacheGb(app) * GB
        val dir = File(app.filesDir, "stream-cache")
        return SimpleCache(dir, evictor, StandaloneDatabaseProvider(app)).also { cache = it }
    }

    /** The size limit changed in Settings: applied now (the oldest go if it shrank). */
    fun setLimit(c: Context, gb: Int) {
        evictor.maxBytes = gb * GB
        runCatching { evictor.trim(get(c)) }
    }

    /** A track wholly on the phone under [key]. */
    fun complete(c: Context, key: String): Boolean = runCatching {
        val sc = get(c)
        val len = ContentMetadata.getContentLength(sc.getContentMetadata(key))
        len > 0 && sc.isCached(key, 0, len)
    }.getOrDefault(false)

    private val copies = object : LinkedHashMap<String, PhoneSeen.Copy>(16, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, PhoneSeen.Copy>?) = size > 32
    }

    /**
     * The copy under [key] once it is wholly here (item 278): its length and SHA-256/SHA-1, read from the cache's own files,
     * for the plugin to compare with the file it sent; null while only part of it is here (or no cache is open). Off the
     * main thread: a hi-res track is hundreds of MB.
     */
    fun copyOf(key: String): PhoneSeen.Copy? = runCatching { read(key) }.getOrNull()

    private fun read(key: String): PhoneSeen.Copy? {
        val sc = cache ?: return null
        val len = ContentMetadata.getContentLength(sc.getContentMetadata(key))
        if (len <= 0 || !sc.isCached(key, 0, len)) return null
        synchronized(copies) { copies[key] }?.takeIf { it.bytes == len }?.let { return it }
        val s256 = MessageDigest.getInstance("SHA-256")
        val s1 = MessageDigest.getInstance("SHA-1")
        val buf = ByteArray(1 shl 16)
        var at = 0L
        for (span in sc.getCachedSpans(key)) {   // in order of position
            val f = span.file ?: return null
            if (span.position != at) return null
            f.inputStream().use { ins ->
                var left = span.length
                while (left > 0) {
                    val n = ins.read(buf, 0, minOf(buf.size.toLong(), left).toInt())
                    if (n < 0) return null
                    s256.update(buf, 0, n); s1.update(buf, 0, n); left -= n
                }
            }
            at += span.length
        }
        if (at != len) return null
        return PhoneSeen.Copy(len, hex(s256.digest()), hex(s1.digest())).also { synchronized(copies) { copies[key] = it } }
    }

    private fun hex(b: ByteArray) = b.joinToString("") { "%02x".format(it) }

    /** The track under [key] let go: a copy that wouldn't play is never played again from here (fetched afresh). */
    fun remove(c: Context, key: String) { runCatching { get(c).removeResource(key) }.onFailure { Log.w(TAG, "couldn't let $key go", it) } }

    fun usedBytes(c: Context): Long = runCatching { get(c).cacheSpace }.getOrDefault(0L)

    /** Everything removed (tracks being written just now are left to finish). */
    fun clear(c: Context) {
        val sc = runCatching { get(c) }.getOrNull() ?: return
        for (k in sc.keys.toList()) runCatching { sc.removeResource(k) }.onFailure { Log.i(TAG, "kept $k: ${it.message}") }
    }

    /**
     * Least recently used first, like Media3's own, but with a limit that can
     * change while the cache is open (Settings).
     */
    private class LruEvictor : CacheEvictor {
        @Volatile var maxBytes = 2 * GB
        private var size = 0L
        private val spans = TreeSet<CacheSpan> { a, b ->
            val t = a.lastTouchTimestamp.compareTo(b.lastTouchTimestamp)
            if (t != 0) t else a.compareTo(b)
        }

        override fun requiresCacheSpanTouches() = true
        override fun onCacheInitialized() {}

        override fun onStartFile(cache: Cache, key: String, position: Long, length: Long) {
            if (length != C_LENGTH_UNSET) evict(cache, length)
        }

        @Synchronized override fun onSpanAdded(cache: Cache, span: CacheSpan) {
            spans.add(span); size += span.length
            evict(cache, 0)
        }
        @Synchronized override fun onSpanRemoved(cache: Cache, span: CacheSpan) {
            if (spans.remove(span)) size -= span.length
        }
        @Synchronized override fun onSpanTouched(cache: Cache, oldSpan: CacheSpan, newSpan: CacheSpan) {
            onSpanRemoved(cache, oldSpan); onSpanAdded(cache, newSpan)
        }

        fun trim(cache: Cache) = evict(cache, 0)

        @Synchronized private fun evict(cache: Cache, needed: Long) {
            while (size + needed > maxBytes && spans.isNotEmpty()) {
                val oldest = spans.first()
                runCatching { cache.removeSpan(oldest) }
                // Not taken out (already gone from the cache): forget it, or this never ends.
                if (spans.isNotEmpty() && spans.first() === oldest && spans.remove(oldest)) size -= oldest.length
            }
        }

        companion object { const val C_LENGTH_UNSET = -1L }
    }
}
