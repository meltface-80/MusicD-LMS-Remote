package com.musicd.mallard.client

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Test
import java.io.File
import kotlin.math.roundToInt

/** Mallard's colours are the web page's Mallard palette (style.css `[data-theme="dark"][data-palette="hifi"]`): change one, change both. */
class PaletteTest {
    private val block: String by lazy {
        val css = generateSequence(File("").absoluteFile) { it.parentFile }.map { File(it, "public/style.css") }.first { it.exists() }.readText()
        val at = css.indexOf("[data-theme=\"dark\"][data-palette=\"hifi\"] {")
        css.substring(at, css.indexOf('}', at))
    }

    private fun token(name: String): String? = Regex("--" + Regex.escape(name) + ":\\s*([^;]+);").find(block)?.groupValues?.get(1)?.trim()

    @Test fun theSameColoursAsThePage() {
        for ((name, argb) in Palette.tokens) {
            val css = token(name); assertNotNull("the page has --$name", css)
            assertEquals("--$name", css!!.lowercase(), "#%06x".format(argb and 0xFFFFFF))
        }
    }

    @Test fun theSameGlassAsThePage() {
        for ((name, argb) in Palette.rgbaTokens) {
            val css = token(name); assertNotNull("the page has --$name", css)
            val (r, g, b, a) = Regex("rgba\\((\\d+),\\s*(\\d+),\\s*(\\d+),\\s*([.\\d]+)\\)").find(css!!)!!.destructured
            val want = ((a.toDouble() * 255).roundToInt().toLong() shl 24) or (r.toLong() shl 16) or (g.toLong() shl 8) or b.toLong()
            assertEquals("--$name", "%08x".format(want), "%08x".format(argb))
        }
    }
}
