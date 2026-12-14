package com.musicd.mallard.client

/**
 * PLAY AFTER THE NETWORK CHANGED WHILE PAUSED (item 307): paused on Wi-Fi and gone, the connection the phone's player held
 * for its track can drop, and the track fails with nothing playing. It is not skipped then: it stays where it paused, and
 * the next Play loads it again over the network the phone has now (PhoneRelay). Playing, a failure is still a failure.
 */
object PausedLoss {
    /** Media3's PlaybackException codes for the network, the connection and the server's answer (2000–2999). */
    fun network(code: Int): Boolean = code in 2000..2999
    /** A track that failed with [code]: kept to be loaded again at Play, rather than skipped ([playWhenReady] false: paused). */
    fun keep(code: Int, playWhenReady: Boolean): Boolean = !playWhenReady && network(code)
}
