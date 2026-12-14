package com.musicd.mallard.client

import org.json.JSONObject

/*
 * AUDIO TIME-MACHINE ON HOME (bug-list item 311; owner, 14 Dec: "I added the separate ATM plugin, but the UI is missing from
 * the home screen of mallard"). Audio Time-Machine is the owner's own Lyrion plugin; the Mallard plugin asks it for the room
 * (GET /api/lms/player/<id>/timemachine, ApiTimeMachine.pm) and a tap starts one of its ways to play there (POST { play }).
 * The page's public/home-timemachine.js draws the same row in the same words (TimeMachineTest and lib/timemachine.test.js).
 */

/** One of its ways to play: [id] is what a tap sends. */
data class TimeMachineTile(val id: String, val title: String, val subtitle: String)

/** Whether Lyrion [have]s the plugin, the way [active] on the room (a tile id, "station", or null), its [note] and [tiles]. */
data class TimeMachine(val have: Boolean, val active: String?, val note: String?, val tiles: List<TimeMachineTile>) {
    /** Whether the row shows: never without the plugin (or from an older plugin or a server, which answer nothing). */
    val shown: Boolean get() = have && tiles.isNotEmpty()

    /** The tiles drawn: a Stop after them while one plays. */
    val drawn: List<TimeMachineTile> get() = if (active != null) tiles + TimeMachineTile("stop", STOP, STOP_NOTE) else tiles

    /** Whether tile [id] is the one playing ("station": a station the room started elsewhere, any of them). */
    fun lit(id: String): Boolean = active != null && (active == id || (active == "station" && STATION.containsMatchIn(id)))

    companion object {
        const val HEAD = "Audio Time-Machine"
        const val STOP = "Stop"
        const val STOP_NOTE = "Adds no more"
        const val STOPPED = "Audio Time-Machine adds no more"
        fun starting(title: String) = "Starting $title…"
        fun nothing(title: String) = "Audio Time-Machine found nothing for $title in your library"
        private val STATION = Regex("_\\d0s$")
        val NONE = TimeMachine(false, null, null, emptyList())

        /** The plugin's answer; nothing (an older plugin, a server) is no row. */
        fun parse(j: JSONObject?): TimeMachine {
            if (j == null) return NONE
            fun str(o: JSONObject, k: String) = o.takeIf { it.has(k) && !it.isNull(k) }?.optString(k)?.takeIf { it.isNotEmpty() }
            val tiles = j.optJSONArray("tiles")?.let { a ->
                (0 until a.length()).mapNotNull { i -> a.optJSONObject(i)?.let { o -> TimeMachineTile(o.optString("id"), o.optString("title"), o.optString("subtitle")).takeIf { it.id.isNotEmpty() && it.title.isNotEmpty() } } }
            }.orEmpty()
            return TimeMachine(j.optBoolean("have"), str(j, "active"), str(j, "note"), tiles)
        }

        /** What a tap sends. */
        fun body(id: String): JSONObject = JSONObject().put("play", id)
    }
}

fun ServerClient.timeMachine(player: String): TimeMachine = TimeMachine.parse(getJson("/api/lms/player/" + java.net.URLEncoder.encode(player, "UTF-8") + "/timemachine", 30_000))
fun ServerClient.startTimeMachine(player: String, id: String): JSONObject = post("/api/lms/player/" + java.net.URLEncoder.encode(player, "UTF-8") + "/timemachine", TimeMachine.body(id), 30_000)
