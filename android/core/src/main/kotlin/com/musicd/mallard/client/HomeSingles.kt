package com.musicd.mallard.client

/**
 * Settings → Home Screen → Singles on Home (owner, 12 Dec, bug-list item 286; a user's: "still seeing the odd single showing
 * up here"). Off, the default, Home's rows, Random Album and the random walls leave out what Lyrion calls a single (its
 * release type; the plugin's HomeSingles.pm); the Library, Search and artist pages still show them. The switch is the
 * plugin's /api/settings/home-singles { show }; the page's home-singles.js says the same words (lib/homesingles.test.js).
 */
object HomeSingles {
    const val NAME = "Singles on Home"
    const val NOTE = "Off: Home's rows, Random Album and the random walls leave out what Lyrion calls a single. The Library, Search and artist pages still show them."

    /** What a change says once it is saved. */
    fun said(show: Boolean): String = if (show) "Singles are shown on Home again" else "Singles are left out of Home"

    /** Home's Library row's query for the Library's sort [order] ("sort=…&dir=…"): `home=1` first, so the plugin leaves out singles while they are. */
    fun rowQuery(order: String): String = if (order.isEmpty()) "home=1" else "home=1&$order"
}
