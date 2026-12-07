package com.musicd.mallard.client

import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/** Mallard's viewer fixes Lyrion's pages by the web app's rules (public/lms-embed-fix.js): change one, change both. */
class LmsEmbedTest {
    private val web: String by lazy {
        generateSequence(File("").absoluteFile) { it.parentFile }.map { File(it, "public/lms-embed-fix.js") }.first { it.exists() }.readText()
    }

    @Test fun theSameRulesAsTheWebApp() {
        // the same pages, the same marker, the same viewport, the same two sheets, never another skin's look (item 276)
        for (part in listOf(LmsEmbed.PATHS, "musicd-embed-fix", "width=device-width, initial-scale=1", "/lms-embed-fix.css", "/lms-embed.css",
                LmsEmbed.SHEETS, "mallard-plugin-page", """^\/(?:Mallard\/)?plugins\//""")) {
            assertTrue("the web app's file has $part", web.contains(part))
            assertTrue("Mallard's script has $part", LmsEmbed.FIX_JS.contains(part))
        }
        for (gone in listOf("material", "Material")) {
            assertTrue("the web app's file names no $gone path", !Regex("""\\/$gone""").containsMatchIn(web))
            assertTrue("Mallard's script names no $gone path", !LmsEmbed.FIX_JS.contains(gone))
        }
    }

    @Test fun lyrionsOwnSheetsNeverReachThePage() {
        for (p in listOf("/slimserver.css", "/skin.css", "/mobile.css")) assertTrue(p, LmsEmbed.blocked(p))
        for (p in listOf("/lms-embed.css", "/html/css/themes/dark.css", "/material/skin.css", "/plugins/x/skin.css", null)) assertTrue("$p", !LmsEmbed.blocked(p))
    }
}
