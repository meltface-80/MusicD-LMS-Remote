package com.musicd.mallard.client

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Lyrion's own mixes (item 297): the plugin's answer read, and the words the page says too (lib/lyrionmixes.test.js). */
class MixesTest {
    private val answer = JSONObject("""{"random":{"have":true,"active":"album","modes":[{"id":"track","label":"Songs"},{"id":"contributor","label":"Artists"},{"id":"album","label":"Albums"},{"id":"year","label":"Years"}]},
        "dynamic":{"have":true,"active":null,"more":2,"playlists":[{"id":"dpl_a","name":"Never played","category":"Albums"},{"id":"","name":"x","category":""},{"id":"dpl_b","name":"Rainy day","category":"Songs"}]}}""")

    @Test fun readsBoth() {
        val m = Mixes.parse(answer)
        assertTrue(m.shown)
        assertEquals("album", m.random.active)
        assertEquals(listOf("track", "contributor", "album", "year"), m.random.modes.map { it.first })
        assertEquals("one without an id is left out", listOf("dpl_a", "dpl_b"), m.dynamic.playlists.map { it.id })
        assertNull(m.dynamic.active)
        assertEquals(2, m.dynamic.more)
    }

    @Test fun nothingWhereLyrionHasNeither() {
        assertFalse(Mixes.parse(null).shown)
        assertFalse(Mixes.parse(JSONObject("""{"random":{"have":false,"modes":[]},"dynamic":{"have":true,"playlists":[],"more":0}}""")).shown)
        assertTrue("only ones that ask: said", Mixes.parse(JSONObject("""{"random":{"have":false},"dynamic":{"have":true,"playlists":[],"more":1}}""")).shown)
    }

    @Test fun whatATapSends() {
        assertEquals("""{"random":"year"}""", Mixes.randomBody("year").toString())
        assertEquals("""{"dynamic":"stop"}""", Mixes.dynamicBody("stop").toString())
    }

    @Test fun theWords() {
        assertEquals("1 more asks for choices first: start it from Lyrion.", Mixes.more(1))
        assertEquals("3 more ask for choices first: start them from Lyrion.", Mixes.more(3))
        assertEquals("Playing Rainy day", Mixes.playing("Rainy day"))
    }
}
