package com.musicd.mallard.client

import org.json.JSONObject

/**
 * Mallard as Lyrion's web page (owner, 7 Dec, bug-list item 276: "exactly what Material is, a dedicated skin"). Mallard is
 * one of Lyrion's own skins (the plugin's HTML/Mallard, LyrionSkin.pm); switched on, it is the skin Lyrion's own address
 * opens, switched off the skin before it comes back. Settings → LMS server shows the switch; the web app's
 * public/lyrion-skin.js shows the same in the same [WORDS] (lib/lyrionskin.test.js holds the two tables to each other).
 */
data class LyrionSkin(val skin: String, val mallard: Boolean, val offered: Boolean) {
    /** The line under the switch. */
    val note: String get() = when {
        !offered && !mallard -> WORDS.getValue("missing")
        mallard -> WORDS.getValue("on")
        else -> WORDS.getValue("off").replace("%s", skin.ifEmpty { "Default" })
    }

    /** Whether the switch can be moved: Lyrion lists the skin (or it is already the one in use). */
    val usable: Boolean get() = offered || mallard

    companion object {
        const val INFO_PATH = "/api/lms/settings-info"
        const val SET_PATH = "/api/lms/skin"

        val WORDS: Map<String, String> = linkedMapOf(
            "label" to "Mallard as Lyrion's web page",
            "on" to "On: Lyrion's own address opens Mallard.",
            "off" to "Off: Lyrion's own address opens its skin (%s).",
            "missing" to "Lyrion lists the Mallard skin after its next restart.",
            "info" to "Mallard is one of Lyrion's own skins, as Material is. Switched on, opening Lyrion's address in any browser (port 9000) opens Mallard; switched off, the skin you had before comes back. The same choice is Lyrion's Settings → Interface → Web Interface.",
        )

        /** settings-info's (or a change's) `skin`; null when the answer has none (an older plugin). */
        fun parse(j: JSONObject?): LyrionSkin? {
            val s = j?.optJSONObject("skin") ?: return null
            return LyrionSkin(s.optString("skin", "Default"), s.optBoolean("mallard"), s.optBoolean("offered"))
        }

        fun body(on: Boolean): JSONObject = JSONObject().put("mallard", on)
    }
}
