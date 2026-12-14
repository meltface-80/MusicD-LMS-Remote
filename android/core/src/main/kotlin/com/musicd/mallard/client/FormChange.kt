package com.musicd.mallard.client

/**
 * THE FORM CHANGING UNDER A QUEUE (item 302): off Lyrion's own subnet tracks come as Opus, on it as the files (HomeSubnet).
 * A track already queued keeps the address it was queued with, so one queued at home went on coming as its file over
 * mobile data once the phone had left. When the form changes, each track queued after the playing one is queued again in
 * the new form — unless the phone's cache holds it whole, when it costs nothing however it came.
 */
object FormChange {
    private val OPUS = Regex("[?&]q=opus(?:&kbps=(128|96))?(?:&|$)")

    /** The form a phone track address asks for: "orig" (the file), "opus", "opus128" or "opus96"; null: not a phone track. */
    fun of(path: String): String? {
        if (!path.contains("/api/phone/file?") && !path.contains("/api/phone/track?")) return null
        return OPUS.find(path)?.let { "opus" + it.groupValues[1] } ?: "orig"
    }

    /**
     * Whether a track queued at [path] is to be queued again now that tracks come in [form] (null: the file): it asks for
     * another form, and isn't played from the phone's cache ([held]: a cache key held whole). At home only the file plays
     * (item 307: home stays bit-perfect), so an Opus queued away is queued again as the file even when held.
     */
    fun again(path: String, form: String?, held: (String) -> Boolean): Boolean {
        val was = of(path) ?: return false
        if (was == (form ?: "orig")) return false
        if (form == null) return true
        val key = PhoneStream.cacheKey(path)
        return key == null || !held(key)
    }
}
