package com.musicd.mallard.client

import org.json.JSONArray
import org.json.JSONObject

/**
 * THE LIST GOES WITH THE PHONE, HOME AND AWAY (owner, 3 Dec, bug-list item 144; the plugin's ApiPhoneHand.pm), AS THE
 * OWNER SETS IT (item 219, the plugin's Transfer.pm; Settings → Audio devices). Leaving home, the phone takes the queue of
 * the LAST ZONE THAT PLAYED, playing or not ([TAKE]), onto its own list (item 143) at the same track and place, and holds it
 * NOT PLAYING ("transferring the queue is correct, but not playing"); once it holds it, the zone is stopped and cleared
 * only if Stop Transfer Zone Playing is on ([TAKEN]). Coming home with a list taken or played on this trip, the default
 * home zone is given it at that track, NOT playing ([GIVE]; item 166), and the phone stops, keeping its list and place —
 * unless that zone plays something else by then (someone at home is listening: it is left to it, and the phone says so,
 * [stayed]). Whether or not a zone took it, the list becomes THIS PHONE's queue at home ([here], item 221): the one it
 * came back with, never the one Lyrion kept from before it left. Each way can be switched off ([Prefs]). The room is
 * never this phone's own player.
 */
object Handover {
    const val TAKE = "/api/phone/take"
    const val TAKEN = "/api/phone/taken"
    const val GIVE = "/api/phone/give"
    /** Away only counts as LEAVING home when the phone was home this recently (not the app opened already away). */
    const val LEFT_MS = 10 * 60_000L

    /**
     * Whether going away now is leaving home: the phone was seen at home ([homeAt], 0 for never since the app started)
     * within [LEFT_MS]. Opened away, the phone never takes a room's music — someone at home may be listening to it.
     */
    fun leaving(homeAt: Long, now: Long): Boolean = homeAt > 0 && now - homeAt in 0..LEFT_MS

    /** The room the list comes from or goes to: the one kept for home, never this phone's own player ([own]). */
    fun room(home: String?, own: String): String? = home?.trim()?.takeIf { it.isNotEmpty() && it != own }

    fun ask(deviceId: String, room: String): JSONObject = JSONObject().put("device_id", deviceId).put("room", room)

    /** The phone's list for the room: its tracks by id, the one playing ([index]) and how far in it is ([ms]). */
    fun give(deviceId: String, room: String, items: List<PhoneItem>, index: Int, ms: Long): JSONObject =
        ask(deviceId, room).put("ids", JSONArray(items.map { it.id })).put("index", index).put("ms", ms.coerceAtLeast(0))

    /** [TAKE] for THIS PHONE's own queue (item 306): This phone is one zone, home or away, whatever the switches say. */
    fun own(ask: JSONObject): JSONObject = JSONObject(ask.toString()).put("own", true)

    /** What going away does with This phone's queue (item 306, [away]). */
    enum class Away { HOLD, PLAYS_ON, KEEP, ASK_OWN, NOTHING }

    /**
     * THIS PHONE IS ONE ZONE, HOME OR AWAY, ON THE SERVER'S SUBNET OR NOT (owner, 14 Dec, item 306). Going away, after
     * [TAKE]'s answer [j] (null: not leaving home, or no answer): This phone's own player PLAYING (Lyrion's stream to it)
     * plays on — PLAYS_ON, nothing taken; a list given is held (HOLD) — unless it is This phone's own queue and the phone's
     * own list is [newer] (taken or played away and not yet given home: a Wi-Fi that came and went, the app restarted
     * away), which is then kept (KEEP); with nothing given, the newer list is kept too, else This phone's own queue is
     * asked for (ASK_OWN) — never twice (an answer about This phone's own player says `own`: NOTHING).
     */
    fun away(j: JSONObject?, newer: Boolean): Away {
        val own = j?.optBoolean("own", false) == true
        return when {
            j?.optBoolean("plays", false) == true -> Away.PLAYS_ON
            j != null && taken(j) != null && !(own && newer) -> Away.HOLD
            newer -> Away.KEEP
            own -> Away.NOTHING
            else -> Away.ASK_OWN
        }
    }

    /** What coming home does with This phone (item 308, [home]). */
    enum class Home { PLAYS_ON, ITS_QUEUE, ROOM }

