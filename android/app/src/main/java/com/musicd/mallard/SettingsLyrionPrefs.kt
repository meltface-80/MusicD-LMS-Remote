package com.musicd.mallard

import android.app.AlertDialog
import android.widget.EditText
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
import com.musicd.mallard.client.LyrionPrefs
import com.musicd.mallard.client.ServerClient
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/*
 * Settings → LMS server → Lyrion's settings (bug-list item 276e): Lyrion's own common settings for the room chosen in
 * Mallard and for Lyrion's library, read and written through Lyrion's prefs by the plugin (/api/lms/prefs), in Lyrion's
 * words — as the web app's lyrion-prefs.js, in core LyrionPrefs' WORDS. The plugin sends the list, so nothing here names a
 * setting. A setting Lyrion clears and rescans its library for is asked about first. Hidden where the plugin says nothing
 * of it (an older one). A change shows what Lyrion read back; an answer
 * older than the last ask is dropped (gen).
 */
@Composable
internal fun LyrionPrefsBlock(client: () -> ServerClient?, info: (String) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val room = remember { NativeShell.zone.ifEmpty { Store.zone(context).orEmpty() } }
    var prefs by remember { mutableStateOf<LyrionPrefs?>(null) }
    var gen by remember { mutableStateOf(0) }
    var rescan by remember { mutableStateOf(setOf<String>()) }   // the keys changed here that Lyrion uses from its next scan
    fun load() {
        val c = client() ?: return
        val me = ++gen
        scope.launch {
            val got = withContext(Dispatchers.IO) { runCatching { LyrionPrefs.parse(c.getJson(LyrionPrefs.path(room), 15_000)) }.getOrNull() }
            if (me == gen) prefs = got
        }
    }
    fun send(item: LyrionPrefs.Item, value: String) {
        val c = client() ?: return
        val me = ++gen
        scope.launch {
            val r = withContext(Dispatchers.IO) {
                runCatching { c.post(LyrionPrefs.PATH, LyrionPrefs.body(item, value, prefs?.playerId), 15_000).let { LyrionPrefs.changed(it) ?: throw IllegalStateException(it.optString("error", "no answer")) } }
            }
            r.fold({ back ->
                if (back.after == "rescan" || item.wipes) rescan = rescan + back.key
                if (me == gen) prefs = prefs?.with(back)
            }, {
                setupToast(context, LyrionPrefs.WORDS.getValue("failed") + ": " + Failure.said(it, "no answer"))
                if (me == gen) load()   // show what Lyrion really has
            })
        }
    }
    // a setting Lyrion clears and rescans its library for is asked about first (core LyrionPrefs.Item.wipes)
    fun change(item: LyrionPrefs.Item, value: String) {
        if (!item.wipes) { send(item, value); return }
        AlertDialog.Builder(context).setMessage(LyrionPrefs.WORDS.getValue("wipe"))
            .setPositiveButton(android.R.string.ok) { _, _ -> send(item, value) }.setNegativeButton(android.R.string.cancel, null).show()
    }
    LaunchedEffect(Unit) { load() }
    val now = prefs ?: return
    SettingsDivider()
    Block {
        SetupRow(LyrionPrefs.WORDS.getValue("label"), Modifier, Modifier.clickable { info(LyrionPrefs.WORDS.getValue("info")) }) {}
        for (section in now.sections) {
            SetupNote(section.title, Modifier)
            for (item in section.items) {
                val tap = Modifier.clickable {
                    if (item.isText) {
                        val box = EditText(context).apply { setText(item.value); isSingleLine = true }
                        AlertDialog.Builder(context).setTitle(item.label).setView(box)
                            .setPositiveButton(android.R.string.ok) { _, _ -> box.text.toString().let { if (it != item.value) change(item, it) } }
                            .setNegativeButton(android.R.string.cancel, null).show()
                    } else pickChoice(context, item.choices, item.value) { change(item, it) }
                }
                SetupRow(item.label, Modifier, if (item.note.isNotEmpty()) Modifier.clickable { info(item.note) } else null) {
                    SelectBox(item.shown, item.choices, null, tap)
                }
                if (item.key in rescan) SetupNote(LyrionPrefs.WORDS.getValue(if (item.wipes) "wiping" else "rescan"), Modifier)
            }
        }
    }
}
