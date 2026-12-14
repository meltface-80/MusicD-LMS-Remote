package com.musicd.mallard

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.musicd.mallard.client.Failure
import com.musicd.mallard.client.Mixes
import com.musicd.mallard.client.Palette
import com.musicd.mallard.client.ServerClient
import com.musicd.mallard.client.mixes
import com.musicd.mallard.client.startMix
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject

/** The last answer per room, drawn at once when the screen comes back, then asked again (item 56). */
private val kept = HashMap<String, Mixes>()

/**
 * Lyrion's own mixes at the top of the Dynamic Playlists screen (item 297; the page's lyrion-mixes.js): Random Mix's modes,
 * and the Dynamic Playlists plugin's lists by category, each started on [zone]; nothing when Lyrion has neither.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun LyrionMixes(zone: String, client: () -> ServerClient?) {
    var mixes by remember(zone) { mutableStateOf(kept[zone]) }
    var asks by remember { mutableIntStateOf(0) }
    val toast = rememberToast()
    val scope = rememberCoroutineScope()
    LaunchedEffect(zone, asks) {
        val c = client() ?: return@LaunchedEffect
        if (zone.isEmpty()) return@LaunchedEffect
        withContext(Dispatchers.IO) { runCatching { c.mixes(zone) } }.onSuccess { kept[zone] = it; mixes = it }
    }
    fun start(body: JSONObject, said: String) {
        val c = client() ?: return
        if (zone.isEmpty()) { toast("Pick a player first"); return }
        scope.launch {
            withContext(Dispatchers.IO) { runCatching { c.startMix(zone, body) } }
                .fold({ toast(said) }, { toast(Failure.said(it, "Couldn't start that")) })
            asks++
        }
    }
    val m = mixes ?: return
    if (!m.shown) return
    val dim = paletteColor(Palette.TEXT_DIM)
    Column(Modifier.fillMaxWidth().padding(top = 4.dp, bottom = 14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(Mixes.HEAD.uppercase(), color = MaterialTheme.colorScheme.secondary, fontSize = 11.sp, fontWeight = FontWeight.W700, letterSpacing = 1.3.sp)
        if (m.random.have) {
            Text(Mixes.RANDOM, color = MaterialTheme.colorScheme.onSurface, fontSize = 15.sp, fontWeight = FontWeight.W600)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                for ((id, label) in m.random.modes) MixPill(label, m.random.active == id) { start(Mixes.randomBody(id), Mixes.playing(Mixes.RANDOM + " · " + label)) }
                if (m.random.active != null) MixPill(Mixes.STOP, false) { start(Mixes.randomBody("stop"), Mixes.STOPPED) }
            }
            Text(Mixes.RANDOM_NOTE, color = dim, fontSize = 12.5.sp, lineHeight = 18.sp)
        }
        val d = m.dynamic
        if (d.have && (d.playlists.isNotEmpty() || d.more > 0)) {
            Text(Mixes.DYNAMIC, Modifier.padding(top = 8.dp), color = MaterialTheme.colorScheme.onSurface, fontSize = 15.sp, fontWeight = FontWeight.W600)
            var cat: String? = null
            for (p in d.playlists) {
                if (p.category.isNotEmpty() && p.category != cat) { cat = p.category; Text(p.category, Modifier.padding(top = 6.dp), color = dim, fontSize = 12.sp) }
                val on = d.active == p.id
                Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).clip(RoundedCornerShape(10.dp)).clickable { start(Mixes.dynamicBody(p.id), Mixes.playing(p.name)) },
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(p.name, Modifier.weight(1f), color = if (on) MaterialTheme.colorScheme.secondary else MaterialTheme.colorScheme.onSurface, fontSize = 15.sp,
                        fontWeight = if (on) FontWeight.W600 else FontWeight.W400, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text(if (on) "♪" else "▶", color = MaterialTheme.colorScheme.secondary, fontSize = 13.sp)
                }
                HorizontalDivider(color = paletteColor(Palette.PANEL_HAIRLINE))
            }
            if (d.active != null) MixPill(Mixes.STOP, false) { start(Mixes.dynamicBody("stop"), Mixes.STOPPED) }
            if (d.more > 0) Text(Mixes.more(d.more), color = dim, fontSize = 12.5.sp, lineHeight = 18.sp)
        }
        HorizontalDivider(Modifier.padding(top = 6.dp), color = paletteColor(Palette.PANEL_HAIRLINE))
    }
}

/** A mix's pill: plain, or on (in brass). */
@Composable
private fun MixPill(label: String, on: Boolean, onTap: () -> Unit) {
    Box(Modifier.clip(RoundedCornerShape(999.dp)).background(if (on) paletteColor(Palette.ACCENT_SOFT) else paletteColor(Palette.BG_ELEV_2))
        .border(1.dp, if (on) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outline, RoundedCornerShape(999.dp))
        .clickable(onClick = onTap).heightIn(min = 36.dp).padding(horizontal = 16.dp, vertical = 8.dp), contentAlignment = Alignment.Center) {
        Text(label, color = MaterialTheme.colorScheme.onSurface, fontSize = 14.sp, fontWeight = FontWeight.W600)
    }
}
