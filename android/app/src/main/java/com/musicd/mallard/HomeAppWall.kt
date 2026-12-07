package com.musicd.mallard

import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.musicd.mallard.client.AlbumSummary
import com.musicd.mallard.client.AppRow
import com.musicd.mallard.client.Failure
import com.musicd.mallard.client.HomeApps
import com.musicd.mallard.client.NavItem
import com.musicd.mallard.client.NavList
import com.musicd.mallard.client.ServerClient
import com.musicd.mallard.client.WallPrefs
import com.musicd.mallard.client.homeApp
import com.musicd.mallard.client.homeAppAct
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/*
 * A plugin's page added to Home, as a wall (owner, 6 Dec, bug-list item 270: "the title will be tappable and open to an album
 * grid, same style as other album grids. Same options available with long press and the overflow menu options"): the
 * page's albums in the Library's tiles, its title at the head; a tile opens the album (the library's page, a plugin album's
 * own, a release's first match); a long press starts selecting, the ⋯ with the count plays, plays next or queues the picks,
 * and the page's ⋯ plays or queues them all or starts selecting. The albums aren't the library's: each goes through its own
 * row's tokens (core HomeApps). The web's home-apps.js is the same.
 */

/** The wall of page [id] (a row of Home's, "app:…"). */
@Composable
internal fun HomeAppWall(id: String, prefs: WallPrefs, zoneId: String, client: () -> ServerClient?, onBack: () -> Unit, onAlbum: (Long, String, NavList) -> Unit,
                         onNowPlaying: (String) -> Unit, onRoom: (String) -> Unit, onNav: (String) -> Unit, onPage: (String, String?) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var zone by remember { mutableStateOf(zoneId) }
    val room = followRoom(zone, client)
    // What the carousel showed, at once, while the whole page is read (its tokens are the carousel's: they live 30 minutes)
    var rows by remember(id) { mutableStateOf(HomeKept.appRows[id].orEmpty()) }
    var loaded by remember(id) { mutableStateOf(false) }
    var failed by remember(id) { mutableStateOf(false) }
    var banner by remember(id) { mutableStateOf<Pair<String, Boolean>?>(null) }
    var selecting by remember { mutableStateOf(false) }
    var picks by remember { mutableStateOf<Set<Int>>(emptySet()) }
    var finding by remember { mutableStateOf(false) }
    val title = HomeKept.apps.firstOrNull { it.id == id }?.title ?: ""
    val (cols, coverPx) = wallColumns(prefs, false)
    fun toast(text: String) = Toast.makeText(context, text, Toast.LENGTH_SHORT).show()
    BackHandler { if (selecting) { selecting = false; picks = emptySet() } else onBack() }
    fun load() {
        val c = client() ?: return
        scope.launch {
            withContext(Dispatchers.IO) { runCatching { c.homeApp(id, zone, 200) } }
                .onSuccess { p -> rows = p.rows; banner = if (p.rows.isEmpty()) (if (!p.installed) "That app isn’t in Lyrion any more." else "Nothing here right now.") to false else null; failed = false }
                .onFailure { e -> if (rows.isEmpty()) banner = ("Couldn’t load: " + Failure.said(e, "no answer")) to true; failed = Failure.worthAgain(e) }
            loaded = true
        }
    }
    LaunchedEffect(id) { load() }
    AskAgain(failed) { load() }
    // Each album a tile; its place on the page is what is picked (the plugin's albums have no library offset to pick by).
    val shown = rows.mapIndexed { i, r -> AlbumSummary(-(1_000_000L + i), r.title, r.subtitle.orEmpty(), r.imageKey, null, null, null, r.source.takeIf { r.albumOffset == null }) }
    fun open(i: Int) {
        if (selecting) { picks = if (i in picks) picks - i else picks + i; return }
        val r = rows.getOrNull(i) ?: return
        openAppRow(r, zone, client(), scope, { finding }, { finding = it }, onAlbum, onPage)
    }
    fun act(what: String, chosen: List<AppRow>) {
        if (what == "clear") { selecting = false; picks = emptySet(); return }
        val c = client() ?: return
        if (zone.isEmpty()) { toast("Pick a zone first"); return }
        scope.launch {
            val said = withContext(Dispatchers.IO) { runCatching { c.homeAppAct(chosen, what, zone).let { (n, f) -> HomeApps.said(what, n, f, room.zoneName) } }
                .getOrElse { e -> if (e is ServerClient.ServerException && e.status == 410) { load(); "That page has expired — try again" } else Failure.said(e, "Couldn't reach the server") } }
            toast(said); selecting = false; picks = emptySet()
        }
    }
    val grid = rememberLazyGridState()
    val list = rememberLazyListState()
    Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background)) {
        AlbumGrid(listOf(GridBlock(null, shown)), prefs, cols, coverPx, client, loaded || rows.isNotEmpty(), picks.map { shown[it].offset }.toSet(), grid, list,
            onOpen = ::open, onLongPress = { i -> if (!selecting) { selecting = true; picks = setOf(i) } }) {
            WallHead(title, prefs, banner)
        }
        WallBack(onBack)
        val chosen = picks.sorted().mapNotNull { rows.getOrNull(it) }
        if (picks.isNotEmpty()) AlbumSelectMenu(picks.size, { act(it, chosen) }, Modifier.align(Alignment.TopEnd).padding(end = 14.dp, top = 12.dp), plugin = true)
        else PageMenuButton(HomeApps.page(rows.size), { row -> when (row) { "play" -> act("play_now", rows); "queue" -> act("queue", rows); "select" -> selecting = true } },
            Modifier.align(Alignment.TopEnd).padding(end = 14.dp, top = 12.dp))
        BottomDock(Modifier.align(Alignment.BottomCenter), mini = { MiniPlayer(zone, room, client, onOpen = { onNowPlaying(zone) }, onRoom = { z -> zone = z; onRoom(z) }, onPage = onPage) }) {
            if (selecting && picks.isEmpty()) SelectBar(onCancel = { selecting = false })
            else TouchNav("", onTap = onNav)
        }
    }
}

/**
 * A plugin's album tapped (Home's ListenBrainz rows, a page added to Home, its wall): the library's album page, a release's
 * first streaming match (item 192; one looked for at a time: [finding]), a plugin album's own page (AppAlbumOpen), else
 * the plugin's page for it, as in Apps.
 */
internal fun openAppRow(r: AppRow, zone: String, c: ServerClient?, scope: CoroutineScope, finding: () -> Boolean, setFinding: (Boolean) -> Unit,
                        onAlbum: (Long, String, NavList) -> Unit, onPage: (String, String?) -> Unit) {
    val o = r.albumOffset
    if (o != null) onAlbum(o, zone, NavList(listOf(NavItem(o, r.title)), 0))
    else if (r.release && c != null) { if (!finding()) { setFinding(true)
        scope.launch { val hit = firstMatchOf(c, r, zone); setFinding(false)
            val ho = hit?.albumOffset; val hg = hit?.go
            if (hit != null && ho != null) onAlbum(ho, zone, NavList(listOf(NavItem(ho, hit.title)), 0))
            else if (hit != null && hg != null) { AppAlbumOpen.row = hit; onPage("app-page", hit.title + "\n" + hg) }
            else r.go?.let { onPage("app-page", r.title + "\n" + it) } } } }
    else if (r.albumPage && r.go != null) { AppAlbumOpen.row = r; onPage("app-page", r.title + "\n" + r.go) }
    else r.go?.let { onPage("app-page", r.title + "\n" + it) }
}
