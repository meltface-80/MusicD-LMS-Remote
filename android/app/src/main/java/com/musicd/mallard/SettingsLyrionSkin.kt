package com.musicd.mallard

import androidx.compose.foundation.clickable
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import com.musicd.mallard.client.Failure
import com.musicd.mallard.client.LyrionSkin
import com.musicd.mallard.client.ServerClient
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/*
 * Settings → LMS server → Mallard as Lyrion's web page (owner, bug-list item 276): the plugin's /api/lms/skin, as the
 * web app's lyrion-skin.js, in core LyrionSkin's words. Hidden where the plugin says nothing of it (an older one).
 */
@Composable
internal fun LyrionSkinBlock(client: () -> ServerClient?, info: (String) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var s by remember { mutableStateOf<LyrionSkin?>(null) }
    var gen by remember { mutableStateOf(0) }   // an answer older than the last tap is dropped
    LaunchedEffect(Unit) {
        val c = client() ?: return@LaunchedEffect
        val me = ++gen
        val got = withContext(Dispatchers.IO) { runCatching { LyrionSkin.parse(c.getJson(LyrionSkin.INFO_PATH, 15_000)) }.getOrNull() }
        if (me == gen) s = got
    }
    val now = s ?: return
    SettingsDivider()
    Block {
        SetupRow(LyrionSkin.WORDS.getValue("label"), Modifier, Modifier.clickable { info(LyrionSkin.WORDS.getValue("info")) }) {
            Toggle(now.mallard, Modifier.clickable(enabled = now.usable) {
                val c = client() ?: return@clickable
                val me = ++gen
                scope.launch {
                    val r = withContext(Dispatchers.IO) { runCatching { LyrionSkin.parse(c.post(LyrionSkin.SET_PATH, LyrionSkin.body(!now.mallard), 15_000)) } }
                    if (me != gen) return@launch
                    r.fold({ it?.let { v -> s = v } }, { setupToast(context, Failure.said(it, "Couldn't change Lyrion's web page")) })
                }
            })
        }
        SetupNote(now.note, Modifier)
    }
}
