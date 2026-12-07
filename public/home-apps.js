// @ts-check
/*
 * home-apps.js — A PLUGIN'S PAGE ON HOME (owner, 6 Dec, bug-list item 270: "a tap and hold on one of these Qobuz tabs
 * shows an option to add to the home screen as a carousel and automatically gets added to the Home Screen settings … the
 * title will be tappable and open to an album grid, same style as other album grids. Same options available with long
 * press and the overflow menu options. The title of the carousel will be the same as the Qobuz tab selected").
 * Mallard's is the same (core HomeApps.kt, HomeScreen's app rows, HomeAppWall.kt); lib/homeapps.test.js holds the words.
 *  - In Apps, a long press on one of an app's TOP-PAGE tabs (apps-browser.js asks __homeAddPop) offers Add to Home, in the
 *    zone picker's popover above the row (item 272):
 *    POST /api/home/apps/add puts the row ("app:<tag>:<key>") at the top of Home's layout, switched on.
 *  - Home's layout answers (GET/POST /api/settings/home-rows) name the pages added ("apps"): each gets its section here,
 *    before app.js lays Home out (this file reads those answers as they arrive: fetch is wrapped), and its title in
 *    Settings → Home Screen (__homeRowTitles), moved and switched as the rest; switched off, the server forgets it.
 *  - Its albums are a carousel (GET /api/home/app), its title a wall of them in the album grid: a tile opens the album
 *    (the library's page, a plugin album's own, a release's first match), a long press starts choosing, the chosen ones'
 *    Options and the page's ⋯ (page-menu.js __appWallPage) play, play next or queue them through their own rows' tokens
 *    (POST /api/apps/act-all). A plugin's albums aren't the library's: no Tags, no Favourites, no Merge here.
 */
