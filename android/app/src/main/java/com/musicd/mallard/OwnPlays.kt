package com.musicd.mallard

import android.content.Context
import com.musicd.mallard.client.PlaysOutbox
import org.json.JSONObject
import java.io.File

/**
 * What the phone's own list played (OwnList, item 149): kept on the phone (phone-plays.json) and sent to the plugin — its
 * play log and Lyrion's play counts — kept when it can't be. Called on OwnList's io thread.
 */
internal object OwnPlays {
    private val lock = Any()
    private var outbox: PlaysOutbox? = null

    private fun playsFile(c: Context) = File(c.filesDir, "phone-plays.json")
    private fun box(c: Context): PlaysOutbox = outbox ?: PlaysOutbox(runCatching { playsFile(c).readText() }.getOrNull()).also { outbox = it }

    /** A play counted: kept, then sent with any still waiting. */
    fun add(c: Context, j: JSONObject) {
        synchronized(lock) { box(c).add(j); runCatching { playsFile(c).writeText(box(c).text()) } }
        send(c)
    }

    /** The plays waiting, to the plugin, a batch at a time; stops at the first that can't go. */
    fun send(c: Context) {
        repeat(20) {
            val those = synchronized(lock) { box(c).next() }
            if (those.isEmpty()) return
            val client = Store.client(c) ?: return
            val ok = runCatching { client.post("/api/phone/plays", box(c).body(Store.deviceId(c), those)) }
                .onFailure { AppLog.line("PHONE", "${those.size} play(s) kept on the phone for now: ${it.message}") }.isSuccess
            if (!ok) return
            synchronized(lock) { box(c).sent(those); runCatching { playsFile(c).writeText(box(c).text()) } }
        }
    }
}
