package com.musicd.mallard.client

import com.sun.net.httpserver.HttpServer
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.net.InetSocketAddress

/** Settings open as they were last seen (SettingsKept): the client keeps the server's answers to Settings' reads as they come. */
class SettingsKeptTest {
    private val server = HttpServer.create(InetSocketAddress("127.0.0.1", 0), 0).apply {
        createContext("/") { ex ->
            val body = when (ex.requestURI.path) {
                "/api/settings/shelf" -> """{"enabled":true}"""
                else -> """{"ok":true}"""
            }.toByteArray()
            ex.responseHeaders.add("Content-Type", "application/json"); ex.sendResponseHeaders(200, body.size.toLong()); ex.responseBody.use { it.write(body) }
        }
        start()
    }
    private val client = ServerClient(ServerAddress("127.0.0.1", server.address.port))

    @After fun stop() { server.stop(0); SettingsKept.reset() }

    @Test fun theClientKeepsSettingsReads() {
        SettingsKept.reset()
        assertNull(SettingsKept.last("/api/settings/shelf"))
        client.setting("shelf")
        assertEquals(true, SettingsKept.last("/api/settings/shelf")?.optBoolean("enabled"))
        client.getJson("/api/zones")
        assertNull("only Settings' reads are kept", SettingsKept.last("/api/zones"))
    }
}
