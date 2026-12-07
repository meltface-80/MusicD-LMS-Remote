package com.musicd.mallard.client

import org.json.JSONArray
import org.json.JSONObject
import java.net.URLEncoder

/*
 * A plugin's page on Home (owner, 6 Dec, bug-list item 270: "a tap and hold on one of these Qobuz tabs shows an option to
 * add to the home screen as a carousel … the title of the carousel will be the same as the Qobuz tab"). A long press on
 * one of an app's top-page tabs offers Add to Home (POST /api/home/apps/add); the row ("app:<tag>:<key>") goes to the top
 * of Home's layout, moved and switched like the rest, and switching it off takes it away until it is added again. On Home
 * its albums are a carousel (GET /api/home/app), its title the grid of them, where a long press selects and the ⋯ plays
 * them all: each album through its own row's tokens (POST /api/apps/act-all). The web's home-apps.js is the same.
 */

/** A page added to Home: its row [id], the app [tag] and the [title] it was added under. */
data class HomeApp(val id: String, val tag: String, val title: String)

/** A page's albums: the plugin [installed] in Lyrion, the [page] token of the albums' own page, and the [rows]. */
data class HomeAppPage(val installed: Boolean, val title: String, val page: String?, val rows: List<AppRow>) {
    companion object {
        fun parse(j: JSONObject): HomeAppPage {
            val a = j.optJSONArray("rows")
            val rows = if (a == null) emptyList() else (0 until a.length()).mapNotNull { a.optJSONObject(it)?.let(AppRow::parse) }
            return HomeAppPage(j.optBoolean("installed", false), j.optString("title"), j.optString("page").takeIf { it.isNotEmpty() && it != "null" }, rows.filter { !it.line })
        }
    }
}

object HomeApps {
    /** The pages added, as the server last named them (GET or POST /api/settings/home-rows, HomeRows.parse). */
    @Volatile var known: List<HomeApp> = emptyList()

    /** Whether row [id] is a page added to Home. */
    fun isApp(id: String): Boolean = id.startsWith("app:")

    /** The pages added, from GET/POST /api/settings/home-rows' "apps". */
    fun parse(j: JSONObject?): List<HomeApp> {
        val a = j?.optJSONArray("apps") ?: return emptyList()
        return (0 until a.length()).mapNotNull { a.optJSONObject(it) }.map { HomeApp(it.optString("id"), it.optString("tag"), it.optString("title")) }
            .filter { isApp(it.id) && it.title.isNotEmpty() }
    }

    /** Whether a long press on [row], on an app's top page ([atTop]) of app [tag], offers Add to Home: a tab that opens a page. */
    fun canAdd(row: AppRow, atTop: Boolean, tag: String?): Boolean =
        atTop && !tag.isNullOrEmpty() && row.kind == "node" && row.go != null && row.title.isNotBlank()

    /** What Add to Home sends for [row], the [index]th row of app [tag]'s top page. */
    fun addBody(tag: String, row: AppRow, index: Int): JSONObject =
        JSONObject().put("tag", tag).put("title", row.title.trim()).put("image_path", row.imagePath ?: "").put("index", index)

    /** What the menu says. */
    const val ADD = "Add to Home"
    fun added(title: String, was: Boolean): String = if (was) "“$title” is on Home already" else "“$title” added to Home"

    /**
     * The tokens that do [act] to [rows], in the order the server runs them: "play_now" the first album played and the rest
     * added after it; "play_next" each inserted, the last first, so they play in the grid's order; "queue" each added. An
     * album without the token it needs is left out.
     */
    fun tokens(rows: List<AppRow>, act: String): List<String> = when (act) {
        "play_now" -> rows.indexOfFirst { it.play != null }.let { i -> if (i < 0) emptyList() else listOf(rows[i].play!!) + rows.drop(i + 1).mapNotNull { it.add } }
        "play_next" -> rows.mapNotNull { it.insert }.reversed()
        else -> rows.mapNotNull { it.add }
    }

    /** The batch's body. */
    fun actBody(tokens: List<String>, zone: String): JSONObject = JSONObject().put("tokens", JSONArray(tokens)).put("zone_or_output_id", zone)

    /** What came of a batch: [n] albums, [act], to the room [room]; [failed] no longer there. */
    fun said(act: String, n: Int, failed: Int, room: String?): String {
        val verb = when (act) { "play_now" -> "Playing"; "play_next" -> "Playing next:"; else -> "Queued" }
        return "$verb $n album" + (if (n == 1) "" else "s") + (if (failed > 0) " ($failed no longer there)" else "") + " → " + (room ?: "the room")
    }

    /** The ⋯ of a page's grid: Play all, Add all to queue, Select albums (a plugin's albums carry no tags: they aren't the library's). */
    fun page(n: Int): Page? = if (n <= 0) null else Page(n, null, null, listOf("play", "queue", "select"))
}

/** Page [id]'s albums for the room [zone]: [count] of them (a carousel 40, the grid up to 200). */
fun ServerClient.homeApp(id: String, zone: String, count: Int = 40): HomeAppPage =
    HomeAppPage.parse(getJson("/api/home/app?id=" + URLEncoder.encode(id, "UTF-8") + "&zone=" + URLEncoder.encode(zone, "UTF-8") + "&count=" + count, 30_000))

/** [row], the [index]th of app [tag]'s top page, added to Home: the server's answer (id, added, rows, apps). */
fun ServerClient.addHomeApp(tag: String, row: AppRow, index: Int): JSONObject = post("/api/home/apps/add", HomeApps.addBody(tag, row, index), 20_000)

/** [act] done to [rows] in the room [zone]: (done, failed). */
fun ServerClient.homeAppAct(rows: List<AppRow>, act: String, zone: String): Pair<Int, Int> {
    val t = HomeApps.tokens(rows, act)
    if (t.isEmpty()) return 0 to rows.size
    val j = post("/api/apps/act-all", HomeApps.actBody(t, zone), 60_000)
    return j.optInt("done", 0) to j.optInt("failed", 0) + (rows.size - t.size)
}