(() => {
  "use strict";
  /** @type {any} */ const w = typeof window === "undefined" ? {} : window;

  /** The tokens that do [act] to [rows], in the order the server runs them (core HomeApps.tokens): "play_now" the first
   *  album that plays and the rest added after it; "play_next" each inserted, the last first, so they play in order; else
   *  each added. @param {any[]} rows @param {string} act @returns {string[]} */
  function tokens(rows, act) {
    if (act === "play_now") {
      const i = rows.findIndex((r) => r && r.play);
      return i < 0 ? [] : [rows[i].play].concat(rows.slice(i + 1).map((r) => r && r.add).filter(Boolean));
    }
    if (act === "play_next") return rows.map((r) => r && r.insert).filter(Boolean).reverse();
    return rows.map((r) => r && r.add).filter(Boolean);
  }
  /** What came of a batch (core HomeApps.said). @param {string} act @param {number} n @param {number} failed @param {string|null} room */
  function said(act, n, failed, room) {
    const verb = act === "play_now" ? "Playing" : act === "play_next" ? "Playing next:" : "Queued";
    return verb + " " + n + " album" + (n === 1 ? "" : "s") + (failed > 0 ? " (" + failed + " no longer there)" : "") + " → " + (room || "the room");
  }
  /** What Add to Home says (core HomeApps.added). @param {string} title @param {boolean} was */
  const added = (title, was) => (was ? "“" + title + "” is on Home already" : "“" + title + "” added to Home");
  /** Whether a long press on [r], on page [top] of the app list's tag [tag], offers Add to Home (core HomeApps.canAdd).
   *  @param {any} r @param {any} top @param {string|null|undefined} tag */
  const canAdd = (r, top, tag) => !!(tag && top && !top.term && r && r.kind === "node" && r.go && String(r.title || "").trim());
  /** The pages added, from a layout answer (core HomeApps.parse). @param {any} j @returns {{id: string, tag: string, title: string}[]|null} */
  function appsOf(j) {
    if (!j || !Array.isArray(j.apps)) return null;
    return j.apps.filter((a) => a && /^app:/.test(String(a.id || "")) && String(a.title || "")).map((a) => ({ id: String(a.id), tag: String(a.tag || ""), title: String(a.title) }));
  }
  /** The wall's ⋯ (core HomeApps.page). @param {number} n */
  const pageOf = (n) => (n > 0 ? { count: n, app: true, rows: ["play", "queue", "select"] } : null);
  w.__homeApps = { tokens, said, added, canAdd, appsOf, pageOf };
  if (typeof document === "undefined" || !document.body) return;

  const sections = document.getElementById("home-sections");
  const grid = document.getElementById("album-grid");
  if (!sections || !grid) return;
  const zoneEl = /** @type {HTMLSelectElement|null} */ (document.getElementById("zone-select"));
  const zone = () => (zoneEl && zoneEl.value) || "";
  const room = () => { const o = zoneEl && zoneEl.selectedOptions && zoneEl.selectedOptions[0]; return o ? (o.textContent || "").trim() || null : null; };
  const toast = (/** @type {string} */ m, /** @type {string} */ k = "") => { if (w.__showToast) w.__showToast(m, k || undefined); };
  /** @param {string} tag @param {string} [cls] @param {string} [text] */
  const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };

  /** @type {{id: string, tag: string, title: string}[]} */ let apps = [];
  /** The rows whose plugin Lyrion doesn't have (item 274: the answers' `absent`): left out of Settings → Home Screen. */
  let absent = /** @type {string[]} */ ([]);
  /** The apps' top pages by token (every /api/apps answer names them): where Add to Home is offered. @type {Map<string, string>} */
  const roots = new Map();
  /** Each page's rows as last read (their tokens are that answer's), when, and its section. */
  /** @type {Record<string, any[]>} */ const rowsOf = {};
  /** @type {Record<string, number>} */ const at = {};
  const sectionOf = (/** @type {string} */ id) => /** @type {HTMLElement|null} */ (sections.querySelector('[data-row="' + id.replace(/"/g, "") + '"]'));

  /** The pages added, as the server named them: a section each (new ones made, gone ones taken away), and their titles. */
  function learn(/** @type {any} */ j) {
    if (j && Array.isArray(j.absent)) absent = j.absent.map(String);
    const got = appsOf(j);
    if (!got) return;
    apps = got;
    for (const s of [...sections.querySelectorAll(".home-section-app")]) if (!apps.some((a) => a.id === /** @type {HTMLElement} */ (s).dataset.row)) s.remove();
    for (const a of apps) {
      let s = sectionOf(a.id);
      if (!s) {
        s = el("div", "home-section home-section-app");
        s.dataset.row = a.id;
        const h = el("h2", "home-section-title home-section-link");
        h.setAttribute("role", "button"); h.tabIndex = 0;
        const all = () => showWall(a.id);
        h.addEventListener("click", all);
        h.addEventListener("keydown", (e) => { if (e.key === "Enter") all(); });
        s.append(h, el("div", "home-carousel"));
        sections.appendChild(s);   // app.js's applyHomeLayout puts it in its place
      }
      const h = s.querySelector("h2");
      if (h) h.textContent = a.title;
    }
  }
  const titles = w.__homeRowTitles;
  w.__homeRowTitles = () => { const t = titles ? titles() : {}; for (const a of apps) t[a.id] = a.title; for (const id of absent) delete t[id]; return t; };   // a row untitled isn't listed (its place and state kept)

  // Home's layout answers name the pages added; read before app.js lays Home out from them. The apps list names the tops.
  const fetched = w.fetch.bind(w);
  w.fetch = async (/** @type {any} */ input, /** @type {any} */ init) => {
    const res = await fetched(input, init);
    const url = String(typeof input === "string" ? input : (input && input.url) || "");
    const path = url.replace(/^https?:\/\/[^/]+/, "").split("?")[0];
    if (res.ok && (/\/api\/settings\/home-rows$/.test(path) || /\/api\/home\/apps\/add$/.test(path) || /\/api\/apps$/.test(path))) {
      try {
        const j = await res.clone().json();
        if (/\/api\/apps$/.test(path)) { for (const a of (j && j.apps) || []) if (a && a.go && a.tag) roots.set(String(a.go), String(a.tag)); }
        else learn(j);
      } catch (e) { /* not JSON: nothing to learn */ }
    }
    return res;
  };

  /** A tile tapped: the library's album page, a release's first match, a plugin album's own page, else the plugin's page. @param {any} r */
  function open(r) {
    if (r.album && Number.isInteger(r.album.offset)) return w.__openAlbum(r.album, { source: "home", filter: null });
    if (!r.go || !w.__openAppPage) return;
    if (r.release && w.__openRelease) return w.__openRelease(r, (/** @type {any} */ m) => (m.album && Number.isInteger(m.album.offset) ? w.__openAlbum(m.album, { source: "home", filter: null })
      : w.__openAppAlbum(m)), () => w.__openAppPage(r.title, r.go));
    if (r.album_page && w.__openAppAlbum) return w.__openAppAlbum(r);
    w.__openAppPage(r.title, r.go);
  }
  /** A row's tile, as the Library's (an album only in a service wears its mark). @param {any} r @param {() => void} onTap */
  const tile = (r, onTap) => w.__buildAlbumTile({ title: r.title, subtitle: r.subtitle || "", image_key: r.image_key || null,
    source: r.album || !w.__rowSource ? null : w.__rowSource(r) }, onTap);

  /** Page [id]'s albums: [count] of them, for the room. @param {string} id @param {number} count */
  async function read(id, count) {
    const res = await fetch("/api/home/app?id=" + encodeURIComponent(id) + "&zone=" + encodeURIComponent(zone()) + "&count=" + count, { cache: "no-store" });
    const j = await res.json().catch(() => ({}));
    if (!res.ok) throw new Error(j.error || "HTTP " + res.status);
    return { installed: j.installed !== false, rows: ((j && j.rows) || []).filter((/** @type {any} */ r) => r && !r.line) };
  }

  /** Page [id]'s carousel: read again past ten minutes (well inside its tokens' thirty), else kept (item 56). @param {string} id */
  async function load(id) {
    const s = sectionOf(id), box = s && s.querySelector(".home-carousel");
    if (!s || !box) return;
    if (at[id] && Date.now() - at[id] < 10 * 60 * 1000 && box.childElementCount) return;
    let got;
    try { got = await read(id, 40); } catch (e) { return; }   // a passing failure: what's painted stays
    at[id] = Date.now();
    rowsOf[id] = got.rows;
    if (!got.rows.length) { box.innerHTML = ""; box.appendChild(el("p", "home-empty", got.installed ? "Nothing here right now." : "That app isn’t in Lyrion any more.")); return; }
    if (w.__showsAlready && w.__showsAlready(box, got.rows.map((r) => [r.title, r.subtitle, r.image_key, r.album && r.album.offset]))) return;   // the same: kept
    box.innerHTML = "";
    got.rows.forEach((r, i) => box.appendChild(tile(r, () => open(rowsOf[id][i] || r))));
  }
  const before = w.__homeExtras;
  /** @param {(id: string) => boolean} rowOn Home's own switch for a row */
  w.__homeExtras = (rowOn) => { if (before) before(rowOn); for (const a of apps) if (rowOn(a.id)) load(a.id); };

  // ---- Add to Home, from Apps (apps-browser.js line(): a long press on an app's tab) ------------------------------
  // The zone picker's popover (item 272, Mallard's HomeAddPop.kt): the tab's name, one boxed button; ABOVE the row held.
  const HOME_SVG = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3.5 10.5L12 3.5l8.5 7M5.5 9v11H10v-6h4v6h4.5V9"/></svg>';
  /** @returns {HTMLElement} */
  function addPop() {
    let p = document.getElementById("home-add-pop");
    if (p) return p;
    p = el("div", "np-popover queue-again-pop hidden"); p.id = "home-add-pop"; p.setAttribute("role", "dialog");
    document.body.appendChild(p);
    const q = p;
    document.addEventListener("pointerdown", (e) => { if (!q.classList.contains("hidden") && !q.contains(/** @type {Node} */ (e.target))) q.classList.add("hidden"); }, true);
    document.addEventListener("keydown", (e) => { if (e.key === "Escape") q.classList.add("hidden"); });
    return p;
  }
  /** Whether the row [r] on the page [top] ({ token, term, menu }) can go on Home. @param {any} r @param {any} top */
  w.__homeCanAdd = (r, top) => canAdd(r, top, top && roots.get(String(top.token)));
  /** Offer Add to Home for [r] by its row [at]; false when it can't go on Home. @param {HTMLElement} at @param {any} r @param {any} top */
  w.__homeAddPop = (at, r, top) => {
    const tag = top && roots.get(String(top.token));
    if (!canAdd(r, top, tag)) return false;
    const index = Math.max(0, ((top.menu && top.menu.rows) || []).indexOf(r)), title = String(r.title).trim();
    const p = addPop();
    p.textContent = ""; p.setAttribute("aria-label", title);
    const row = el("div", "zone-all-row"), b = el("button", "zone-all-btn");
    b.type = "button"; b.dataset.option = "home-add"; b.innerHTML = HOME_SVG; b.appendChild(el("span", "", "Add to Home"));
    b.addEventListener("click", async () => {
      p.classList.add("hidden");
      try {
        const res = await fetch("/api/home/apps/add", { method: "POST", headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ tag, title, image_path: r.image_path || "", index }) });
        const j = await res.json().catch(() => ({}));
        if (!res.ok) throw new Error(j.error || "HTTP " + res.status);
        if (w.__applyHomeLayout && Array.isArray(j.rows)) w.__applyHomeLayout(j.rows);
        toast(added(title, j.added === false));
      } catch (e) { toast(e instanceof Error ? e.message : String(e), "error"); }
    });
    row.appendChild(b); p.append(el("div", "np-popover-title", title), row);
    p.classList.remove("hidden");
    const rr = at.getBoundingClientRect(), pw = p.offsetWidth, ph = p.offsetHeight;
    p.style.left = Math.round(Math.max(8, Math.min(window.innerWidth - pw - 8, rr.right - pw - 6))) + "px";
    p.style.top = Math.round(rr.top - ph - 6 >= 8 ? rr.top - ph - 6 : rr.bottom + 6) + "px";
    return true;
  };

  // ---- the wall: the page's albums in the album grid ---------------------------------------------------------------
  /** @type {string|null} */ let wallId = null;
  /** @type {any[]} */ let wallRows = [];
  let seq = 0;
  const active = () => !!wallId && !!grid.querySelector(".app-wall-mark") && !grid.classList.contains("hidden");
  /** @param {string} id */
  async function showWall(id) {
    const a = apps.find((x) => x.id === id);
    if (!a || !w.__enterFullWall) return;
    endSelect();
    w.__enterFullWall(a.title);
    wallId = id;
    const mine = ++seq;
    grid.appendChild(el("div", "app-wall-mark hidden"));
    wallRows = rowsOf[id] || [];
    draw();   // what the carousel showed, at once; the whole page read behind it
    try {
      const got = await read(id, 200);
      if (mine !== seq || !active()) return;
      wallRows = got.rows;
      if (!got.rows.length) toast(got.installed ? "Nothing here right now." : "That app isn’t in Lyrion any more.");
      draw();
    } catch (e) { if (mine === seq && !wallRows.length) toast("Couldn’t load: " + (e instanceof Error ? e.message : String(e)), "error"); }
  }
  function draw() {
    grid.querySelectorAll(".album").forEach((t) => t.remove());
    wallRows.forEach((r, i) => {
      const t = tile(r, () => (selecting ? toggle(i) : open(wallRows[i] || r)));
      t.dataset.appIndex = String(i);
      /** @type {any} */ (t).__longPress = () => { if (!selecting) startSelect(); toggle(i); };
      grid.appendChild(t);
    });
  }

  // ---- choosing albums: the top bar's own row while choosing, as the album walls' -----------------------------------
  let selecting = false;
  /** @type {Set<number>} */ const chosen = new Set();
  /** @type {HTMLElement|null} */ let selRow = null;
  /** @type {HTMLElement|null} */ let selInfo = null;
  const count = (/** @type {number} */ n) => (n === 1 ? "1 album" : n.toLocaleString("en-GB") + " albums");
  /** Each choice's menu row. @param {HTMLElement} menu @param {string} label @param {boolean} off @param {() => void} fn */
  function menuRow(menu, label, off, fn) {
    const b = /** @type {HTMLButtonElement} */ (el("button", "lib-sort-row"));
    b.type = "button"; b.disabled = off; b.setAttribute("role", "menuitem");
    b.appendChild(el("div", "lib-sort-label", label));
    b.addEventListener("click", () => { if (w.__closeOptionsMenu) w.__closeOptionsMenu(); fn(); });
    menu.appendChild(b);
  }
  function selectRow() {
    if (selRow) return selRow;
    const near = document.getElementById("album-select-row");
    selRow = el("div", "album-select-row app-select-row hidden");
    selRow.id = "app-select-row";
    const cancel = /** @type {HTMLButtonElement} */ (el("button", "icon-btn"));
    cancel.type = "button"; cancel.setAttribute("aria-label", "Cancel selection");
    cancel.innerHTML = '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M18 6 6 18M6 6l12 12"/></svg>';
    cancel.addEventListener("click", endSelect);
    selInfo = el("span", "album-select-info");
    selInfo.setAttribute("aria-live", "polite");
    const opts = /** @type {HTMLButtonElement} */ (el("button", "album-options-btn"));
    opts.type = "button"; opts.id = "app-options-btn"; opts.setAttribute("aria-haspopup", "menu");
    opts.innerHTML = '<span>Options</span><svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><polyline points="6 9 12 15 18 9"/></svg>';
    opts.addEventListener("click", () => {
      if (!w.__openOptionsMenu) return;
      w.__openOptionsMenu(opts, (/** @type {HTMLElement} */ menu) => {
        menu.textContent = "";
        const picks = () => [...chosen].sort((x, y) => x - y).map((i) => wallRows[i]).filter(Boolean);
        menuRow(menu, "Play now", !chosen.size, () => act("play_now", picks()));
        menuRow(menu, "Play next", !chosen.size, () => act("play_next", picks()));
        menuRow(menu, "Add to queue", !chosen.size, () => act("queue", picks()));
        menuRow(menu, "Select all shown", false, () => { wallRows.forEach((_, i) => chosen.add(i)); paint(); });
        menuRow(menu, "Clear selection", false, endSelect);
      }, "Album actions");
    });
    selRow.append(cancel, selInfo, opts);
    if (near && near.parentNode) near.parentNode.insertBefore(selRow, near.nextSibling);
    return selRow;
  }
  function paint() {
    grid.querySelectorAll(".album[data-app-index]").forEach((t) => t.classList.toggle("is-selected", chosen.has(Number(/** @type {HTMLElement} */ (t).dataset.appIndex))));
    if (selInfo) selInfo.textContent = chosen.size ? count(chosen.size) + " selected" : "Tap albums to select";
    const o = /** @type {HTMLButtonElement|null} */ (document.getElementById("app-options-btn"));
    if (o) o.disabled = !chosen.size;
  }
  function startSelect() {
    if (!active()) return;
    selecting = true;
    const top = document.querySelector(".topbar-row");
    if (top) top.classList.add("hidden");
    selectRow().classList.remove("hidden");
    paint();
  }
  function endSelect() {
    if (!selecting) return;
    selecting = false; chosen.clear();
    if (w.__closeOptionsMenu) w.__closeOptionsMenu();
    if (selRow) selRow.classList.add("hidden");
    const top = document.querySelector(".topbar-row");
    if (top) top.classList.remove("hidden");
    paint();
  }
  /** @param {number} i */
  function toggle(i) { if (chosen.has(i)) chosen.delete(i); else chosen.add(i); paint(); }

  /** [what] done to [rows] in the room, each through its own row's token: said, then the choosing ended.
   *  @param {string} what @param {any[]} rows */
  async function act(what, rows) {
    const z = zone();
    if (!z) return toast("Pick a zone first", "error");
    const t = tokens(rows, what);
    try {
      if (!t.length) throw new Error("Those albums can’t be played from here");
      const res = await fetch("/api/apps/act-all", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ tokens: t, zone_or_output_id: z }) });
      const j = await res.json().catch(() => ({}));
      if (res.status === 410 && wallId) { toast("That page has expired — try again", "error"); showWall(wallId); return; }
      if (!res.ok) throw new Error(j.error || "HTTP " + res.status);
      toast(said(what, j.done || 0, (j.failed || 0) + (rows.length - t.length), room()));
    } catch (e) { toast(e instanceof Error ? e.message : String(e), "error"); }
    endSelect();
  }

  // the top bar's ⋯ on this wall (page-menu.js): Play all, Add all to queue, Select albums
  w.__appWallPage = () => (active() && !selecting ? pageOf(wallRows.length) : null);
  w.__appWallAct = (/** @type {string} */ id) => {
    if (id === "select") return startSelect();
    if (id === "play") return act("play_now", wallRows);
    if (id === "queue") return act("queue", wallRows);
  };
  // app.js read Home's layout before this file could hear it: read again, now heard, and the pages shown filled
  if (w.__loadHomeLayout) Promise.resolve(w.__loadHomeLayout()).then(() => { for (const a of apps) { const s = sectionOf(a.id); if (s && !s.classList.contains("hidden")) load(a.id); } }, () => {});
  // another screen taking the grid ends the wall and its choosing
  new MutationObserver(() => { if (!grid.querySelector(".app-wall-mark")) { wallId = null; endSelect(); } }).observe(grid, { childList: true });
})();
