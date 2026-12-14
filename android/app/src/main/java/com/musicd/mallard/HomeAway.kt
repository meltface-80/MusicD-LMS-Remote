package com.musicd.mallard

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.widget.Toast
import com.musicd.mallard.client.Handover
import com.musicd.mallard.client.ServerClient

/**
 * THE LIST GOES WITH THE PHONE, HOME AND AWAY (owner, 3 Dec, bug-list item 144; core Handover.kt, the plugin's
 * ApiPhoneHand.pm), AS THE OWNER SETS IT (item 219: Settings → Audio devices, the plugin's Transfer.pm decides). Called by
 * Away on its own thread as the phone leaves home or comes back; blocking.
 */
internal object HomeAway {
    /** When the phone was last seen at home (Away's look), so that opening the app already away takes nothing. */
    @Volatile var homeAt = 0L

    /**
     * Gone away (Mallard's Tailscale: off home's Wi-Fi, or on a Wi-Fi of another subnet that can't reach Lyrion). THIS PHONE IS
     * ONE ZONE, HOME OR AWAY (owner, 14 Dec, item 306; core Handover.away decides): leaving home, the queue of the last zone
     * that played (the plugin knows it; the room kept for home as the fallback) — This phone's OWN queue when This phone
     * played last — from its current track and place, put on this phone's own list NOT PLAYING; This phone's own player
     * playing (Lyrion's stream to it) plays on. Else, unless the phone's own list is newer (a trip's, not yet given home),
     * This phone's own queue at home becomes its list, so away is the same queue as at home. Nothing while the phone plays
     * its own music.
     */
    fun leave(c: Context) {
        if (LocalNow.on) return
        val client = Store.client(c) ?: return
        val own = PhoneZone.ownId(c)
        val ask = { body: org.json.JSONObject ->
            runCatching { client.post(Handover.TAKE, body, 30_000) }.onFailure { AppLog.line("AWAY", "the queue wasn't asked for: ${it.message}") }.getOrNull()
        }
        var answer = if (Handover.leaving(homeAt, System.currentTimeMillis())) ask(Handover.ask(Store.deviceId(c), Handover.room(Store.zone(c), own).orEmpty())) else null
        var step = Handover.away(answer, OwnList.newer(c))
        if (step == Handover.Away.ASK_OWN) { answer = ask(Handover.own(Handover.ask(Store.deviceId(c), own))); step = Handover.away(answer, false) }
        when (step) {
            Handover.Away.HOLD -> {
                val t = answer?.let(Handover::taken) ?: return
                val from = t.room.ifEmpty { own }
                val what = if (from == own) "This phone's own queue" else "$from's list"
                if (OwnList.take(c, t, from)) AppLog.line("AWAY", "away: $what (${t.list.items.size} track(s)) put on this phone, waiting for Play")
                else AppLog.line("AWAY", "the phone's player couldn't start: the zone keeps its list", anomaly = true)
            }
            Handover.Away.PLAYS_ON -> AppLog.line("AWAY", "away: This phone plays on (Lyrion's queue for it)")
            Handover.Away.KEEP -> AppLog.line("AWAY", "away: the phone's own list is newer than This phone's queue at home: kept")
            else -> AppLog.line("AWAY", "away: no queue to take (switched off, empty, or nothing the phone can play)")
        }
    }

    /** The phone holds [room]'s list now: the zone stopped and cleared only when Stop Transfer Zone Playing is on (item 219). */
    fun held(c: Context, room: String) {
        val client = Store.client(c) ?: return
        runCatching { client.post(Handover.TAKEN, Handover.ask(Store.deviceId(c), room)) }
            .onSuccess { AppLog.line("AWAY", "the zone's list is on this phone, waiting for Play" + if (it.optBoolean("stopped")) "; the zone stopped and cleared" else "; the zone left as it was") }
            .onFailure { AppLog.line("AWAY", "the zone wasn't told the phone holds its list: ${it.message}") }
    }

    /**
     * Home again with a list taken or played on this trip: the default home zone (the plugin decides; the room kept for home
     * as the fallback) is given it at the same track, not playing, through the home address (else [fallback], the way the
     * phone came) — unless that zone plays something by then, when it is left to it and the phone says so (owner, 5 Dec,
     * item 221). Either way the list becomes This phone's own queue at home (Handover.here), so choosing This phone finds the
     * queue it came back with, not the one Lyrion kept from before it left. True when a zone has it; the phone is stopped
     * after (PhoneZone.goHome), keeping its list and place.
     */
    fun arrive(c: Context, fallback: ServerClient?): Boolean {
        val got = OwnList.handBack()?.takeIf { it.first.isNotEmpty() }
        val (items, index, ms) = got ?: run { OwnList.endTrip(); return false }
        val body = Handover.give(Store.deviceId(c), Handover.room(Store.zone(c), PhoneZone.ownId(c)).orEmpty(), items, index, ms)
        var reached: ServerClient? = null
        var handed = false
        var why: String? = null
        val clients = listOfNotNull(Store.client(c), fallback)
        // This phone was the room at home (item 308): the list comes back to This phone alone, to no room (Handover.homeGives)
        val gives = Handover.homeGives(PhoneZone.wasHere(c))
        for (client in clients) {
            if ("room" !in gives) break
            val j = try { client.post(Handover.GIVE, body, 20_000) } catch (e: ServerClient.ServerException) {
                reached = client; why = e.message; AppLog.line("PHONE", "home: no zone took the phone's list: ${e.message}"); break
            } catch (e: Exception) { AppLog.line("PHONE", "home: the phone's list couldn't be sent: ${e.message}"); continue }
            reached = client
            if (j.optBoolean("off")) AppLog.line("PHONE", "home: Away from Home Transfer Queue is off; the phone's list stays on it")
            else { handed = true; AppLog.line("PHONE", "home: the phone's list (${items.size} track(s)) handed to ${j.optString("room")}, waiting for Play") }
            break
        }
        for (client in reached?.let { listOf(it) } ?: clients.takeIf { "room" !in gives }.orEmpty()) {
            // the trip ends once This phone's queue at home is the list (item 306): until then the phone's own list stays newer
            val ok = runCatching { client.post(Handover.GIVE, Handover.here(body), 20_000) }
                .onSuccess { OwnList.endTrip(); AppLog.line("PHONE", "home: the phone's list is This phone's queue at home") }
                .onFailure { AppLog.line("PHONE", "home: This phone's queue at home wasn't set: ${it.message}") }.isSuccess
            if (ok) break
        }
        if (!handed) why?.let { w -> Handler(Looper.getMainLooper()).post { Toast.makeText(c, Handover.stayed(w), Toast.LENGTH_LONG).show() } }
        return handed
    }
}
