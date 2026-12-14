package com.musicd.mallard.client

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** "Lyrion is starting" (item 243): Home's notice only while Mallard in Lyrion reads its first library. */
class LibraryStartingTest {
    private fun h(json: String) = Health.parse(JSONObject(json))

    @Test fun showsWhileTheFirstLibraryIsRead() {
        assertTrue("reading its first library", LibraryStarting.shows(h("""{"app":"mallard","paired":true,"ready":false,"building":true}""")))
    }

    @Test fun neverOtherwise() {
        assertFalse("ready", LibraryStarting.shows(h("""{"app":"mallard","paired":true,"ready":true,"building":false}""")))
        assertFalse("not ready and not reading: a screen's ask starts it", LibraryStarting.shows(h("""{"app":"mallard","paired":true,"ready":false,"building":false}""")))
        assertFalse("a Mallard server says neither", LibraryStarting.shows(h("""{"app":"musicd-lms-remote","paired":true}""")))
        assertFalse("no answer", LibraryStarting.shows(null))
    }

    @Test fun anOlderPluginReadsAsReady() {
        val old = h("""{"app":"mallard","paired":true}""")
        assertEquals("ready unless it says not", true, old.ready)
        assertFalse(old.building)
    }
}
