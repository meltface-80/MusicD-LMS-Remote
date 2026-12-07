package com.musicd.mallard.client

import org.json.JSONObject

/**
 * Lyrion's own settings, drawn natively (bug-list item 276e; the plugin's LyrionPrefs.pm, GET/POST /api/lms/prefs): the
 * plugin sends the list, Lyrion's words in the server's language, the choices (every number as Lyrion's range of choices)
 * and the values, so Mallard carries no setting of its own and draws whatever it answers — as the web app's
 * public/lyrion-prefs.js does, in these same [WORDS] (lib/lyrionprefs.test.js holds the two tables to each other).
 */
data class LyrionPrefs(val playerId: String?, val sections: List<Section>) {
    data class Section(val id: String, val title: String, val items: List<Item>)
    data class Item(val key: String, val scope: String, val kind: String, val label: String, val note: String, val value: String,
                    val choices: List<Choice>, val after: String?) {
        val isText: Boolean get() = kind == "text"
        /** Lyrion clears its library and rescans everything as soon as this changes: asked first, sent with confirm. */
        val wipes: Boolean get() = after == "wipe"
        /** The words for the value shown (the value itself when it is no choice, or text). */
        val shown: String get() = choices.firstOrNull { it.value == value }?.words ?: value
    }

    /** This answer with [item] as Lyrion read it back. */
    fun with(item: Item): LyrionPrefs = copy(sections = sections.map { s -> s.copy(items = s.items.map { if (it.key == item.key) item else it }) })

    companion object {
        const val PATH = "/api/lms/prefs"

        val WORDS: Map<String, String> = linkedMapOf(
            "label" to "Lyrion's settings",
            "info" to "Lyrion's own settings, in Lyrion's words, for the player chosen in Mallard and for Lyrion's library. Every other setting is on Lyrion's own pages (Server settings, above).",
            "rescan" to "Lyrion uses this from its next scan (Rescan media library, below).",
            "wipe" to "Lyrion clears its library and scans all your music again as soon as this changes. Until it finishes, albums may be missing. Change it?",
            "wiping" to "Lyrion is clearing its library and scanning everything again.",
            "asking" to "Asking Lyrion…",
            "failed" to "Couldn't change Lyrion's setting",
        )

        fun path(playerId: String?): String = PATH + "?player=" + java.net.URLEncoder.encode(playerId ?: "", "UTF-8")

        fun item(j: JSONObject): Item {
            val cs = j.optJSONArray("choices")
            val choices = if (cs == null) emptyList() else (0 until cs.length()).mapNotNull { i -> cs.optJSONObject(i)?.let { Choice(it.optString("value"), it.optString("label")) } }
            return Item(j.optString("key"), j.optString("scope"), j.optString("kind", "choice"), j.optString("label"), j.optString("note"), j.optString("value"),
                choices, if (j.isNull("after")) null else j.optString("after").ifEmpty { null })
        }

        fun parse(j: JSONObject?): LyrionPrefs? {
            val ss = j?.optJSONArray("sections") ?: return null
            val sections = (0 until ss.length()).mapNotNull { i ->
                val s = ss.optJSONObject(i) ?: return@mapNotNull null
                val its = s.optJSONArray("items")
                Section(s.optString("id"), s.optString("title"), if (its == null) emptyList() else (0 until its.length()).mapNotNull { k -> its.optJSONObject(k)?.let { item(it) } })
            }
            val p = j.optJSONObject("player")
            return LyrionPrefs(p?.optString("id")?.ifEmpty { null }, sections)
        }

        /** A change's answer: the item as Lyrion read it back, or null. */
        fun changed(j: JSONObject?): Item? = j?.optJSONObject("item")?.let { item(it) }

        /** The body that changes [item] to [value] (a player's setting names [playerId]). */
        fun body(item: Item, value: String, playerId: String?): JSONObject =
            JSONObject().put("key", item.key).put("value", value).apply {
                if (item.scope == "player" && playerId != null) put("player", playerId)
                if (item.wipes) put("confirm", true)
            }
    }
}
