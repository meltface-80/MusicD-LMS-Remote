package com.musicd.mallard

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import com.musicd.mallard.client.Genre
import com.musicd.mallard.client.LibraryClient
import com.musicd.mallard.client.ServerClient
import com.musicd.mallard.client.WallFilter
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/*
 * The random wall's Filter (item 9; the page's filter sheet, #filter-overlay): All albums, or the random albums of one
 * genre or one decade, the lists read from /api/filters/genres and /api/filters/decades as the page reads them. A choice
 * opens that wall (the genre wall's route, which takes a decade too); All albums goes back to the plain random wall.
 */

/** The sheet: [current] the wall's own filter (on in brass); [onPick] a filter, or null for every album. */
@Composable
internal fun RandomFilterSheet(client: () -> ServerClient?, current: WallFilter?, onPick: (WallFilter?) -> Unit, onClose: () -> Unit) {
    var genres by remember { mutableStateOf<List<Genre>?>(null) }
    var decades by remember { mutableStateOf<List<Genre>?>(null) }
    val open = remember { mutableStateMapOf<String, Boolean>() }
    LaunchedEffect(Unit) {
        val c = client() ?: return@LaunchedEffect
        val lib = LibraryClient { c.getJson(it) }
        genres = withContext(Dispatchers.IO) { runCatching { lib.genres() }.getOrNull() } ?: emptyList()
        decades = withContext(Dispatchers.IO) { runCatching { lib.decades() }.getOrNull() } ?: emptyList()
    }
    fun state(type: String, value: String) = if (current != null && current.type == type && current.value == value) "on" else ""
    Sheet("Filter", onClose, foot = null) {
        FocusChip("All albums", if (current == null) "on" else "") { onPick(null) }
        val g = genres
        FocusSection("genre", "Genres", if (current?.type == "genre") 1 else 0, open, chips = {
            for (x in g.orEmpty()) FocusChip(x.title + (if (x.count > 0) " (" + x.count + ")" else ""), state("genre", x.title)) { onPick(WallFilter("genre", x.title)) }
        }, notes = when { g == null -> listOf("Loading…"); g.isEmpty() -> listOf("No genres in the library."); else -> emptyList() })
        val d = decades
        FocusSection("decade", "Decades", if (current?.type == "decade") 1 else 0, open, chips = {
            for (x in d.orEmpty()) FocusChip(x.title + (if (x.subtitle.isNotEmpty()) " · " + x.subtitle else ""), state("decade", x.title)) { onPick(WallFilter("decade", x.title)) }
        }, notes = when { d == null -> listOf("Loading…"); d.isEmpty() -> listOf("No dated albums in the library."); else -> emptyList() })
    }
}
