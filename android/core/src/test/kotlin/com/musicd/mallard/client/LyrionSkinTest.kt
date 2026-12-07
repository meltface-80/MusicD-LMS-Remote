package com.musicd.mallard.client

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The switch's words and states (item 276); the web app's lyrion-skin.js has the same words (lib/lyrionskin.test.js). */
class LyrionSkinTest {
    @Test fun onOffAndMissing() {
        val on = LyrionSkin.parse(JSONObject("""{"skin":{"skin":"Mallard","mallard":true,"offered":true}}"""))!!
        assertTrue(on.mallard); assertEquals("On: Lyrion's own address opens Mallard.", on.note)
        val off = LyrionSkin.parse(JSONObject("""{"skin":{"skin":"material","mallard":false,"offered":true}}"""))!!
        assertEquals("Off: Lyrion's own address opens its skin (material).", off.note); assertTrue(off.usable)
        val missing = LyrionSkin.parse(JSONObject("""{"skin":{"skin":"Default","mallard":false,"offered":false}}"""))!!
        assertFalse(missing.usable); assertEquals("Lyrion lists the Mallard skin after its next restart.", missing.note)
    }

    @Test fun anOlderPluginSaysNothing() = assertNull(LyrionSkin.parse(JSONObject("""{"settings_path":"/settings/index.html"}""")))

    @Test fun theBody() = assertEquals("""{"mallard":true}""", LyrionSkin.body(true).toString())
}
