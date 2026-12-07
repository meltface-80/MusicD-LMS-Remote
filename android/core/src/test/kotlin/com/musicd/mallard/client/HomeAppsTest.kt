package com.musicd.mallard.client

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** A plugin's page on Home (item 270): what a long press offers, the rows named, a batch's tokens, the grid's ⋯. */
class HomeAppsTest {
    private fun album(n: Int, play: Boolean = true) = AppRow("playable", "Album $n", "Artist $n", "url-$n", null, go = "go$n",
        play = if (play) "play$n" else null, add = "add$n", insert = "insert$n", albumPage = true)
    private val tab = AppRow("node", "New Releases", null, null, "plugins/Qobuz/html/images/new.png", go = "new", glyph = true)

    @Test fun `a long press offers Add to Home only on an app top page, on a tab that opens a page`() {
        assertTrue(HomeApps.canAdd(tab, atTop = true, tag = "qobuz"))
        assertFalse("deeper in the app", HomeApps.canAdd(tab, atTop = false, tag = "qobuz"))
        assertFalse("not knowing the app", HomeApps.canAdd(tab, atTop = true, tag = null))
        assertFalse("an album", HomeApps.canAdd(album(1), atTop = true, tag = "qobuz"))
        assertFalse("a search row", HomeApps.canAdd(AppRow("search", "Search", null, null, null, search = "s"), atTop = true, tag = "qobuz"))
        assertFalse("a tab that opens nothing", HomeApps.canAdd(tab.copy(go = null), atTop = true, tag = "qobuz"))
    }

    @Test fun `an app top page known by its token, from the app list read`() {
        AppList.parse(JSONObject("""{"apps":[{"tag":"qobuz","name":"Qobuz","go":"root-q"}],"radio":[]}"""))
        assertEquals("qobuz", AppRoots.tagOf("root-q"))
        assertNull("a page further in", AppRoots.tagOf("new"))
    }

    @Test fun `what Add to Home sends - the app, the tab title, its picture and place`() {
        val b = HomeApps.addBody("qobuz", tab.copy(title = " New Releases "), 1)
        assertEquals("qobuz", b.getString("tag")); assertEquals("New Releases", b.getString("title"))
        assertEquals("plugins/Qobuz/html/images/new.png", b.getString("image_path")); assertEquals(1, b.getInt("index"))
        assertEquals("“New Releases” added to Home", HomeApps.added("New Releases", false))
        assertEquals("“New Releases” is on Home already", HomeApps.added("New Releases", true))
    }

    @Test fun `the rows named from the server answer, and listed in Settings under that name`() {
        val apps = HomeApps.parse(JSONObject("""{"rows":[],"apps":[{"id":"app:qobuz:0123456789","tag":"qobuz","title":"New Releases"},{"id":"bad","tag":"x","title":"Y"},{"id":"app:qobuz:aaaaaaaaaa","tag":"qobuz","title":""}]}"""))
        assertEquals(listOf(HomeApp("app:qobuz:0123456789", "qobuz", "New Releases")), apps)
        val rows = listOf(HomeRow("app:qobuz:0123456789", true, null), HomeRow("app:gone:1111111111", true, null), HomeRow("history", false, null))
        assertEquals("app:qobuz:0123456789,history", HomeRowsSettings.listed(rows, apps).joinToString(",") { it.id })
        assertEquals("New Releases", HomeRowsSettings.listed(rows, apps)[0].name)
        assertEquals("moved past like any row", "app:qobuz:0123456789,history,app:gone:1111111111", HomeRowsSettings.swapped(rows, "history", -1).joinToString(",") { it.id })
        assertEquals("history,app:qobuz:0123456789,app:gone:1111111111", HomeRowsSettings.swapped(listOf(rows[0], rows[2], rows[1]), "history", -1).joinToString(",") { it.id })
        assertTrue(HomeApps.isApp("app:qobuz:0123456789")); assertFalse(HomeApps.isApp("history"))
        HomeRows.parse(JSONObject("""{"rows":[{"id":"app:qobuz:0123456789","on":true}],"apps":[{"id":"app:qobuz:0123456789","tag":"qobuz","title":"Bestsellers"}]}"""))
        assertEquals("the layout's answer names them for Home", "Bestsellers", HomeApps.known.single().title)
        HomeRows.parse(JSONObject("""{"rows":[]}"""))
        assertEquals("an older server's answer leaves them as they were", 1, HomeApps.known.size)
    }

