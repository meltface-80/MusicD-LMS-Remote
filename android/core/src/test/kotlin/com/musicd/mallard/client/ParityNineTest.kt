package com.musicd.mallard.client

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Item 9's small parity pieces: the radio button's DSTM stand-down, the random wall's decades, a playlist's share. */
class ParityNineTest {
    private fun zone(extra: JSONObject.() -> Unit) = JSONObject("""{"zone":{"zone_id":"p1","display_name":"Kitchen","state":"playing",
        "now_playing":{"line1":"T","line2":"A","line3":"L","seek_position":1,"length":200},
        "outputs":[{"output_id":"p1","display_name":"Kitchen","volume":{"value":40,"min":0,"max":100},"is_muted":false}]}}""").also { it.getJSONObject("zone").extra() }

    @Test fun dstmComesThroughToTheScreen() {
        val on = ZoneState.parse(zone { put("dstm", true); put("radio", true) })
        assertTrue("dstm read", on.zone!!.dstm)
        assertTrue("the view carries it", NowPlayingView.of(on, 0L)!!.dstm)
        assertFalse("absent is off", ZoneState.parse(zone { }).zone!!.dstm)
    }

    @Test fun decadesNewestFirstAsSent() {
        val d = Genre.decades(JSONObject("""{"decades":[{"title":"2010s","subtitle":"1 album"},{"title":"1990s","subtitle":"9 albums"},{"title":""}]}"""))
        assertEquals(listOf("2010s", "1990s"), d.map { it.title })
        assertEquals("9 albums", d[1].subtitle)
        assertEquals("&filter_type=decade&filter_value=1990s", WallFilter("decade", d[1].title).query())
    }

    @Test fun shareInThePagesWords() {
        val s = ShareOut.parse(JSONObject("""{"blob":"MDRP1:abc","track_count":1,"truncated":true,"skipped":2,"bytes":51300}"""))
        assertEquals("MDRP1:abc", s.blob)
        assertEquals(listOf("This playlist is longer than one share can carry — the end was left out.",
            "2 entries had no title and were left out.", "This is 50 KB — too big to paste reliably."), s.warnings())
        assertTrue(s.said().startsWith("1 track. This describes the music"))
        assertEquals(emptyList<String>(), ShareOut.parse(JSONObject("""{"blob":"x","track_count":3,"bytes":200}""")).warnings())
    }
}
