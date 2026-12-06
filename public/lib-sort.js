/*
 * lib-sort.js — the Library's SORT, by one key or by several (owner, 6 Dec, bug-list item 273: "A user has asked how they
 * can sortby artist and release date … a long press on a sort by field enters multi select mode … for 2 or more
 * including random. Then a user could bookmark that sortby").
 * The wire carries several keys as lists, in order: sort "artist,released", dir "asc,desc" (lib/sortkeys.js, the
 * plugin's SortKeys.pm); one key is exactly what it always was. The rules below are Mallard's core LibrarySort (one
 * table: lib/libsort.test.js = LibrarySortTest).
 * THE SHEET: a tap on a row sorts by it alone (a second tap reverses it, Random reshuffles). HOLDING a row starts sorting
 * by several, that row first; then a tap on another row adds it (numbered, four at most), a tap on a chosen one reverses
 * it (Random reshuffles), holding a chosen one takes it out. Every change applies at once. Loaded BEFORE app.js, which
 * reads `window.LibSort` as it starts (its saved view) and opens the sheet through `window.__openLibSortSheet`.
 * A file of its own: app.js only shrinks.
 */
(function (root) {
  "use strict";
  const MAX = 4;
  const UP = "↑", DOWN = "↓";
  /** @param {any} x @returns {string[]} */
  const parts = (x) => (Array.isArray(x) ? x : [x]).flatMap((v) => String(v == null ? "" : v).split(",")).map((s) => s.trim());

  /** The keys [sort]/[dir] name, each once, valid ([ids]) only, four at most; none valid → album, the first direction.
   *  @param {any} sort @param {any} dir @param {string[]} ids @returns {{id: string, desc: boolean}[]} */
  function keys(sort, dir, ids) {
    const s = parts(sort), d = parts(dir), out = /** @type {{id: string, desc: boolean}[]} */ ([]);
    for (let i = 0; i < s.length && out.length < MAX; i++) {
      if (ids.includes(s[i]) && !out.some((k) => k.id === s[i])) out.push({ id: s[i], desc: d[i] === "desc" });
    }
    return out.length ? out : [{ id: "album", desc: d[0] === "desc" }];
  }
  /** The wire's two strings for [ks]. @param {{id: string, desc: boolean}[]} ks */
  const text = (ks) => ({ sort: ks.map((k) => k.id).join(","), dir: ks.map((k) => (k.desc ? "desc" : "asc")).join(",") });
  /** [sort]/[dir] made clean ([ids] the sorts there are). @param {any} sort @param {any} dir @param {string[]} ids */
  const clean = (sort, dir, ids) => text(keys(sort, dir, ids));
  /** Whether [sort] holds [id] (a random key needs a seed). @param {any} sort @param {string} id */
  const has = (sort, id) => parts(sort).includes(id);
  /** Whether [sort] is several keys. @param {any} sort */
  const many = (sort) => parts(sort).filter(Boolean).length > 1;
  /** What the Sort pill says: one key's name, or each key's name and its way (Random none), joined by ", ".
   *  @param {any} sort @param {any} dir @param {Record<string, string>} names */
  function label(sort, dir, names) {
    const ks = keys(sort, dir, Object.keys(names));
    if (ks.length === 1) return names[ks[0].id];
    return ks.map((k) => names[k.id] + (k.id === "random" ? "" : " " + (k.desc ? DOWN : UP))).join(", ");
  }
  /** Held [id]: sorting by several starts, that key alone, its own way ([way] "asc"|"desc"). */
  const start = (/** @type {string} */ id, /** @type {string} */ way) => ({ sort: id, dir: way === "desc" ? "desc" : "asc" });
  /** Tapped [id] while sorting by several: a chosen key reversed (Random: as it was, the caller reshuffles), another added
   *  last its own [way] (four at most). @param {string} sort @param {string} dir @param {string} id @param {string} way @param {string[]} ids */
  function tap(sort, dir, id, way, ids) {
    const ks = keys(sort, dir, ids), at = ks.findIndex((k) => k.id === id);
    if (at >= 0) { if (id !== "random") ks[at] = { id, desc: !ks[at].desc }; }
    else if (ks.length < MAX) ks.push({ id, desc: way === "desc" });
    return text(ks);
  }
  /** Held a chosen [id] while sorting by several: taken out, unless it is the only one. */
  function drop(/** @type {string} */ sort, /** @type {string} */ dir, /** @type {string} */ id, /** @type {string[]} */ ids) {
    const ks = keys(sort, dir, ids);
    return text(ks.length > 1 ? ks.filter((k) => k.id !== id) : ks);
  }
  const rules = { MAX, keys, text, clean, has, many, label, start, tap, drop };
  if (typeof module !== "undefined" && module.exports) { module.exports = rules; return; }
  root.LibSort = rules;

  /** The Sort sheet. [lib] is app.js's: { options, get() → {sort, dir}, set(sort, dir, reshuffle) }. */
  function openSheet(lib) {
    const opts = /** @type {{id: string, label: string, note?: string, dir?: string, asc?: string, desc?: string}[]} */ (lib.options);
    const ids = opts.map((o) => o.id), wayOf = (/** @type {string} */ id) => ((opts.find((o) => o.id === id) || {}).dir === "desc" ? "desc" : "asc");
    let several = many(lib.get().sort);
    const close = root.__openLibSheet("Sort by", (/** @type {HTMLElement} */ body) => {
      const paint = () => {
        const rows0 = [...body.querySelectorAll(".lib-sort-row")], focused = rows0.indexOf(/** @type {any} */ (document.activeElement));
        const now = lib.get(), ks = keys(now.sort, now.dir, ids);
        body.innerHTML = "";
        const hint = document.createElement("p");
        hint.className = "lib-sort-hint";
        hint.textContent = several ? "Sorting by several — tap to add or reverse, hold to take one out" : "Hold a sort to sort by several";
        if (several) body.appendChild(hint);
        for (const opt of opts) {
          const at = ks.findIndex((k) => k.id === opt.id), on = at >= 0 && (several || ks.length === 1), k = ks[at];
          const row = document.createElement("button");
          row.type = "button";
          row.className = "lib-sort-row" + (on ? " is-on" : "");
          const arrow = document.createElement("span");
          arrow.className = "lib-sort-arrow"; arrow.setAttribute("aria-hidden", "true");
          const way = on && opt.id !== "random" ? (k.desc ? DOWN : UP) : "";
          if (several && on) {
            const num = document.createElement("span"); num.className = "lib-sort-num"; num.textContent = String(at + 1);
            arrow.appendChild(num); arrow.appendChild(document.createTextNode(way));
          } else arrow.textContent = way;
          const txt = document.createElement("span"); txt.className = "lib-sort-text";
          const lab = document.createElement("span"); lab.className = "lib-sort-label"; lab.textContent = opt.label;
          txt.appendChild(lab);
          if (opt.note) { const nt = document.createElement("span"); nt.className = "lib-sort-note"; nt.textContent = opt.note; txt.appendChild(nt); }
          if (on && opt.id !== "random") row.setAttribute("aria-label", opt.label + " — " + ((k.desc ? opt.desc : opt.asc) || (k.desc ? "Descending" : "Ascending")) + ", tap to reverse");
          row.appendChild(arrow); row.appendChild(txt);
          row.addEventListener("click", () => {
            const cur = lib.get();
            if (several) {
              const n = tap(cur.sort, cur.dir, opt.id, wayOf(opt.id), ids);
              lib.set(n.sort, n.dir, opt.id === "random");
            } else if (on) {
              // Tapping the current sort reverses it and the sheet STAYS OPEN, so the arrow flips under the finger.
              if (opt.id !== "random") { lib.set(cur.sort, cur.dir === "desc" ? "asc" : "desc", false); }
              else { lib.set(cur.sort, cur.dir, true); close(); }
            } else { lib.set(opt.id, wayOf(opt.id), opt.id === "random"); close(); }
            if (document.body.contains(body)) paint();
          });
          if (root.__addLongPress) root.__addLongPress(row, () => {
            const cur = lib.get();
            if (!several) { several = true; const n = start(opt.id, on ? (k.desc ? "desc" : "asc") : wayOf(opt.id)); lib.set(n.sort, n.dir, opt.id === "random"); }
            else if (on) { const n = drop(cur.sort, cur.dir, opt.id, ids); lib.set(n.sort, n.dir, false); }
            else { const n = tap(cur.sort, cur.dir, opt.id, wayOf(opt.id), ids); lib.set(n.sort, n.dir, opt.id === "random"); }
            paint();
          });
          body.appendChild(row);
        }
        if (!several) body.appendChild(hint);
        if (focused >= 0) { const again = /** @type {HTMLElement|undefined} */ (body.querySelectorAll(".lib-sort-row")[focused]); if (again) again.focus(); }
      };
      paint();
    });
  }
  root.__openLibSortSheet = () => { if (root.__libSort) openSheet(root.__libSort); };
})(typeof window !== "undefined" ? window : globalThis);
