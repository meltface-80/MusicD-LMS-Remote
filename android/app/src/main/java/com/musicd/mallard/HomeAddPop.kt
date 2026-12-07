package com.musicd.mallard

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.window.PopupProperties
import com.musicd.mallard.client.HomeApps
import com.musicd.mallard.client.Palette

/*
 * Add to Home, offered by an app's tab held in Apps (items 270 and 272, owner: "it needs to show above. Change the style of
 * the add to home to the visual style of the zone selector popup"): the zone picker's popover — 252 wide on its darker
 * ground, the brass edge, corners of 14 — the tab's name as its title, then one boxed button. ABOVE the row held, at its
 * end; under it only where there is no room above. The web's home-apps.js draws the same (#home-add-pop).
 */

/** Above [anchor] (the row held), [gap] off it, its right edge [gap] in from the row's; under it when it can't fit above. */
private class AboveRow(private val gap: Int) : PopupPositionProvider {
    override fun calculatePosition(anchorBounds: IntRect, windowSize: IntSize, layoutDirection: LayoutDirection, popupContentSize: IntSize): IntOffset {
        val x = (anchorBounds.right - popupContentSize.width - gap).coerceAtMost(windowSize.width - popupContentSize.width - gap).coerceAtLeast(gap)
        val above = anchorBounds.top - popupContentSize.height - gap
        return IntOffset(x, if (above >= gap) above else anchorBounds.bottom + gap)
    }
}

/** The popover for the tab [title], while [open]; [onAdd] when Add to Home is tapped. Placed in the row it belongs to. */
@Composable
internal fun HomeAddPop(title: String, open: Boolean, onDismiss: () -> Unit, onAdd: () -> Unit) {
    if (!open) return
    val gap = with(LocalDensity.current) { 6.dp.roundToPx() }
    val at = remember(gap) { AboveRow(gap) }
    Popup(popupPositionProvider = at, onDismissRequest = onDismiss, properties = PopupProperties(focusable = true)) {
        val shape = RoundedCornerShape(14.dp)
        Column(Modifier.width(252.dp).shadow(16.dp, shape).clip(shape).background(paletteColor(Palette.PICKER_BG))
                .border(1.dp, paletteColor(Palette.GLASS_EDGE), shape).padding(start = 10.dp, top = 10.dp, end = 10.dp, bottom = 14.dp)) {
            PopTitle(title)
            PopButtons { PopButton(R.drawable.tn_home, HomeApps.ADD, Modifier) { onAdd() } }
        }
    }
}
