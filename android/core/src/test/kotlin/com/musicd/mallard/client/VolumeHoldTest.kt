package com.musicd.mallard.client

import org.junit.Assert
import org.junit.Test

class VolumeHoldTest {
    private fun assertEquals(expected: Any?, actual: Any?, message: String = "") = Assert.assertEquals(message, expected, actual)
    private val scale = VolumeScale(0.0, 100.0, 1.0, 28.0, "number")

    @Test fun aLevelSentIsShownUntilTheRoomAnswers() {
        val sent = VolumeHold.Sent(80.0, 28.0, 1_000)
        assertEquals(80.0, VolumeHold.shown(28.0, sent, 1_500), "the room hasn't answered: the level sent stays")
        assertEquals(78.0, VolumeHold.shown(78.0, sent, 1_500), "the room answered (its read moved): the room's")
        assertEquals(28.0, VolumeHold.shown(28.0, sent, 1_000 + VolumeHold.HOLD_MS), "held no longer than HOLD_MS")
        assertEquals(28.0, VolumeHold.shown(28.0, null, 1_500), "nothing sent: the room's")
    }

    @Test fun theStepsGoFromTheLevelShown() {
        // The owner's log: + from 28 sent 29 five times, the room still reading 28.
        var sent: VolumeHold.Sent? = null
        val asked = mutableListOf<Double>()
        repeat(3) { i ->
            val to = VolumeHold.scale(scale, sent, 2_000L + i * 300).stepped(1)!!
            asked += to; sent = VolumeHold.Sent(to, scale.value, 2_000L + i * 300)
        }
        assertEquals(listOf(29.0, 30.0, 31.0), asked)
        // A drag let go at 80: the slider stays at 80 and − goes from there.
        val drag = VolumeHold.Sent(80.0, 28.0, 5_000)
        assertEquals(80.0, VolumeHold.scale(scale, drag, 5_400).value)
        assertEquals(79.0, VolumeHold.scale(scale, drag, 5_400).stepped(-1))
    }

    @Test fun aLevelOffTheOneReadAlwaysMovesAStep() {
        // 15 steps: step 4 reads 27; 29 is nearest step 4 too, so it moves to 5 (33).
        assertEquals(5, VolumeIndex.of(29, 4, 15))
        assertEquals(3, VolumeIndex.of(25, 4, 15), "and down")
        assertEquals(4, VolumeIndex.of(27, 4, 15), "the level it reads: no move")
        assertEquals(12, VolumeIndex.of(80, 4, 15), "far off: the nearest step")
        assertEquals(15, VolumeIndex.of(100, 15, 15)); assertEquals(0, VolumeIndex.of(0, 0, 15))
        assertEquals(29, VolumeIndex.of(29, 28, 100), "fine steps: the level itself")
    }

    @Test fun aMaximumVolumeIsNeverPassed() {   // item 267
        assertEquals(9, VolumeIndex.ceiling(60, 15), "60 on 15 steps is step 9 (60)")
        assertEquals(7, VolumeIndex.ceiling(50, 15), "the step under it, never the nearest: 7 (47), not 8 (53)")
        assertEquals(15, VolumeIndex.ceiling(100, 15)); assertEquals(0, VolumeIndex.ceiling(0, 15))
        assertEquals(9, VolumeIndex.capped(100, 4, 15, 60), "100 asked: the maximum's step")
        assertEquals(7, VolumeIndex.capped(50, 7, 15, 50), "at its maximum, 50 asked: no step past it")
        assertEquals(5, VolumeIndex.capped(29, 4, 15, 60), "under it, as before")
        assertEquals(60, VolumeIndex.capped(80, 28, 100, 60), "fine steps")
        assertEquals(9, VolumeIndex.stepped(9, 1, 15, 60), "+ at the maximum stays")
        assertEquals(9, VolumeIndex.stepped(8, 1, 15, 60))
        assertEquals(9, VolumeIndex.stepped(12, 1, 15, 60), "+ above it (raised elsewhere) comes down to it")
        assertEquals(9, VolumeIndex.stepped(12, -1, 15, 60), "and − too")
        assertEquals(7, VolumeIndex.stepped(8, -1, 15, 60)); assertEquals(0, VolumeIndex.stepped(0, -1, 15, 60))
        for (cap in 0..100) for (steps in listOf(7, 15, 25, 100)) for (v in 0..100 step 5) for (cur in 0..steps) {
            val top = VolumeIndex.ceiling(cap, steps)
            assertEquals(true, Math.round(top * 100.0 / steps) <= cap, "step $top of $steps reads at most $cap")
            assertEquals(true, VolumeIndex.capped(v, cur, steps, cap) <= top, "$v from $cur of $steps under $cap")
            assertEquals(true, VolumeIndex.stepped(cur, 1, steps, cap) <= top, "+ from $cur of $steps under $cap")
        }
    }
}
