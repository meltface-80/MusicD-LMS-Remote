package com.musicd.mallard.client

/**
 * "Lyrion is starting" (owner, bug-list item 243): with no library kept on disk yet (Mallard's very first start in
 * Lyrion, or a new cache folder), the plugin reads the whole library from Lyrion before any screen can answer. While
 * /api/status says so, Home says it at its head and looks again every [LOOK_MS]. The web page's words are the same
 * (public/library-starting.js; lib/librarystarting.test.js holds them equal).
 */
object LibraryStarting {
    const val WORDS = "Lyrion has just started Mallard: it is reading your library for the first time. Screens fill in as soon as it has."
    const val LOOK_MS = 3000L

    /** Whether Home shows the notice: Mallard in Lyrion, reading its first library. */
    fun shows(h: Health?): Boolean = h != null && h.inLyrion && !h.ready && h.building
}
