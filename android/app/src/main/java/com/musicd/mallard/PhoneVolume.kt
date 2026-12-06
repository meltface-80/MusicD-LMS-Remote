package com.musicd.mallard

import android.content.Context
import android.media.AudioManager
import com.musicd.mallard.client.LocalVolume
import com.musicd.mallard.client.RelayCommand
import com.musicd.mallard.client.ThisPhone
import com.musicd.mallard.client.VolumeIndex

/**
 * This phone's own volume, for its own player (Mandarin's rule, owner request: the phone's player is fixed at 100% in
 * LMS and "volume changes take place with the phone's volume control"). Android's media volume; through a USB DAC under
 * USB direct, the DAC's level (UsbDriver) — the DAC's own hardware control where it has one (bit-perfect), else a
 * software gain, as Mandarin's. A DAC at fixed volume reads as fixed.
 * Installed as ThisPhone.volume, so every volume call ServerClient makes for this phone's player comes here.
 *
 * Its MAXIMUM VOLUME (item 267, ThisPhone.maxVolume): every level set here is held under it (core VolumeIndex.capped/
 * stepped; the DAC's through UsbDriver.limit), the media session takes the keys while one is kept ([session]), and a level
 * Android raised past it anyway (another app, the system's own panel) is brought back down at once while this phone's
 * player or its own music plays ([hold]).
 */
internal class PhoneVolume(context: Context) : LocalVolume {
    private val app = context.applicationContext
    private val am = app.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val own by lazy { PhoneZone.ownId(app) }
    private val max get() = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
    private val cap get() = ThisPhone.maxVolume
    private val index get() = am.getStreamVolume(AudioManager.STREAM_MUSIC)

    init {   // Android's media volume moved by anything: held under the maximum (item 267)
        val f = android.content.IntentFilter("android.media.VOLUME_CHANGED_ACTION")
        val r = object : android.content.BroadcastReceiver() { override fun onReceive(c: Context, i: android.content.Intent) { hold() } }
        if (android.os.Build.VERSION.SDK_INT >= 33) app.registerReceiver(r, f, Context.RECEIVER_EXPORTED) else app.registerReceiver(r, f)
    }

    /** Android's media volume over the maximum while this phone plays for Lyrion (or its own music): down to it. */
    fun hold() {
        if (cap >= 100 || dac() || (PhoneZone.id == null && !LocalNow.on)) return
        val top = VolumeIndex.ceiling(cap, max)
        if (index > top) { am.setStreamVolume(AudioManager.STREAM_MUSIC, top, 0); AppLog.line("PHONE", "media volume held to its maximum, $cap%") }
    }

    /** The DAC is what plays and Mallard drives its level. */
    private fun dac() = UsbDriver.active
    private fun dacLevel() = UsbDriver.controlsVolume

    /** This phone's own player, running or about to (chosen at home a moment ago). */
    override fun owns(zoneId: String): Boolean = zoneId == PhoneZone.id || zoneId == own || (Store.awayVia && PhoneZone.id != null)   // away, every room is the phone's

    override fun level(): Int? =
        if (dac()) (if (dacLevel()) UsbDriver.volume() else null)
        else Math.round(am.getStreamVolume(AudioManager.STREAM_MUSIC) * 100.0 / max).toInt()

    override fun muted(): Boolean = if (dac()) UsbDriver.isMuted() else am.isStreamMute(AudioManager.STREAM_MUSIC)

    override fun set(value: Int) {
        if (dac()) { if (dacLevel()) UsbDriver.setVolume(value); return }
        // A level off the one it reads always moves a step its way (core VolumeIndex, item 265: 28 → 29 was the same step).
        // Never above the maximum volume (item 267): the step at or under it.
        am.setStreamVolume(AudioManager.STREAM_MUSIC, VolumeIndex.capped(value, index, max, cap), 0)
    }

    override fun step(direction: Int) {
        if (dac()) { if (dacLevel()) UsbDriver.stepVolume(direction > 0); return }
        if (cap < 100) { am.setStreamVolume(AudioManager.STREAM_MUSIC, VolumeIndex.stepped(index, direction, max, cap), 0); return }
        am.adjustStreamVolume(AudioManager.STREAM_MUSIC, if (direction > 0) AudioManager.ADJUST_RAISE else AudioManager.ADJUST_LOWER, 0)
    }

    /**
     * Lyrion's Mallard says this phone's player's maximum volume ("limit", item 267: on every connection and when it is
     * changed): kept, and the level brought under it now.
     */
    fun limit(c: RelayCommand) {
        val n = c.max ?: return
        if (n != ThisPhone.maxVolume) AppLog.line("PHONE", "maximum volume " + (if (n >= 100) "none" else "$n%"))
        ThisPhone.maxVolume = n
        Store.setMaxVolume(app, n)
        if (dac()) { if (dacLevel() && UsbDriver.volume() > n) UsbDriver.setVolume(n) } else hold()
    }

    override fun mute(on: Boolean) {
        if (dac()) { UsbDriver.setMute(on); return }
        am.adjustStreamVolume(AudioManager.STREAM_MUSIC, if (on) AudioManager.ADJUST_MUTE else AudioManager.ADJUST_UNMUTE, 0)
    }

    companion object {
        /**
         * The media session for zone [id]: on this phone's own player (not through a USB DAC, whose level the room-style
         * provider hands to ThisPhone), it plays "locally", so the buttons and the lock screen move Android's media
         * volume. Switched over when it [was] not; true while local. Not while a maximum volume is kept (item 267): Android
         * would move its volume past it, so the keys go through the room-style provider, to [step], which holds to it.
         */
        fun session(s: android.media.session.MediaSession, id: String, was: Boolean): Boolean {
            if (id != PhoneZone.id || UsbDriver.active || ThisPhone.maxVolume < 100) return false
            if (!was) s.setPlaybackToLocal(android.media.AudioAttributes.Builder().setUsage(android.media.AudioAttributes.USAGE_MEDIA)
                .setContentType(android.media.AudioAttributes.CONTENT_TYPE_MUSIC).build())
            return true
        }
    }

    /** The phone's volume buttons on this phone's player: the DAC's level where Mallard drives it (true), else Android's own (false). */
    fun key(up: Boolean): Boolean {
        if (dac() && dacLevel()) { UsbDriver.stepVolume(up); return true }
        return false
    }
}
