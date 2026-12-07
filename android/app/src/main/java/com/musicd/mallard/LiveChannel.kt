package com.musicd.mallard

import android.content.Context
import com.musicd.mallard.client.Live
import com.musicd.mallard.client.Offline
import com.musicd.mallard.client.ServerLogin
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withTimeoutOrNull
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL

/**
 * Lyrion's event channel, read once for the whole app (bug-list item 276d; the plugin's Events.pm, core [Live] for the
 * bookkeeping, the web page's live-events.js the same). It says WHICH player changed, never what changed: the screens'
 * room loops (followRoom) and the notification's service ask their own routes again, so what they show is always that
 * answer. A loop waits with [await] (coroutines) or [due] + [delay] (the service's thread):
 *   - while the channel is up, it sleeps Live.QUIET_MS and an event for its room wakes it at once;
 *   - a change that came while it was out asking makes its next wait return at once (core Live.due, per loop);
 *   - down (no plugin, refused, no network, Lyrion restarting): it sleeps its own 2 s / 6 s, as before.
 * The channel is open only while someone holds it ([hold]/[release]: the app on screen, the service running). Connected,
 * dropped, refused, a gap: each goes to the app's log (AppLog "LIVE"), and so to the diagnostic log.
 */
internal object LiveChannel {
    val live = Live()

    /** One more on every message and every drop: what [await]'s waiters look at. */
    private val pulse = MutableStateFlow(0L)

    private val holds = HashMap<String, Int>()
    private var app: Context? = null
    private var thread: Thread? = null
    @Volatile private var conn: HttpURLConnection? = null

    /** [who] holds the channel open (counted: two screens holding is two releases). */
    fun hold(context: Context, who: String) {
        synchronized(this) {
            app = context.applicationContext
            holds[who] = (holds[who] ?: 0) + 1
            if (thread?.isAlive == true) return
            thread = Thread({ read() }, "live-channel").apply { isDaemon = true; start() }
        }
        AppLog.line("LIVE", "held by $who")
    }

    fun release(who: String) {
        val none = synchronized(this) {
            val n = (holds[who] ?: 0) - 1
            if (n > 0) holds[who] = n else holds.remove(who)
            holds.isEmpty()
        }
        if (none) { runCatching { conn?.disconnect() }; AppLog.line("LIVE", "released by $who: closed") }
    }

    private fun held(): Boolean = synchronized(this) { holds.isNotEmpty() }

    /** Whether loop [who] on [zone] should ask now: for a thread's own sleep (the service). */
    fun due(zone: String?, who: String): Boolean = live.due(zone, who)

    /** A coroutine loop's sleep: [ms] (Live.QUIET_MS while up), or until a change to [zone] (or everything). */
    suspend fun await(zone: String, who: String, ms: Long) {
        withTimeoutOrNull(live.delay(ms)) { pulse.first { live.due(zone, who) } }
    }

    private fun bump() { synchronized(pulse) { pulse.value = pulse.value + 1 } }

    private fun lost(why: String) {
        if (live.down()) { AppLog.line("LIVE", "dropped ($why): the screens poll until it is back"); bump() }
    }

    private fun read() {
        var refused = 0
        while (held()) {
            val ctx = app ?: break
            if (Offline.gate || !Net.hasNetwork(ctx)) { lost("no network"); nap(2_000); continue }
            val outcome = runCatching {
                val client = Store.client(ctx) ?: throw IllegalStateException("no server chosen")
                val base = client.address.baseUrl
                val c = URL(base + Live.PATH).openConnection() as HttpURLConnection
                conn = c
                c.connectTimeout = 10_000; c.readTimeout = 45_000   // Lyrion's side pings every 15 s
                c.setRequestProperty("Accept", "text/event-stream")
                ServerLogin.headerFor(c.url.toString(), base)?.let { c.setRequestProperty("Authorization", it) }
                val code = c.responseCode
                if (code == 404 || code == 503) { refused = code; return@runCatching }   // an older plugin, or too many open
                if (code != 200) throw IllegalStateException("HTTP $code")
                refused = 0
                BufferedReader(InputStreamReader(c.inputStream, Charsets.UTF_8)).use { r ->
                    while (held()) {
                        val line = r.readLine() ?: break
                        if (!line.startsWith("data:")) continue
                        val ev = live.note(runCatching { JSONObject(line.removePrefix("data:").trim()) }.getOrNull()) ?: continue
                        if (ev.resync) AppLog.line("LIVE", if (ev.why == "gap") "a gap at #${ev.seq}: every screen asks again" else "connected (${ev.why}, #${ev.seq})")
                        bump()
                    }
                }
            }
            conn = null
            if (refused != 0) {
                lost(if (refused == 404) "Lyrion's Mallard has no event channel (an older version)" else "refused: too many open")
                nap(Live.AGAIN_MS); continue
            }
            lost(outcome.exceptionOrNull()?.message ?: "ended")
            if (held()) nap(2_000)
        }
        synchronized(this) { thread = null }
        lost("closed")
        // Held again while this thread was ending: start another.
        val ctx = app
        if (held() && ctx != null) synchronized(this) { if (thread == null) thread = Thread({ read() }, "live-channel").apply { isDaemon = true; start() } }
    }

    private fun nap(ms: Long) {
        val until = System.currentTimeMillis() + ms
        while (held() && System.currentTimeMillis() < until) { try { Thread.sleep(250) } catch (e: InterruptedException) { return } }
    }
}
