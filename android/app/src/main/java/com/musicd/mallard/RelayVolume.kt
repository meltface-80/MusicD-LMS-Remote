package com.musicd.mallard

import com.musicd.mallard.client.RelayCommand
import com.musicd.mallard.client.ThisPhone

/** Another device moved this phone's volume (item 260), or its maximum (item 267): Android's media volume, or the USB DAC's level. */
internal object RelayVolume {
    /** [c] ("volume" or "limit") applied; false when the phone has no volume to set (nothing to say back). */
    fun set(c: RelayCommand): Boolean {
        val v = ThisPhone.volume ?: return false
        if (c.cmd == "limit") (v as? PhoneVolume)?.limit(c) else c.mute?.let { v.mute(it) }   // its maximum volume (item 267)
        val to = c.level ?: v.level()?.let { if (c.delta != 0) it + c.delta else null }
        if (to != null) v.set(to.coerceIn(0, 100))
        if (c.cmd == "volume") AppLog.line("PHONE", "volume set from another device: ${c.level ?: (if (c.delta != 0) "%+d".format(c.delta) else "")}${c.mute?.let { if (it) " muted" else " unmuted" } ?: ""}")
        return true
    }
}
