package com.musicd.mallard.client

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The file only on the server's own subnet; Opus anywhere else (owner, 14 Dec). */
class HomeSubnetTest {
    private val wifi = listOf(HomeSubnet.Link("192.168.1.23", 24), HomeSubnet.Link("fe80::1c2b:3cff:fe4d:5e6f%wlan0", 64))

    @Test fun theSubnet() {
        assertTrue(HomeSubnet.contains(HomeSubnet.Link("192.168.1.23", 24), "192.168.1.5"))
        assertFalse(HomeSubnet.contains(HomeSubnet.Link("192.168.1.23", 24), "192.168.2.5"))
        assertTrue(HomeSubnet.contains(HomeSubnet.Link("10.0.3.9", 16), "10.0.200.1"))
        assertFalse(HomeSubnet.contains(HomeSubnet.Link("10.0.3.9", 16), "10.1.0.1"))
        assertTrue(HomeSubnet.contains(HomeSubnet.Link("2001:db8:1::23", 64), "2001:db8:1::9"))
        assertFalse(HomeSubnet.contains(HomeSubnet.Link("192.168.1.23", 24), "2001:db8:1::9"))
        assertFalse("a host name is never looked up", HomeSubnet.contains(HomeSubnet.Link("192.168.1.23", 24), "lyrion.local"))
    }

    @Test fun theServersAddress() {
        assertEquals("192.168.1.5", HomeSubnet.serverIp("192.168.1.5", "music.example.org"))
        assertEquals("192.168.1.5", HomeSubnet.serverIp(null, "192.168.1.5"))
        assertNull(HomeSubnet.serverIp(null, "music.example.org"))
        assertNull(HomeSubnet.serverIp("", "999.1.1.1"))
    }

    @Test fun lyrionSaysItsAddress() {
        // Mallard in Lyrion 9.1.2's own answer (the sandbox's), and an older plugin's without it
        val now = Health.parse(org.json.JSONObject("""{"paired":true,"app":"mallard","tailscale":null,"lan":"192.0.2.2","version":"1.6.72","zone_count":0}"""))
        assertEquals("192.0.2.2", now.lan)
        assertNull(Health.parse(org.json.JSONObject("""{"paired":true,"app":"mallard","lan":null}""")).lan)
        assertNull(Health.parse(org.json.JSONObject("""{"paired":true,"app":"mallard"}""")).lan)
    }

    @Test fun opusOffTheSubnetWhateverTheWay() {
        val lan = "192.168.1.5"
        // at home on the Wi-Fi: the file
        assertFalse(HomeSubnet.transcode(false, HomeSubnet.on(wifi, lan), homeOverWifi = true))
        // mobile data and a VPN into home that answers (the Tailscale app, WireGuard): no Wi-Fi of its own, Opus
        assertTrue(HomeSubnet.transcode(false, HomeSubnet.on(emptyList(), lan), homeOverWifi = false))
        // mobile data, Lyrion on a public address, no Tailscale: Opus
        assertTrue(HomeSubnet.transcode(false, HomeSubnet.on(emptyList(), lan), homeOverWifi = false))
        // someone else's Wi-Fi that reaches the server's public address: answers over the Wi-Fi, still Opus
        assertTrue(HomeSubnet.transcode(false, HomeSubnet.on(listOf(HomeSubnet.Link("10.20.0.7", 24)), lan), homeOverWifi = true))
        // Mallard's own Tailscale: always Opus
        assertTrue(HomeSubnet.transcode(true, HomeSubnet.on(wifi, lan), homeOverWifi = true))
        // the server's address unknown: the file only when home answered over the Wi-Fi itself
        assertFalse(HomeSubnet.transcode(false, HomeSubnet.on(wifi, null), homeOverWifi = true))
        assertTrue(HomeSubnet.transcode(false, HomeSubnet.on(wifi, null), homeOverWifi = false))
    }
}
