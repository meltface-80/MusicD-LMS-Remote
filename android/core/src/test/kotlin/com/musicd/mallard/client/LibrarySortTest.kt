package com.musicd.mallard.client

import org.junit.Assert.assertEquals
import org.junit.Test

/** The Library's sort by several keys (item 273): the web's public/lib-sort.js rules, the same cases as lib/libsort.test.js. */
class LibrarySortTest {
    private val ids = LibraryView.IDS
    private val names = LibraryView.SORTS.associate { it.id to it.label }

    @Test fun aSavedSortMadeCleanAsTheServerReadsIt() {
        val cases = listOf(listOf(null, null, "album", "asc"), listOf("year", "desc", "year", "desc"), listOf("nope", "desc", "album", "desc"),
            listOf("artist,released", "asc,desc", "artist,released", "asc,desc"), listOf("artist,released", "desc", "artist,released", "desc,asc"),
            listOf("artist,artist,year", "desc,asc,desc", "artist,year", "desc,desc"), listOf("album,artist,year,genre,random", "", "album,artist,year,genre", "asc,asc,asc,asc"),
            listOf("random,artist", "asc,desc", "random,artist", "asc,desc"))
        for (c in cases) assertEquals(c[0].toString(), c[2]!! to c[3]!!, LibrarySort.clean(c[0], c[1], ids))
    }

    @Test fun theSortSaidInALine() {
        assertEquals("Release year", LibrarySort.label("year", "desc", names))
        assertEquals("Artist ↑, Release date ↓", LibrarySort.label("artist,released", "asc,desc", names))
        assertEquals("Random, Artist ↓", LibrarySort.label("random,artist", "asc,desc", names))
        assertEquals(true, LibrarySort.many("artist,released"))
        assertEquals(false, LibrarySort.many("artist"))
        assertEquals(true, LibrarySort.has("artist,random", "random"))
        assertEquals(false, LibrarySort.has("album", "random"))
    }

    @Test fun holdingTappingAndTakingOutKeys() {
        assertEquals("released" to "desc", LibrarySort.start("released", "desc"))
        assertEquals("artist,released" to "asc,desc", LibrarySort.tap("artist", "asc", "released", "desc", ids))
        assertEquals("artist,released" to "desc,desc", LibrarySort.tap("artist,released", "asc,desc", "artist", "asc", ids))
        assertEquals("artist,random" to "asc,asc", LibrarySort.tap("artist,random", "asc,asc", "random", "asc", ids))
        assertEquals("album,artist,year,genre" to "asc,asc,desc,asc", LibrarySort.tap("album,artist,year,genre", "asc,asc,desc,asc", "plays", "desc", ids))
        assertEquals("released" to "desc", LibrarySort.drop("artist,released", "asc,desc", "artist", ids))
        assertEquals("released" to "desc", LibrarySort.drop("released", "desc", "released", ids))
    }

    @Test fun theViewCarriesSeveralKeysBothWays() {
        val v = LibraryView.parse("sort=artist%2Creleased&dir=asc%2Cdesc&genre=Rock")
        assertEquals("artist,released", v.sort); assertEquals("asc,desc", v.dir); assertEquals(true, v.many)
        assertEquals("sort=artist%2Creleased&dir=asc%2Cdesc&genre=Rock", v.query())
        assertEquals("artist,released", LibraryView.ofJson(v.json()).sort)
        val r = LibraryView.parse("sort=random%2Cartist&dir=asc%2Casc&seed=7")
        assertEquals("a random key anywhere carries the seed", "sort=random%2Cartist&dir=asc%2Casc&seed=7", r.sortQuery())
        assertEquals("one key, as it always was", "sort=year&dir=desc", LibraryView.parse("sort=year&dir=desc").query())
        assertEquals("an unknown sort: album", "album", LibraryView.parse("sort=nope&dir=desc").sort)
        val held = LibraryView(sort = "artist", dir = "desc").hold("artist")
        assertEquals("held the one sort: its way now", "artist" to "desc", held.sort to held.dir)
        val more = held.tapKey("released")
        assertEquals("artist,released" to "desc,desc", more.sort to more.dir)
        assertEquals("released", more.dropKey("artist").sort)
        assertEquals("a tap outside the sheet's several mode sorts by one", "album", more.choose("album").sort)
    }
}