    @Test fun `a batch tokens, in the order the server runs them`() {
        val rows = listOf(album(1), album(2), album(3))
        assertEquals("the first played, the rest added after it", listOf("play1", "add2", "add3"), HomeApps.tokens(rows, "play_now"))
        assertEquals("each inserted, the last first: they play in the grid's order", listOf("insert3", "insert2", "insert1"), HomeApps.tokens(rows, "play_next"))
        assertEquals(listOf("add1", "add2", "add3"), HomeApps.tokens(rows, "queue"))
        assertEquals("the first that plays starts it", listOf("play2", "add3"), HomeApps.tokens(listOf(album(1, play = false), album(2), album(3)), "play_now"))
        assertEquals("nothing that plays: nothing", emptyList<String>(), HomeApps.tokens(listOf(album(1, play = false)), "play_now"))
        assertEquals(1, HomeApps.actBody(listOf("a"), "z").getJSONArray("tokens").length())
        assertEquals("z", HomeApps.actBody(listOf("a"), "z").getString("zone_or_output_id"))
    }

    @Test fun `what a batch says, and the grid page menu`() {
        assertEquals("Playing 3 albums → Kitchen", HomeApps.said("play_now", 3, 0, "Kitchen"))
        assertEquals("Queued 1 album (2 no longer there) → the room", HomeApps.said("queue", 1, 2, null))
        assertEquals("Playing next: 2 albums → Den", HomeApps.said("play_next", 2, 0, "Den"))
        assertEquals(listOf("play", "queue", "select"), HomeApps.page(5)!!.rows)
        assertEquals(5, HomeApps.page(5)!!.count)
        assertNull(HomeApps.page(0))
    }

    @Test fun `a page albums parsed, its lines left out`() {
        val p = HomeAppPage.parse(JSONObject("""{"installed":true,"title":"New Releases","page":"tok","rows":[{"kind":"playable","title":"A","go":"g","play":"p","album_page":true},{"kind":"text","title":"Week","line":true}]}"""))
        assertTrue(p.installed); assertEquals("tok", p.page); assertEquals(listOf("A"), p.rows.map { it.title })
        assertNull(HomeAppPage.parse(JSONObject("""{"installed":false,"title":"X","page":null,"rows":[]}""")).page)
    }

    /** Item 274: ListenBrainz Fresh Releases removed from Lyrion, its rows stayed in Settings → Home Screen. */
    @Test fun `a row whose plugin Lyrion lacks is not listed, and keeps its place`() {
        val j = JSONObject("""{"rows":[{"id":"lbforyou","on":true},{"id":"history","on":true},{"id":"lbnew","on":false},{"id":"library","on":true}],"apps":[],"absent":["lbforyou","lbnew"]}""")
        val rows = HomeRows.parse(j)
        assertEquals(setOf("lbforyou", "lbnew"), HomeRows.absent)
        assertEquals("history,library", HomeRowsSettings.listed(rows).joinToString(",") { it.id })
        assertEquals("moved past the hidden one, which stays put", "lbforyou,library,lbnew,history", HomeRowsSettings.swapped(rows, "history", 1).joinToString(",") { it.id })
        assertEquals("saved whole: its state kept", false, HomeRowsSettings.body(rows).getJSONArray("rows").getJSONObject(2).getBoolean("on"))
        HomeRows.parse(JSONObject("""{"rows":[{"id":"lbnew","on":true}]}"""))
        assertEquals("an answer that names none (an older plugin): nothing hidden", emptySet<String>(), HomeRows.absent)
    }
}
