package com.musicd.mallard.client

import java.net.InetAddress

/**
 * Opus or the file (owner, 14 Dec: "as soon as being off the same subnet as the server transcoding starts"). The phone's
 * tracks come as the file itself ONLY while the phone is on the server's own subnet: a Wi-Fi or Ethernet network of its
 * own (never a VPN) whose prefix holds Lyrion's LAN address (`/api/status` `lan`). Anywhere else they come as Opus —
 * whatever way the server is reached: Mallard's own Tailscale, the Tailscale app or another VPN into home on mobile data,
 * a public address, someone else's Wi-Fi. Before, only Mallard's own Tailscale made Opus, so every other way away played
 * the files themselves over mobile data.
 */
object HomeSubnet {
    /** One of the phone's own addresses on a network, with its prefix length (Android's LinkAddress). */
    data class Link(val address: String, val prefix: Int)

    private val V4 = Regex("""^\d{1,3}(\.\d{1,3}){3}$""")

    /** [s] as an IP literal's bytes, or null (a host name is never looked up here). */
    private fun bytes(s: String): ByteArray? {
        val t = s.trim().removePrefix("[").removeSuffix("]").substringBefore('%')
        if (!V4.matches(t) && !(t.contains(':') && t.all { it.isLetterOrDigit() || it == ':' || it == '.' })) return null
        if (V4.matches(t) && t.split('.').any { it.toInt() > 255 }) return null
        return runCatching { InetAddress.getByName(t).address }.getOrNull()
    }

    /** Whether [ip] is inside [link]'s network. */
    fun contains(link: Link, ip: String): Boolean {
        val a = bytes(link.address) ?: return false
        val b = bytes(ip) ?: return false
        if (a.size != b.size || link.prefix <= 0 || link.prefix > a.size * 8) return false
        for (bit in 0 until link.prefix) {
            val i = bit / 8; val m = 0x80 ushr (bit % 8)
            if ((a[i].toInt() and m) != (b[i].toInt() and m)) return false
        }
        return true
    }

    /** The server's LAN address: what Lyrion says ([lan]), else the saved address when it is an IP literal ([savedHost]); null when neither. */
    fun serverIp(lan: String?, savedHost: String?): String? =
        lan?.takeIf { bytes(it) != null } ?: savedHost?.takeIf { bytes(it) != null }

    /** On the server's subnet over [links] (the phone's Wi-Fi/Ethernet addresses; none off Wi-Fi): null when [serverIp] isn't known. */
    fun on(links: List<Link>, serverIp: String?): Boolean? = serverIp?.let { ip -> links.any { contains(it, ip) } }

    /**
     * The phone's tracks as Opus? Always through Mallard's own Tailscale ([viaEngine]); else unless on the server's
     * subnet ([onSubnet]); with the server's address unknown, unless the home address answered over the Wi-Fi itself
     * ([homeOverWifi]: never a VPN, never mobile data).
     */
    fun transcode(viaEngine: Boolean, onSubnet: Boolean?, homeOverWifi: Boolean): Boolean =
        viaEngine || !(onSubnet ?: homeOverWifi)
}
