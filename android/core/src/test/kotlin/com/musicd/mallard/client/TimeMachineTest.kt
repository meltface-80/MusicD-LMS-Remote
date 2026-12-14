package com.musicd.mallard.client

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Audio Time-Machine on Home (item 311): the plugin's answer read, and the words the page says too (lib/timemachine.test.js). */
class TimeMachineTest {
    private val answer = JSONObject("""{"have":true,"active":"fm_80s","note":null,"tiles":[{"id":"otd","title":"On This Day","subtitle":"Released on 14 December"},
        {"id":"","title":"x","subtitle":""},{"id":"fm_80s","title":"80s FM Stereo","subtitle":"The 1980s"},{"id":"radio_90s","title":"90s Radio","subtitle":"The 1990s"}]}""")

    @Test fun readsIt() {
        val t = TimeMachine.parse(answer)
        assertTrue(t.shown)
        assertEquals("one without an id is left out", listOf("otd", "fm_80s", "radio_90s"), t.tiles.map { it.id })
        assertNull(t.note)
        assertTrue(t.lit("fm_80s"))
        assertFalse(t.lit("radio_90s"))
        assertEquals("a Stop follows while one plays", listOf("otd", "fm_80s", "radio_90s", "stop"), t.drawn.map { it.id })
        assertEquals(TimeMachineTile("stop", "Stop", "Adds no more"), t.drawn.last())
    }

    @Test fun aStationStartedElsewhereLightsEveryStation() {
        val t = TimeMachine.parse(JSONObject(answer.toString()).put("active", "station"))
        assertTrue(t.lit("fm_80s") && t.lit("radio_90s"))
        assertFalse(t.lit("otd"))
    }

    @Test fun nothingPlaying() {
        val t = TimeMachine.parse(JSONObject(answer.toString()).put("active", JSONObject.NULL).put("note", "Audio Time-Machine is still dating your library"))
        assertEquals(listOf("otd", "fm_80s", "radio_90s"), t.drawn.map { it.id })
        assertFalse(t.lit("otd"))
        assertEquals("Audio Time-Machine is still dating your library", t.note)
    }

    @Test fun noRowWithoutThePlugin() {
        assertFalse(TimeMachine.parse(null).shown)
        assertFalse(TimeMachine.parse(JSONObject("""{"have":false,"active":null,"note":null,"tiles":[]}""")).shown)
        assertFalse("an older plugin's answer", TimeMachine.parse(JSONObject("{}")).shown)
    }

    @Test fun theWords() {
        assertEquals("Audio Time-Machine", TimeMachine.HEAD)
        assertEquals("Starting On This Day…", TimeMachine.starting("On This Day"))
        assertEquals("Audio Time-Machine found nothing for On This Day in your library", TimeMachine.nothing("On This Day"))
        assertEquals("{\"play\":\"fm_80s\"}", TimeMachine.body("fm_80s").toString())
    }
}
