package com.musicd.mallard.client

import org.json.JSONObject

/**
 * WHAT CHANGED, AS IT CHANGES (bug-list item 276d): the bookkeeping for Lyrion's event channel (GET /api/events, the
 * plugin's Events.pm), the same rules as the web page's public/live-events.js core(); LiveTest runs lib/live-cases.json,
 * the table the web test runs too. Change one copy, change both.
 *
 * The channel only says WHICH player changed (or the players list, the library). Each screen asks its own route again,
 * so what it shows is always that answer. A poll loop asks [due] before it sleeps, and sleeps [delay]:
 *  - while the channel is up, QUIET_MS (a safety net): an event for its room wakes it at once;
 *  - an event that came while the loop was out asking is KEPT (a count per player; per loop, what it last saw), and its
 *    next [due] says "now": a change made after the answer was read is never left for the safety net;
 *  - a hello (every connection), a gap in the numbers, the players list changing and the channel dropping all count as
 *    "everything changed": every loop asks once.
 * Thread-safe: the reader thread notes, the screens' loops ask.
 */
class Live {
    data class Event(val seq: Int, val player: String?, val what: List<String>, val resync: Boolean = false, val why: String = "")

    private var up = false
    private var boot = ""
    private var seq = -1
    private var all = 0
    private val changes = HashMap<String, Int>()
    private val seen = HashMap<String, Pair<Int, Int>>()

    val isUp: Boolean @Synchronized get() = up

    /** One `data:` line's JSON: what to hand on, or null. Everything changed: [Event.resync]. */
    @Synchronized fun note(j: JSONObject?): Event? {
        if (j == null) return null
        if (j.optBoolean("hello")) {
            val fresh = j.optString("boot") != boot
            up = true; boot = j.optString("boot"); seq = j.optInt("seq", 0); all++
            return Event(seq, null, emptyList(), resync = true, why = if (fresh) "hello" else "hello again")
        }
        val n = j.opt("seq") as? Number ?: return null
        val s = n.toInt()
        if (!up || s <= seq) return null   // before a hello, or already heard
        val gap = s != seq + 1
        seq = s
        if (gap) { all++; return Event(s, null, emptyList(), resync = true, why = "gap") }
        val player = if (j.isNull("player")) null else j.optString("player").ifEmpty { null }
        val what = j.optJSONArray("what")?.let { a -> (0 until a.length()).map { a.optString(it) } } ?: emptyList()
        if (player != null) changes[player] = (changes[player] ?: 0) + 1
        if ("players" in what) all++   // the list itself: every screen's room may have moved
        return Event(s, player, what)
    }

    /** The channel gone: true the first time (every loop then asks at once, and sleeps its own time again). */
    @Synchronized fun down(): Boolean { if (!up) return false; up = false; all++; return true }

    /** Whether loop [who] following [zone] should ask now (counted as asked). Each loop keeps its own count, so two loops
     *  on one room (a screen and the notification's service) both hear of a change. */
    @Synchronized fun due(zone: String?, who: String = ""): Boolean {
        val z = zone ?: ""
        val k = "$who|$z"
        val n = changes[z] ?: 0
        val (a, c) = seen[k] ?: (0 to 0)
        val now = a < all || c < n
        if (now) seen[k] = all to n
        return now
    }

    /** A loop's sleep: its own [ms] while the channel is down, at least QUIET_MS while it is up. */
    @Synchronized fun delay(ms: Long): Long = if (up) maxOf(ms, QUIET_MS) else ms

    companion object {
        const val QUIET_MS = 30_000L
        const val AGAIN_MS = 30_000L   // refused or not there: asked again this much later
        const val PATH = "/api/events"
    }
}
