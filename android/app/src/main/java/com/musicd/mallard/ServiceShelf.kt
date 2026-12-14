package com.musicd.mallard

import android.widget.Toast
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.musicd.mallard.client.AlbumSummary
import com.musicd.mallard.client.AppRow
import com.musicd.mallard.client.ArtistDiscography
import com.musicd.mallard.client.Failure
import com.musicd.mallard.client.Palette
import com.musicd.mallard.client.ServerClient
import com.musicd.mallard.client.ServiceLibraryRef
import com.musicd.mallard.client.WallPrefs
import com.musicd.mallard.client.artistDiscography
import com.musicd.mallard.client.markOwned
import com.musicd.mallard.client.setServiceLibrary
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/**
 * Every album of theirs (owner, bug-list item 32; the web's artist-disc.js): the albums the library hasn't, on each
 * streaming service Lyrion has (Qobuz first, then TIDAL…; /api/artist-discography, lib/discography.js), one edition each,
 * newest first. Asked once the library's are in ([ready]), so the page never waits on a service; nothing when no service
 * has any. Each tile wears its service's mark and a ＋ that puts it in that service's library (item 30); a tap opens its
 * album page (AppAlbumOpen, through [onPage]). Under the server's heading ("More on Qobuz and TIDAL"), ahead of block [before].
 * Item 294: the singles and EPs wait behind a switch (Store.discShorts, this phone's); a long press says "I have this album",
 * and those are kept apart behind a second switch, where a long press puts one back.
 */
@Composable
internal fun serviceShelf(asked: String, ready: Boolean, before: Int, prefs: WallPrefs, client: () -> ServerClient?, onPage: (String, String?) -> Unit): GridExtra? {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var disc by remember(asked) { mutableStateOf<ArtistDiscography?>(null) }
    var again by remember(asked) { mutableIntStateOf(0) }   // asked again after a mark (the server keeps the services' answer)
    var shorts by remember { mutableStateOf(Store.discShorts(context)) }
    var showMarked by remember(asked) { mutableStateOf(false) }
    LaunchedEffect(asked, ready, again) {
        if (!ready || (disc != null && again == 0)) return@LaunchedEffect
        val c = client() ?: return@LaunchedEffect
        withContext(Dispatchers.IO) { runCatching { c.artistDiscography(asked, NativeShell.zone) }.getOrNull() }?.let { disc = it }
    }
    val d = disc?.takeIf { !it.empty } ?: return null
    val (_, coverPx) = wallColumns(prefs)
    val shown = d.shown(shorts)
    val list = shown + (if (showMarked) d.marked else emptyList())
    val mark = { r: AppRow, on: Boolean ->
        scope.launch {
            val c = client() ?: return@launch
            withContext(Dispatchers.IO) { runCatching { c.markOwned(asked, r.title, on) } }
                .onSuccess { Toast.makeText(context, if (on) "Marked as in your library" else "Back under More on", Toast.LENGTH_SHORT).show(); again++ }
                .onFailure { Toast.makeText(context, Failure.said(it, "Couldn't keep that"), Toast.LENGTH_SHORT).show() }
        }
        Unit
    }
    val switches: @Composable () -> Unit = {
        DiscSwitches(d.shortCount, shorts, { shorts = !shorts; Store.setDiscShorts(context, shorts) }, d.marked.size, showMarked) { showMarked = !showMarked }
    }
    val head = if (d.shortCount == 0 && d.marked.isEmpty()) null else switches
    return GridExtra(before, d.heading, list.size, key = { (if (it >= shown.size) "m" else "") + (list[it].go ?: "disc$it") }, head = head) { i ->
        val isMarked = i >= shown.size
        DiscTile(list[i], prefs, coverPx, client, onPage, isMarked) { mark(list[i], !isMarked) }
    }
}

/** The shelf's switches: its singles and EPs ([shortCount]), and the albums marked "I have this" ([marked]). */
@Composable
private fun DiscSwitches(shortCount: Int, shorts: Boolean, onShorts: () -> Unit, marked: Int, showMarked: Boolean, onMarked: () -> Unit) {
    Row(Modifier.fillMaxWidth().padding(bottom = 4.dp), horizontalArrangement = Arrangement.spacedBy(18.dp)) {
        val color = MaterialTheme.colorScheme.secondary
        if (shortCount > 0) Text((if (shorts) "Hide" else "Show") + " singles & EPs ($shortCount)", Modifier.clickable(onClick = onShorts).padding(vertical = 8.dp), color = color, fontSize = 14.sp)
        if (marked > 0) Text("$marked you have · " + (if (showMarked) "Hide" else "Show"), Modifier.clickable(onClick = onMarked).padding(vertical = 8.dp), color = color, fontSize = 14.sp)
    }
}

/** One of an artist's albums on a service: its mark, ＋ into that service's library (then ✓), a tap its album page; a long
 *  press its one choice, "I have this album" ([marked]: "Not in my library"), sent through [onMark]. */
@Composable
private fun DiscTile(r: AppRow, prefs: WallPrefs, coverPx: Int, client: () -> ServerClient?, onPage: (String, String?) -> Unit, marked: Boolean, onMark: () -> Unit) {
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    var added by remember(r) { mutableStateOf(false) }
    var menu by remember(r) { mutableStateOf(false) }
    Box(if (marked) Modifier.alpha(0.55f) else Modifier) {
        AlbumTile(AlbumSummary(-1L, r.title, r.year?.toString() ?: r.subtitle.orEmpty(), r.imageKey, null, null, null, r.service), prefs, coverPx, client,
            onLongPress = { menu = true }) {
            r.go?.let { go -> AppAlbumOpen.row = r; onPage("app-page", r.title + "\n" + go) }
        }
        DropdownMenu(expanded = menu, onDismissRequest = { menu = false }, shape = RoundedCornerShape(10.dp), containerColor = paletteColor(Palette.BG_ELEV_2),
            border = BorderStroke(1.dp, MaterialTheme.colorScheme.outline)) {
            DropdownMenuItem(text = { Text(if (marked) "Not in my library" else "I have this album", fontSize = 15.sp, lineHeight = 21.sp) },
                contentPadding = PaddingValues(10.dp), onClick = { menu = false; onMark() })
        }
        val ref = if (marked) null else ServiceLibraryRef.app(r)
        if (ref != null) Box(Modifier.align(Alignment.TopStart).padding(6.dp).size(30.dp).clip(CircleShape).background(Color(0x8C000000))
            .clickable(enabled = !added) {
                val c = client() ?: return@clickable
                scope.launch {
                    val got = withContext(Dispatchers.IO) { runCatching { c.setServiceLibrary(ref, true) } }
                    got.onSuccess { s -> added = s.inLibrary != false; Toast.makeText(context, if (added) s.said() else "Couldn't add that album", Toast.LENGTH_SHORT).show() }
                        .onFailure { Toast.makeText(context, Failure.said(it, "Couldn't add that album"), Toast.LENGTH_SHORT).show() }
                }
            }, contentAlignment = Alignment.Center) {
            Text(if (added) "✓" else "＋", color = if (added) MaterialTheme.colorScheme.secondary else Color.White, fontSize = 17.sp, lineHeight = 20.sp)
        }
    }
}
