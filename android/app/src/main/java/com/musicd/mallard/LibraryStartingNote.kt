package com.musicd.mallard

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.musicd.mallard.client.LibraryStarting
import com.musicd.mallard.client.ServerClient
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

/**
 * Home's head while Lyrion reads Mallard's first library (item 243; core LibraryStarting): the words, looked at again
 * every few seconds and gone once the library is read. Nothing at all otherwise.
 */
@Composable
internal fun LibraryStartingNote(client: () -> ServerClient?) {
    var on by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        while (true) {
            val c = client()
            val h = if (c == null) null else withContext(Dispatchers.IO) { runCatching { c.health() }.getOrNull() }
            on = LibraryStarting.shows(h)
            if (!on) break
            delay(LibraryStarting.LOOK_MS)
        }
    }
    if (!on) return
    Text(LibraryStarting.WORDS, Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp).clip(RoundedCornerShape(14.dp))
        .background(MaterialTheme.colorScheme.surfaceVariant).padding(horizontal = 16.dp, vertical = 12.dp),
        color = MaterialTheme.colorScheme.onSurface, fontSize = 14.sp, lineHeight = 19.sp, textAlign = TextAlign.Center)
}
