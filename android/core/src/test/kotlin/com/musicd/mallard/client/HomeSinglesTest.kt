package com.musicd.mallard.client

import org.junit.Test
import org.junit.Assert.assertEquals

class HomeSinglesTest {
    @Test fun theLibraryRowAsksAsHome() {
        assertEquals("home=1&sort=added&dir=desc", HomeSingles.rowQuery("sort=added&dir=desc"))
        assertEquals("home=1", HomeSingles.rowQuery(""))
    }

    @Test fun aChangeSaysWhatItDid() {
        assertEquals("Singles are shown on Home again", HomeSingles.said(true))
        assertEquals("Singles are left out of Home", HomeSingles.said(false))
    }
}
