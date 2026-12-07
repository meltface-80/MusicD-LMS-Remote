package com.musicd.mallard.client

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Lyrion's settings as the plugin answers them (item 276e); the web app's lyrion-prefs.js has the same words. */
class LyrionPrefsTest {
    private val answer = JSONObject("""{"player":{"id":"aa:01","name":"Kitchen"},"sections":[
        {"id":"player","title":"Kitchen","items":[{"key":"transitionType","scope":"player","kind":"choice","label":"Crossfade","note":"How tracks meet",
          "value":"1","choices":[{"value":"0","label":"No Crossfade"},{"value":"1","label":"Crossfade"}]}]},
        {"id":"library","title":"My Music","items":[{"key":"groupdiscs","scope":"server","kind":"choice","label":"Multi-disc","note":"","value":"0",
          "choices":[{"value":"0","label":"Separate"},{"value":"1","label":"One"}],"after":"rescan"},
          {"key":"ignoredarticles","scope":"server","kind":"text","label":"Articles","note":"","value":"The A","choices":[],"after":"wipe"}]}]}""")

    @Test fun readsTheAnswer() {
        val p = LyrionPrefs.parse(answer)!!
        assertEquals("aa:01", p.playerId)
        assertEquals(listOf("Kitchen", "My Music"), p.sections.map { it.title })
        val t = p.sections[0].items[0]
        assertEquals("Crossfade", t.shown); assertFalse(t.isText); assertNull(t.after)
        assertEquals("rescan", p.sections[1].items[0].after)
        assertTrue(p.sections[1].items[1].isText); assertEquals("The A", p.sections[1].items[1].shown)
    }

    @Test fun aChangeReplacesOneItem() {
        val p = LyrionPrefs.parse(answer)!!
        val back = LyrionPrefs.changed(JSONObject("""{"ok":true,"item":{"key":"transitionType","scope":"player","kind":"choice","label":"Crossfade","value":"0","choices":[{"value":"0","label":"No Crossfade"}]}}"""))!!
        val q = p.with(back)
        assertEquals("No Crossfade", q.sections[0].items[0].shown)
        assertEquals("0", q.sections[1].items[0].value)
    }

    @Test fun theBody() {
        val p = LyrionPrefs.parse(answer)!!
        val a = LyrionPrefs.body(p.sections[0].items[0], "2", "aa:01")
        assertEquals(listOf("transitionType", "2", "aa:01"), listOf(a.getString("key"), a.getString("value"), a.getString("player")))
        val b = LyrionPrefs.body(p.sections[1].items[0], "1", "aa:01")
        assertEquals(listOf("groupdiscs", "1"), listOf(b.getString("key"), b.getString("value"))); assertFalse(b.has("player")); assertFalse(b.has("confirm"))
        val w = p.sections[1].items[1]
        assertTrue(w.wipes); assertTrue(LyrionPrefs.body(w, "The", null).getBoolean("confirm"))
        assertEquals("/api/lms/prefs?player=aa%3A01", LyrionPrefs.path("aa:01"))
    }

    @Test fun anOlderPluginSaysNothing() = assertNull(LyrionPrefs.parse(JSONObject("""{"error":"nope"}""")))
}
