package com.musicd.mallard.client

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File

/** Lyrion's event channel's bookkeeping (item 276d): the cases public/live-events.js runs too (lib/live-cases.json). */
class LiveTest {
    private val table: JSONObject by lazy {
        JSONObject(generateSequence(File("").absoluteFile) { it.parentFile }.map { File(it, "lib/live-cases.json") }.first { it.exists() }.readText())
    }

    @Test fun theSameCasesAsTheWebPage() {
        val cases = table.getJSONArray("cases")
        assertEquals("the table has its cases", true, cases.length() >= 5)
        for (i in 0 until cases.length()) {
            val c = cases.getJSONObject(i)
            val live = Live()
            val steps = c.getJSONArray("steps")
            for (k in 0 until steps.length()) {
                val s = steps.getJSONObject(k)
                val at = "${c.getString("name")} step $k"
                when {
                    s.has("note") -> {
                        val out = live.note(s.getJSONObject("note"))
                        assertEquals(at, s.getString("told"), if (out == null) "none" else if (out.resync) "resync" else "event")
                    }
                    s.has("down") -> assertEquals(at, s.getBoolean("is"), live.down())
                    s.has("due") -> assertEquals(at, s.getBoolean("is"), live.due(s.getString("due"), s.optString("who", "")))
                    s.has("delay") -> assertEquals(at, s.getLong("is"), live.delay(s.getLong("delay")))
                    else -> error("unknown step $s")
                }
            }
        }
    }

    @Test fun anEventsPlayerAndWhat() {
        val live = Live()
        live.note(JSONObject("""{"hello":true,"boot":"b","seq":0}"""))
        val e = live.note(JSONObject("""{"seq":1,"player":"aa:bb","what":["queue","state"]}"""))!!
        assertEquals("aa:bb", e.player); assertEquals(listOf("queue", "state"), e.what)
        assertEquals(null, live.note(JSONObject("""{"seq":2,"player":null,"what":["library"]}"""))!!.player)
    }
}
