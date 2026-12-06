package com.musicd.mallard.client

/*
 * A room's volume as a screen shows it after a level was sent (owner, 6 Dec, item 265: the Nothing phone's slider for the
 * FiiO R7's room "springs back" and its − and + "don't work", while the iPad's page moves it). The level a screen draws is
 * the room's last read, polled every 2 s or 6 s, and the room's own phone answers a moment after the slider lets go — so
 * the slider jumped back to the old level, and each − or + was worked out from it again (28 → 29, sent five times). The
 * level sent is HELD, and the steps start from it, until the room answers (its read moves off what it was when the level
 * went) or HOLD_MS passes, when the room's read is what it is.
 */
object VolumeHold {
    /** How long a level sent is shown when the room's read hasn't moved. */
    const val HOLD_MS = 4_000L

    /** A level sent: [value], the room's read [was] when it went, and when ([at], ms). */
    data class Sent(val value: Double, val was: Double?, val at: Long)

    /** The level to draw: [sent]'s while it holds, else the room's read [polled]. */
    fun shown(polled: Double?, sent: Sent?, now: Long): Double? =
        if (sent != null && now - sent.at in 0 until HOLD_MS && polled == sent.was) sent.value else polled

    /** The room's scale [s] with the level drawn ([shown]): what the slider and the steps go from. */
    fun scale(s: VolumeScale, sent: Sent?, now: Long): VolumeScale = s.copy(value = shown(s.value, sent, now))
}

/*
 * A phone's media volume has its own steps (15 on many phones, fewer on some players), and a level asked of it is the
 * nearest. A level one step of the slider away (28 → 29, the room's − or +) was often the SAME step, and nothing moved
 * however often it was asked (item 265). A level asked off the one it reads now always moves at least one step its way.
 */
object VolumeIndex {
    /** The step (0–[max]) for [value] (0–100) on a volume at step [current]. */
    fun of(value: Int, current: Int, max: Int): Int {
        val m = max.coerceAtLeast(1); val v = value.coerceIn(0, 100)
        val near = Math.round(v * m / 100.0).toInt()
        val reads = Math.round(current * 100.0 / m).toInt()
        return if (near == current && v != reads) (current + if (v > reads) 1 else -1).coerceIn(0, m) else near
    }

    /**
     * The highest step (0–[max]) a volume of [max] steps may be at under a maximum volume of [cap] (0–100, item 267): the
     * step at or BELOW it, never the nearest — 50 on 15 steps is step 7 (47), never 8 (53).
     */
    fun ceiling(cap: Int, max: Int): Int {
        val m = max.coerceAtLeast(1)
        return if (cap >= 100) m else cap.coerceAtLeast(0) * m / 100
    }

    /** [of], held under [cap]: the step a level is set to while a maximum volume is kept. */
    fun capped(value: Int, current: Int, max: Int, cap: Int): Int =
        minOf(of(minOf(value, cap.coerceIn(0, 100)), current, max), ceiling(cap, max))

    /** One step from [current] in [direction] (1 up, −1 down), never above [cap]'s ceiling: a step that would pass it stops there. */
    fun stepped(current: Int, direction: Int, max: Int, cap: Int): Int {
        val top = ceiling(cap, max)
        return if (direction > 0) minOf(current + 1, top) else (current - 1).coerceIn(0, top)
    }
}
