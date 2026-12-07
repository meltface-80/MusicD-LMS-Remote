package com.musicd.mallard.client

/**
 * The Library's sort by one key or by SEVERAL (owner, 6 Dec, bug-list item 273: "sortby artist and release date … a long
 * press on a sort by field enters multi select mode … for 2 or more including random"). The wire carries several keys as
 * lists in order — sort "artist,released", dir "asc,desc" (the server's lib/sortkeys.js, the plugin's SortKeys.pm); one
 * key is what it always was. The web's public/lib-sort.js holds the same rules (lib/libsort.test.js = LibrarySortTest).
 */
object LibrarySort {
    const val MAX = 4

    /** One key of a sort: its id and whether it runs descending. */
    data class Key(val id: String, val desc: Boolean)

    private fun parts(s: String?): List<String> = (s ?: "").split(',').map { it.trim() }

    /** The keys [sort]/[dir] name: each once, valid ([ids]) only, four at most; none valid → album, the first direction. */
    fun keys(sort: String?, dir: String?, ids: List<String>): List<Key> {
        val s = parts(sort); val d = parts(dir); val out = ArrayList<Key>()
        for (i in s.indices) {
            if (out.size >= MAX) break
            if (s[i] in ids && out.none { it.id == s[i] }) out += Key(s[i], d.getOrNull(i) == "desc")
        }
        return out.ifEmpty { listOf(Key("album", d.firstOrNull() == "desc")) }
    }

    /** The wire's two strings for [keys]: sort and dir. */
    fun text(keys: List<Key>): Pair<String, String> = keys.joinToString(",") { it.id } to keys.joinToString(",") { if (it.desc) "desc" else "asc" }

    /** [sort]/[dir] made clean ([ids] the sorts there are). */
    fun clean(sort: String?, dir: String?, ids: List<String>): Pair<String, String> = text(keys(sort, dir, ids))

    /** Whether [sort] holds [id] (a random key needs a seed). */
    fun has(sort: String?, id: String): Boolean = id in parts(sort)

    /** Whether [sort] is several keys. */
    fun many(sort: String?): Boolean = parts(sort).count { it.isNotEmpty() } > 1

    /** One key's name, or each key's name and its way (Random none), joined by ", " ([names] id → name). */
    fun label(sort: String?, dir: String?, names: Map<String, String>): String {
        val ks = keys(sort, dir, names.keys.toList())
        if (ks.size == 1) return names[ks[0].id] ?: ks[0].id
        return ks.joinToString(", ") { (names[it.id] ?: it.id) + if (it.id == "random") "" else if (it.desc) " ↓" else " ↑" }
    }

    /** Held [id]: sorting by several starts, that key alone, its own [way] ("asc"|"desc"). */
    fun start(id: String, way: String): Pair<String, String> = id to (if (way == "desc") "desc" else "asc")

    /** Tapped [id] while sorting by several: a chosen key reversed (Random: as it was, the caller reshuffles), another added last its own [way] (four at most). */
    fun tap(sort: String?, dir: String?, id: String, way: String, ids: List<String>): Pair<String, String> {
        val ks = keys(sort, dir, ids).toMutableList()
        val at = ks.indexOfFirst { it.id == id }
        if (at >= 0) { if (id != "random") ks[at] = Key(id, !ks[at].desc) }
        else if (ks.size < MAX) ks += Key(id, way == "desc")
        return text(ks)
    }

    /** Held a chosen [id] while sorting by several: taken out, unless it is the only one. */
    fun drop(sort: String?, dir: String?, id: String, ids: List<String>): Pair<String, String> {
        val ks = keys(sort, dir, ids)
        return text(if (ks.size > 1) ks.filter { it.id != id } else ks)
    }
}