    /**
     * COMING HOME TO THIS PHONE (owner, 14 Dec, item 308: "paused, turned off Wi-Fi, the queue completely disappeared…
     * turned on Wi-Fi and still no queue"). This phone the room at home as the phone left ([wasHere]): it stays the room and
     * its player is never said goodbye to — Lyrion's stream to it plays on (PLAYS_ON), or, the phone's own list playing
     * away ([ownList]), that list ends (kept) and This phone is Lyrion's player at home again, its queue waiting for Play
     * (ITS_QUEUE). Else the screens go back to the room kept for home and This phone's player stops (ROOM).
     */
    fun home(wasHere: Boolean, ownList: Boolean): Home = when { !wasHere -> Home.ROOM; ownList -> Home.ITS_QUEUE; else -> Home.PLAYS_ON }

    /**
     * Where the trip's list goes home (item 308): This phone's own queue always ("here", item 221), and a room as item 219
     * sets it ("room") — not when This phone was the room at home ([wasHere]): it is the same zone, so its list comes back
     * to it and to no room.
     */
    fun homeGives(wasHere: Boolean): List<String> = if (wasHere) listOf("here") else listOf("room", "here")

    /** [give]'s list for this phone's OWN player at home instead of a zone (item 221): given whatever the switches say. */
    fun here(give: JSONObject): JSONObject = JSONObject(give.toString()).put("here", true)

    /** Said when no zone took the list home, [why] the plugin's words ("DietPi-Squeezelite is playing"). */
    fun stayed(why: String): String = "${why.trim().trimEnd('.')}, so your queue stayed on This phone."

    /** What the zone handed over: its list, from the current track, [ms] into it, its repeat, and which zone it was. */
    data class Taken(val list: PhoneList, val ms: Long, val repeat: Int, val room: String = "")

    /** [TAKE]'s answer: null when the room gave nothing (not playing, or a track the phone can't play). */
    fun taken(j: JSONObject): Taken? {
        if (j.optBoolean("none", false)) return null
        val list = PhoneList.parse(j).copy(shuffle = false)   // in Lyrion's play order, shuffled already if it was
        if (list.items.isEmpty()) return null
        return Taken(list, j.optLong("ms", 0).coerceAtLeast(0), j.optInt("repeat", 0).takeIf { it in 0..2 } ?: 0, j.optString("room", ""))
    }

    /** Home again: the phone's list goes home only when it was taken or played on this trip ([trip]) and holds tracks. */
    fun handsBack(trip: Boolean, count: Int): Boolean = trip && count > 0

    /** The owner's switches (item 219): [homeRoom] "" is the last zone that played. */
    data class Prefs(val out: Boolean = true, val stopHome: Boolean = false, val back: Boolean = true, val homeRoom: String = "") {
        companion object {
            fun parse(j: JSONObject): Prefs = Prefs(j.optBoolean("out", true), j.optBoolean("stopHome", false), j.optBoolean("in", true), j.optString("homeRoom", ""))
        }
    }

    /**
     * The default home zone's choices: the last zone that played (""), then every zone ([zones]: id to name) but this phone's
     * own player [self] — another Mallard device kept at home (the owner's FiiO R7, item 220) is a zone like any other.
     */
    fun homeChoices(zones: List<Pair<String, String>>, self: String?): List<Pair<String, String>> =
        listOf("" to WORDS.getValue("last")) + zones.filter { (id, _) -> id.isNotBlank() && !id.equals(self, ignoreCase = true) }

    /** The switches' words, under the zones in Settings → Audio devices; the web's public/transfer-prefs.js says the same (lib/transferwords.test.js). */
    val WORDS: Map<String, String> = mapOf(
        "out" to "Transfer Queue (last playing zone)",
        "out.on" to "Leaving home, its queue waits on this phone for Play.",
        "out.off" to "Off: leaving home takes no zone's queue.",
        "stop" to "Stop Transfer Zone Playing",
        "stop.on" to "Yes: that zone then stops and its queue is cleared.",
        "stop.off" to "No: that zone plays on and keeps its queue.",
        "in" to "Away from Home Transfer Queue",
        "in.on" to "Home again, the queue waits in the home zone for Play.",
        "in.off" to "Off: home again, this phone stops and keeps its queue.",
        "home" to "Default Home Zone",
        "home.note" to "If that zone is playing, the queue stays on This phone.",
        "last" to "Last playing zone",
        "info" to "How a queue follows you. Leaving home's Wi-Fi, Mallard takes the queue of the zone that played last, playing or not, onto This phone and waits for you to press Play; when This phone played last, its own queue simply goes on with it. Coming home, This phone's queue goes back to a zone, again waiting for Play. Kept by the Mallard plugin in Lyrion, so the web page and every phone share them."
    )
}
