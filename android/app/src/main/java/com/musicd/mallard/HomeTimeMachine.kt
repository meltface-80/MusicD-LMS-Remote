package com.musicd.mallard

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.musicd.mallard.client.Failure
import com.musicd.mallard.client.ServerClient
import com.musicd.mallard.client.TimeMachine
import com.musicd.mallard.client.TimeMachineTile
import com.musicd.mallard.client.WallPrefs
import com.musicd.mallard.client.startTimeMachine
import com.musicd.mallard.client.timeMachine
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/*
 * Home's Audio Time-Machine row (bug-list item 311; the page's home-timemachine.js, the same words: core TimeMachine.kt).
 * Audio Time-Machine is the owner's own Lyrion plugin; its ways to play are tiles wearing the Random Album's disc
 * (DiscTile), the one playing lit and a Stop after them while it plays. A tap starts it on the room; it is asked again a
 * moment later, since Audio Time-Machine answers at once and finds the music after: a way that found nothing is said.
 * Read on each Home visit (HomeKept.refresh), for the room; hidden while Lyrion hasn't the plugin.
 */

/** The row, while Lyrion has the plugin: its heading, its note, its tiles. */
@Composable
internal fun HomeTimeMachine(prefs: WallPrefs, zone: String, gap: Dp, client: () -> ServerClient?, scope: CoroutineScope, heading: @Composable () -> Unit, toast: (String) -> Unit) {
    val tm = HomeKept.timeMachine
    var busy by remember { mutableStateOf<String?>(null) }   // the tile asked, turning until it is answered
    fun start(t: TimeMachineTile) {
        val c = client() ?: return
        if (zone.isEmpty()) { toast("Select a zone first"); return }
        if (busy != null) return
        busy = t.id
        scope.launch {
            val r = withContext(Dispatchers.IO) { runCatching { c.startTimeMachine(zone, t.id) } }
            busy = null
            r.onFailure { toast(Failure.said(it, "Audio Time-Machine could not start it")); return@launch }
            if (t.id == "stop") { toast(TimeMachine.STOPPED); HomeKept.timeMachineRead(c, zone); return@launch }
            toast(TimeMachine.starting(t.title))
            // it finds the music after answering: asked again, a way that found nothing has no mode
            delay(4000)
            val now = HomeKept.timeMachineRead(c, zone)
            if (now != null && !now.lit(t.id)) toast(TimeMachine.nothing(t.title))
        }
    }
    Column {
        heading()
        tm.note?.let { Text(it, Modifier.padding(start = 14.dp, end = 14.dp, bottom = 10.dp), color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 13.sp, lineHeight = 18.sp) }
        Carousel(tm.drawn, key = { it.id }) { _, t ->
            DiscTile(Modifier.width((144 * prefs.tile).dp), prefs, if (busy == t.id) 90f else 0f, t.title, t.subtitle, lit = tm.lit(t.id)) { start(t) }
        }
        Spacer(Modifier.height(gap))
    }
}
