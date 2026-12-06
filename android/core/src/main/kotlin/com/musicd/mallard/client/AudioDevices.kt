package com.musicd.mallard.client

import org.json.JSONObject

/*
 * Settings → Audio Devices (owner request: Playback and Player settings "condensed into one settings page called Audio
 * Devices like Mandarin"): every Lyrion player as Mandarin draws its devices — one card each with its kind's icon, its
 * name, its model under it and what it is doing — and a tap opens the player's own page (its power, random album radio,
 * name, and Lyrion's settings for it). Read from /api/zones, which carries each player's model, power and connection.
 */

/** One player on the list. [phone]: a Mallard phone's own player; [thisPhone]: this phone's. */
data class DeviceRow(
    val id: String, val name: String, val model: String, val state: String,
    val power: Boolean?, val connected: Boolean, val phone: Boolean, val thisPhone: Boolean
) {
    /** Switched off in Lyrion (a player with power of its own). */
    val off: Boolean get() = power == false
    /** The word on its card: Offline, Off, Playing, Paused, Idle. */
    val stateShown: String get() = when {
        !connected && !thisPhone -> "Offline"
        off -> "Off"
        state == "playing" -> "Playing"
        state == "paused" -> "Paused"
        else -> "Idle"
    }
    val playing: Boolean get() = state == "playing" && connected && !off
    /** Its icon: a phone's, or a network player's. */
    val kind: String get() = if (phone) "phone" else "upnp"
    /** The line under its name: its model, and for this phone what it is. */
    val sub: String get() = listOf(model.takeIf { it.isNotEmpty() }, if (thisPhone) "this phone" else null).filterNotNull().joinToString(" · ")
}

object AudioDevices {
    /** The players in /api/zones' answer, in its order (this phone, at home, last); [ownId] this phone's player id. */
    fun parse(j: JSONObject, ownId: String?): List<DeviceRow> {
        val a = j.optJSONArray("zones") ?: return emptyList()
        return (0 until a.length()).mapNotNull { a.optJSONObject(it) }.map { z ->
            val id = z.optString("zone_id")
            DeviceRow(id, z.optString("display_name", id), z.optString("model"), z.optString("state", "stopped"),
                if (z.has("power") && !z.isNull("power")) z.optBoolean("power") else null,
                if (z.has("connected")) z.optBoolean("connected") else true,
                id.startsWith("02:6d:", ignoreCase = true), id == ownId)
        }
    }

    /**
     * What a player's row for Lyrion's pref [pref] says when tapped, its own words [own] but for a phone's Volume control
     * (owner, 6 Dec, item 266: "I want the plugin updates/app updates to stop changing the settings for volume control … I
     * want another app to be able to control another app's volume"). The plugin no longer sets a phone's player to Fixed at
     * every start, and while it is Variable Lyrion's volume is the phone's both ways (PhoneLevel.pm) — so the choice is
     * offered again (item 264 had taken it away) and says what each does for a phone. The web's audio-devices.js holds the same.
     */
    fun prefInfo(pref: String, phone: Boolean, own: String): String = if (phone && pref == "digitalVolumeControl") PHONE_VOLUME_INFO else own

    const val PHONE_VOLUME_INFO = "A phone's volume is its own. Volume adjusts outputs: Lyrion's volume is the phone's, so Material, Lyrion's web page and every remote set it, and the phone's own buttons move Lyrion's. Fixed at 100%: Lyrion leaves the phone's volume alone; its buttons and Mallard still set it. Updates never change this choice."
    /**
     * A player's MAXIMUM VOLUME as typed in its row (owner, 6 Dec, item 267: "Max volume (0-100) - [  ]"): a whole number 0–100,
     * or nothing for none (100); null for anything else, which is refused. The web's audio-devices.js maxVolumeOf is the same.
     */
    fun maxVolumeOf(text: String): Int? {
        val t = text.trim()
        if (t.isEmpty()) return 100
        return if (t.length <= 3 && t.all { it in '0'..'9' }) t.toInt().takeIf { it <= 100 } else null
    }

    /** The row's text for a kept maximum [n]: empty for none. */
    fun maxVolumeText(n: Int): String = if (n >= 100) "" else n.toString()

    /** The line under the row for a kept maximum [n] (the owner: "no indicator suggests it is set"). The web's maxVolumeNote is the same. */
    fun maxVolumeNote(n: Int): String = if (n >= 100) "No maximum: the volume goes up to 100." else "Set to $n: the volume never goes above $n."

    const val MAX_VOLUME_INFO = "The loudest this player can be set to, 0 to 100. Its volume slider stops there, and no + button, app, remote or Lyrion page takes it past: Lyrion holds every level for the player under it, and a phone holds its own volume under it too. Empty for none."
    const val ZONE_INFO = "The player Play, Queue and the transport controls send to — on every screen. The same as Play on."
    const val DEVICES_INFO = "Every player Lyrion knows. Tap one for its own page: switch it on or off, random album radio, its name, and Lyrion's settings for it — crossfade, volume levelling, Don't Stop The Music, sync."
    const val RADIO_INFO = "When this player's queue runs out, keep it going by queueing whole random albums from your library rather than shuffling single tracks. It stands down on its own while Lyrion's own Don't Stop The Music is on for the player, so the two never fight over the queue."
}
