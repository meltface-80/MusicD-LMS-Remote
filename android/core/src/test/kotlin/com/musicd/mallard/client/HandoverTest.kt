package com.musicd.mallard.client

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The list goes with the phone, home and away (item 144). */
class HandoverTest {
    @Test fun `the room is the one kept for home, never this phone`() {
        assertEquals("aa:bb", Handover.room(" aa:bb ", "02:6d:01"))
        assertNull(Handover.room("02:6d:01", "02:6d:01"))
        assertNull(Handover.room("", "02:6d:01"))
        assertNull(Handover.room(null, "02:6d:01"))
    }

    @Test fun `only leaving home takes a room's music - never the app opened already away`() {
        val now = 50_000_000L
        assertTrue(Handover.leaving(now - 30_000, now))
        assertFalse(Handover.leaving(0, now))
        assertFalse(Handover.leaving(now - Handover.LEFT_MS - 1, now))
        assertFalse(Handover.leaving(now + 5_000, now))
    }

    @Test fun `coming home - the tracks by id, the one playing and how far in`() {
        val items = listOf(PhoneItem("11", "A", "X", "Al"), PhoneItem("qobuz-7", "B", "X", "Al"))
        val j = Handover.give("dev-1", "aa:bb", items, 1, 61_250)
        assertEquals("dev-1", j.getString("device_id")); assertEquals("aa:bb", j.getString("room"))
        assertEquals("""["11","qobuz-7"]""", j.getJSONArray("ids").toString())
        assertEquals(1, j.getInt("index")); assertEquals(61_250L, j.getLong("ms"))
        assertEquals(0L, Handover.give("dev-1", "aa:bb", items, 0, -5).getLong("ms"))
    }

    @Test fun `going away - the room's list from its playing track and place, in its own order`() {
        val t = Handover.taken(JSONObject("""{"items":[{"id":"11","title":"A"},{"id":"tidal-5","title":"B"}],"start":1,"ms":61250,"repeat":2,"shuffle":true,"gain":{"mode":1}}"""))!!
        assertEquals(listOf("11", "tidal-5"), t.list.items.map { it.id })
        assertEquals(1, t.list.start)
        assertFalse(t.list.shuffle)
        assertEquals(61_250L, t.ms); assertEquals(2, t.repeat); assertEquals(1, t.list.gain.mode)
    }

    @Test fun `nothing handed over - nothing taken`() {
        assertNull(Handover.taken(JSONObject("""{"none":true,"why":"The room isn't playing"}""")))
        assertNull(Handover.taken(JSONObject("""{"items":[]}""")))
        assertEquals(0, Handover.taken(JSONObject("""{"items":[{"id":"1"}],"repeat":7}"""))!!.repeat)
    }

    @Test fun `going away - the zone it came from, as the plugin names it`() {
        assertEquals("aa:02", Handover.taken(JSONObject("""{"items":[{"id":"1"}],"room":"aa:02"}"""))!!.room)
        assertEquals("", Handover.taken(JSONObject("""{"items":[{"id":"1"}]}"""))!!.room)
        assertNull(Handover.taken(JSONObject("""{"none":true,"off":true,"why":"Transfer Queue is off"}""")))
    }

    @Test fun `home again - only a list taken or played on this trip goes home, never one left from before`() {
        assertTrue(Handover.handsBack(true, 3))
        assertFalse(Handover.handsBack(false, 3))
        assertFalse(Handover.handsBack(true, 0))
    }

    @Test fun `the switches - their defaults, as the plugin answers them`() {
        assertEquals(Handover.Prefs(out = true, stopHome = false, back = true, homeRoom = ""), Handover.Prefs.parse(JSONObject("{}")))
        assertEquals(Handover.Prefs(out = false, stopHome = true, back = false, homeRoom = "aa:01"),
            Handover.Prefs.parse(JSONObject("""{"out":false,"stopHome":true,"in":false,"homeRoom":"aa:01"}""")))
    }

    @Test fun `the default home zone - the last that played first, then every zone but this phone's own`() {
        val zones = listOf("aa:01" to "Kitchen", "02:6d:7c:c1:8b:48" to "This phone", "02:6d:11:22:33:44" to "FiiO R7", "aa:02" to "Den")
        val c = Handover.homeChoices(zones, "02:6d:7c:c1:8b:48")
        assertEquals(listOf("", "aa:01", "02:6d:11:22:33:44", "aa:02"), c.map { it.first })   // another Mallard device at home is a zone (item 220)
        assertEquals("Last playing zone", c[0].second)
    }

    @Test fun `home again - this phone's own player is given the list too, and a busy zone is named`() {
        val give = Handover.give("dev-1", "aa:01", listOf(PhoneItem("11", "A", "X", "Al")), 0, 5_000)
        val here = Handover.here(give)
        assertTrue(here.getBoolean("here")); assertEquals("aa:01", here.getString("room")); assertTrue(!give.has("here"))
        assertEquals("DietPi-Squeezelite is playing, so your queue stayed on This phone.", Handover.stayed("DietPi-Squeezelite is playing"))
    }

    @Test fun `this phone is one zone home or away - its own queue goes with it`() {
        val list = JSONObject().put("items", JSONArray().put(JSONObject().put("id", "11").put("title", "A"))).put("start", 0)
        val own = JSONObject(list.toString()).put("own", true).put("room", "02:6d:aa")
        assertTrue(Handover.own(Handover.ask("dev-1", "02:6d:aa")).getBoolean("own"))
        // its own player playing (Lyrion's stream to the phone): plays on, whatever else
        assertEquals(Handover.Away.PLAYS_ON, Handover.away(JSONObject().put("none", true).put("plays", true).put("own", true), true))
        // a zone's list (item 219) is held, even over a newer own list; This phone's own queue only when the phone's isn't newer
        assertEquals(Handover.Away.HOLD, Handover.away(list, true))
        assertEquals(Handover.Away.HOLD, Handover.away(own, false))
        assertEquals(Handover.Away.KEEP, Handover.away(own, true))
        // nothing given (not leaving, Transfer Queue off, an empty zone): the newer list kept, else This phone's own asked for
        assertEquals(Handover.Away.KEEP, Handover.away(null, true))
        assertEquals(Handover.Away.ASK_OWN, Handover.away(null, false))
        assertEquals(Handover.Away.ASK_OWN, Handover.away(JSONObject().put("none", true).put("off", true), false))
        // an answer about its own player already: never asked twice
        assertEquals(Handover.Away.NOTHING, Handover.away(JSONObject().put("none", true).put("own", true), false))
    }

    @Test fun `each note one line on a phone`() {
        for ((k, v) in Handover.WORDS) if (k.contains('.')) assertTrue("$k: ${v.length}", v.length <= 58)
    }

    @Test fun `home again to This phone when it was the room - its queue stays its own`() {
        assertEquals("its own list away ends: This phone's queue at home, waiting", Handover.Home.ITS_QUEUE, Handover.home(true, true))
        assertEquals("Lyrion's stream to it plays on", Handover.Home.PLAYS_ON, Handover.home(true, false))
        assertEquals("another room was the room: back to it", Handover.Home.ROOM, Handover.home(false, true))
        assertEquals("the trip's list to This phone alone", listOf("here"), Handover.homeGives(true))
        assertEquals(listOf("room", "here"), Handover.homeGives(false))
    }
}
