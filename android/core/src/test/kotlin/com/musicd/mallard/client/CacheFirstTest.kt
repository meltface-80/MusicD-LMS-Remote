package com.musicd.mallard.client

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Item 307: away, tracks the phone holds play from its cache in any form; at home only the file; the coming ones are kept. */
class CacheFirstTest {
    @Test fun awayAnyFormHeldPlaysBestFirst() {
        val held = setOf("t12:orig", "t12:opus96", "t13:opus128", "t14:opus96")
        assertEquals("the file first", "t12:orig", CachePlan.heldKey("12", "opus", held::contains))
        assertEquals("t13:opus128", CachePlan.heldKey("13", "opus96", held::contains))
        assertEquals("t14:opus96", CachePlan.heldKey("14", "opus", held::contains))
        assertNull("nothing held: fetched in the form asked", CachePlan.heldKey("15", "opus", held::contains))
    }

    @Test fun atHomeOnlyTheFile() {
        val held = setOf("t12:orig", "t13:opus")
        assertEquals("t12:orig", CachePlan.heldKey("12", null, held::contains))
        assertNull("Opus held never plays at home", CachePlan.heldKey("13", null, held::contains))
    }

    @Test fun aKeysIdAndForm() {
        assertEquals("qobuz-7", CachePlan.idOf("tqobuz-7:opus96"))
        assertNull(CachePlan.formOf("t12:orig"))
        assertEquals("opus128", CachePlan.formOf("t12:opus128"))
    }

    @Test fun theTracksAheadAreLetGoLast() {
        val oldestFirst = listOf("t1:orig", "t2:orig", "t3:opus", "t4:orig")
        assertEquals("the oldest not ahead", 2, CachePlan.evictFirst(oldestFirst, setOf("1", "2")))
        assertEquals(0, CachePlan.evictFirst(oldestFirst, emptySet()))
        assertEquals("all ahead: the oldest, so the limit holds", 0, CachePlan.evictFirst(oldestFirst, setOf("1", "2", "3", "4")))
        assertEquals(-1, CachePlan.evictFirst(emptyList(), setOf("1")))
    }

    @Test fun homeAgainOpusHeldIsQueuedAgainAsTheFile() {
        val opusHeld = CachePlan.key("12", "opus")
        assertTrue(FormChange.again(PhoneStream.filePath("12", "opus"), null) { it == opusHeld })
        // away, a held file stays: it costs nothing
        val fileHeld = CachePlan.key("12", null as String?)
        assertFalse(FormChange.again(PhoneStream.filePath("12", null), "opus96") { it == fileHeld })
    }

    @Test fun thePluginIsToldWhatThePhoneHolds() {
        assertEquals("/api/phone/ahead?player_id=x&count=5&q=opus&have=12%2Cqobuz-7", aheadPath("x", 5, "opus", listOf("12", "qobuz-7")))
        assertEquals("/api/phone/ahead?player_id=x&count=5", aheadPath("x", 5, null, emptyList()))
    }

    @Test fun pausedATrackLostToTheNetworkWaitsForPlay() {
        assertTrue(PausedLoss.keep(2001, false))   // ERROR_CODE_IO_NETWORK_CONNECTION_FAILED, paused
        assertFalse("playing: a failure", PausedLoss.keep(2001, true))
        assertFalse("not the network", PausedLoss.keep(3001, false))   // ERROR_CODE_PARSING_CONTAINER_MALFORMED
    }
}
