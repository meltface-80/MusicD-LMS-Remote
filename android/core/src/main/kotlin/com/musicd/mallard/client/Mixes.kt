package com.musicd.mallard.client

import org.json.JSONObject

/*
 * LYRION'S OWN MIXES (bug-list item 297; a user, 14 Dec: "support the plugins that aren't apps, and show my existing Dynamic
 * Playlists"): Random Mix (Lyrion's own) and the Dynamic Playlists plugin's lists, at the top of the Dynamic Playlists
 * screen, started on the room. The plugin asks Lyrion (GET/POST /api/lms/player/<id>/mixes, ApiMixes.pm); the page's
 * public/lyrion-mixes.js draws the same, in the same words (MixesTest and lib/lyrionmixes.test.js hold them).
 */

/** Random Mix: whether Lyrion [have]s it, the mix [active] (a mode id, or null) and its [modes] (id, label). */
data class RandomMix(val have: Boolean, val active: String?, val modes: List<Pair<String, String>>)

/** One of the Dynamic Playlists plugin's lists. */
data class LyrionDynamic(val id: String, val name: String, val category: String)

/** The plugin's lists: whether Lyrion [have]s it, the one [active] (its id, or null), and how many [more] ask for choices. */
data class DynamicMixes(val have: Boolean, val active: String?, val playlists: List<LyrionDynamic>, val more: Int)

data class Mixes(val random: RandomMix, val dynamic: DynamicMixes) {
    /** Whether there is anything to show: the section is left out otherwise. */
    val shown: Boolean get() = random.have || (dynamic.have && (dynamic.playlists.isNotEmpty() || dynamic.more > 0))

    companion object {
        const val HEAD = "From Lyrion"
        const val RANDOM = "Random Mix"
        const val RANDOM_NOTE = "Lyrion keeps adding at random while it plays."
        const val DYNAMIC = "Lyrion's Dynamic Playlists"
        const val STOP = "Stop"
        const val STOPPED = "Stopped"
        fun more(n: Int) = "$n " + (if (n == 1) "more asks" else "more ask") + " for choices first: start " + (if (n == 1) "it" else "them") + " from Lyrion."
        fun playing(name: String) = "Playing $name"

        /** The plugin's answer; nothing (an older plugin, a server) is neither. */
        fun parse(j: JSONObject?): Mixes {
            val r = j?.optJSONObject("random")
            val d = j?.optJSONObject("dynamic")
            val modes = r?.optJSONArray("modes")?.let { a -> (0 until a.length()).mapNotNull { i -> a.optJSONObject(i)?.let { it.optString("id") to it.optString("label") } } }.orEmpty()
            val lists = d?.optJSONArray("playlists")?.let { a ->
                (0 until a.length()).mapNotNull { i -> a.optJSONObject(i)?.let { o -> LyrionDynamic(o.optString("id"), o.optString("name"), o.optString("category")).takeIf { it.id.isNotEmpty() && it.name.isNotEmpty() } } }
            }.orEmpty()
            fun str(o: JSONObject?, k: String) = o?.takeIf { it.has(k) && !it.isNull(k) }?.optString(k)?.takeIf { it.isNotEmpty() }
            return Mixes(RandomMix(r?.optBoolean("have") == true, str(r, "active"), modes),
                DynamicMixes(d?.optBoolean("have") == true, str(d, "active"), lists, d?.optInt("more") ?: 0))
        }

        /** What a tap sends: a Random Mix mode (or "stop"), or a playlist id (or "stop"). */
        fun randomBody(mode: String): JSONObject = JSONObject().put("random", mode)
        fun dynamicBody(id: String): JSONObject = JSONObject().put("dynamic", id)
    }
}

fun ServerClient.mixes(player: String): Mixes = Mixes.parse(getJson("/api/lms/player/" + java.net.URLEncoder.encode(player, "UTF-8") + "/mixes", 30_000))
fun ServerClient.startMix(player: String, body: JSONObject): JSONObject = post("/api/lms/player/" + java.net.URLEncoder.encode(player, "UTF-8") + "/mixes", body, 30_000)
