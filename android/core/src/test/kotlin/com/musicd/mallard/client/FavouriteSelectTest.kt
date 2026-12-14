package com.musicd.mallard.client

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** A selection offers Remove from Favourites only when EVERY album picked is one (item 7; the page's allFav). */
class FavouriteSelectTest {
    private val keys = setOf(FavouriteKey.of("OK Computer", "Radiohead")!!, FavouriteKey.of("Björk Live", "Björk")!!)

    @Test fun everyPickedIsAFavourite() {
        assertTrue("both favourites", FavouriteKey.allIn(listOf("OK Computer" to "Radiohead", "Bjork Live" to "Bjork"), keys))
    }

    @Test fun oneThatIsNotMakesItAdd() {
        assertFalse("one is not", FavouriteKey.allIn(listOf("OK Computer" to "Radiohead", "Kid A" to "Radiohead"), keys))
    }

    @Test fun noneOrNoTitleIsNever() {
        assertFalse("nothing picked", FavouriteKey.allIn(emptyList(), keys))
        assertFalse("no title", FavouriteKey.allIn(listOf("" to "Radiohead"), keys + "|radiohead"))
    }
}
