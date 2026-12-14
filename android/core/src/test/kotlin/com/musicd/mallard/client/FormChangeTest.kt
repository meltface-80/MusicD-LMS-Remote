package com.musicd.mallard.client

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Off or back on the home subnet: what is queued again in the new form (item 302). */
class FormChangeTest {
    private val none: (String) -> Boolean = { false }

    @Test fun theFormAnAddressAsksFor() {
        assertEquals("orig", FormChange.of(PhoneStream.filePath("12", null)))
        assertEquals("opus", FormChange.of(PhoneStream.filePath("12", "opus")))
        assertEquals("opus96", FormChange.of(PhoneStream.filePath("qobuz-7", "opus96")))
        assertEquals("opus128", FormChange.of(PhoneStream.trackPath("02:6d:00:00:00:01", 4, "opus128")))
        assertEquals("orig", FormChange.of(PhoneStream.trackPath("02:6d:00:00:00:01", 4)))
        assertNull(FormChange.of("file:///storage/music/a.flac"))
    }

    @Test fun queuedAtHomeComesAgainAsOpusAway() {
        // queued at home as the file, the phone gone away: queued again (it would come as the file over mobile data)
        assertTrue(FormChange.again(PhoneStream.filePath("12", null), "opus96", none))
        assertTrue(FormChange.again(PhoneStream.trackPath("p", 3), "opus", none))
        // another bitrate is another form
        assertTrue(FormChange.again(PhoneStream.filePath("12", "opus"), "opus96", none))
        // home again: Opus queued away becomes the file
        assertTrue(FormChange.again(PhoneStream.filePath("12", "opus"), null, none))
    }

    @Test fun leftAloneWhenItCostsNothing() {
        assertFalse("already in the form", FormChange.again(PhoneStream.filePath("12", "opus96"), "opus96", none))
        assertFalse("already the file", FormChange.again(PhoneStream.filePath("12", null), null, none))
        // held whole in the phone's cache: played from there, no data however it came
        val held = CachePlan.key("12", null as String?)
        assertFalse(FormChange.again(PhoneStream.filePath("12", null), "opus", { it == held }))
        assertFalse("not a phone track", FormChange.again("content://downloads/a.flac", "opus", none))
    }
}
