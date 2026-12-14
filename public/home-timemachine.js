// @ts-check
/*
 * home-timemachine.js — Home's Audio Time-Machine row (bug-list item 311; owner, 14 Dec: "I added the separate ATM plugin,
 * but the UI is missing from the home screen of mallard"). Audio Time-Machine is the owner's own Lyrion plugin; the Mallard
 * plugin asks it for the room (GET /api/lms/player/<id>/timemachine, ApiTimeMachine.pm: its ways to play as tiles, the one
 * playing, a note while its date index isn't ready) and a tap starts one there (POST { play }). The tiles wear the Random
 * Album tile's brass disc (app.js buildUnheardTile); the one playing is lit, and a Stop tile follows while one plays. A
 * moment after a tap it is asked again: Audio Time-Machine answers at once and finds the music after, so a way that found
 * nothing in the library is said. The row hides while Lyrion hasn't the plugin (or the server is the old one, with no such
 * route); switched off in Settings → Home Screen it isn't asked. Mallard's Home has the same row (core TimeMachine.kt, the
 * same words: lib/timemachine.test.js). It joins window.__homeExtras, which app.js's showHome calls on each visit.
 */
(() => {
  "use strict";
  /** @type {any} */ const w = window;
  const W = {
    head: "Audio Time-Machine",
    stop: "Stop",
    stopNote: "Adds no more",   // its stop ends its mode: what is queued plays on
    starting: (/** @type {string} */ t) => "Starting " + t + "…",
    nothing: (/** @type {string} */ t) => "Audio Time-Machine found nothing for " + t + " in your library",
    stopped: "Audio Time-Machine adds no more",
  };
  w.__timeMachineWords = W;   // lib/timemachine.test.js
  const zone = () => (typeof w.__selectedZoneId === "function" ? w.__selectedZoneId() : "") || "";
  const toast = (/** @type {string} */ t, /** @type {string=} */ kind) => { if (w.__showToast) w.__showToast(t, kind); };
  const DISC = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><circle cx="12" cy="12" r="10"/><circle cx="12" cy="12" r="3.2"/><circle cx="12" cy="12" r=".9" fill="currentColor"/><path d="M6.5 8.3a6.6 6.6 0 0 1 3.6-2.6M17.5 15.7a6.6 6.6 0 0 1-3.6 2.6"/></svg>';
  /** The tile a status's `active` lights: a station is any station's. @param {string} id @param {any} active */
  const lit = (id, active) => !!active && (active === id || (active === "station" && /_\d0s$/.test(id)));

  /** @param {string} id */
  const url = (id) => "/api/lms/player/" + encodeURIComponent(id) + "/timemachine";
  /** @param {string} id @returns {Promise<any>} */
  async function ask(id) {
    const r = await fetch(url(id), { cache: "no-store" });
    return r.ok ? r.json() : null;
  }

  /** @param {{ id: string, title: string, subtitle: string }} t @param {boolean} on @param {() => void} fn */
  function tile(t, on, fn) {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "album home-unheard-tile home-tm-tile" + (on ? " is-on" : "");
    btn.dataset.tm = t.id;
    btn.setAttribute("aria-pressed", on ? "true" : "false");
    const art = btn.appendChild(document.createElement("div"));
    art.className = "album-art-wrap unheard-art";
    const glyph = art.appendChild(document.createElement("span"));
    glyph.className = "unheard-glyph"; glyph.setAttribute("aria-hidden", "true"); glyph.innerHTML = DISC;
    const meta = btn.appendChild(document.createElement("div"));
    meta.className = "album-meta";
    const a = meta.appendChild(document.createElement("div")); a.className = "album-title"; a.textContent = t.title;
    const b = meta.appendChild(document.createElement("div")); b.className = "album-artist"; b.textContent = t.subtitle;
    btn.addEventListener("click", fn);
    return btn;
  }

  /** @param {HTMLElement} el @param {Element} sec @param {string} id @param {any} j */
  function draw(el, sec, id, j) {
    const tiles = (j && j.have && Array.isArray(j.tiles) && j.tiles) || [];
    if (!tiles.length) { sec.classList.add("hidden"); el.innerHTML = ""; if (w.__forgetShown) w.__forgetShown(el); return; }
    sec.classList.remove("hidden");
    const all = j.active ? tiles.concat([{ id: "stop", title: W.stop, subtitle: W.stopNote }]) : tiles;
    const note = document.getElementById("home-timemachine-note");
    if (note) { note.textContent = j.note || ""; note.hidden = !j.note; }
    if (w.__showsAlready && w.__showsAlready(el, all.map((/** @type {any} */ t) => [t.id, t.title, t.subtitle, lit(t.id, j.active)]))) return;
    el.innerHTML = "";
    for (const t of all) el.appendChild(tile(t, lit(t.id, j.active), () => start(t, /** @type {HTMLElement} */ (el.querySelector('[data-tm="' + t.id + '"]')))));
  }

  let seq = 0, wanted = false, waits = 0;
  async function load() {
    const el = document.getElementById("home-timemachine");
    const sec = el && el.closest(".home-section");
    const id = zone();
    if (!el || !sec) return;
    // Home is drawn before the rooms are read at a cold start: asked again once there is one
    if (!id) { if (waits++ < 10) setTimeout(load, 1500); return; }
    waits = 0;
    const mine = ++seq;
    const j = await ask(id).catch(() => undefined);
    if (mine !== seq || j === undefined) return;   // the server away: what's painted stays
    draw(el, sec, id, j);
  }

  /** @param {{ id: string, title: string }} t @param {HTMLElement|null} btn */
  async function start(t, btn) {
    const id = zone();
    if (!id) { toast("Select a zone first", "error"); return; }
    if (btn) btn.classList.add("spinning");
    try {
      const r = await fetch(url(id), { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ play: t.id }) });
      const j = await r.json().catch(() => ({}));
      if (!r.ok) throw new Error(j.error || ("HTTP " + r.status));
      if (t.id === "stop") { toast(W.stopped); load(); return; }
      toast(W.starting(t.title));
      // it finds the music after answering: asked again, a way that found nothing has no mode
      setTimeout(async () => {
        const now = await ask(id).catch(() => null);
        if (now && !lit(t.id, now.active)) toast(W.nothing(t.title), "error");
        load();
      }, 4000);
    } catch (e) { toast(/** @type {Error} */ (e).message, "error"); }
    finally { if (btn) btn.classList.remove("spinning"); }
  }

  const zoneSel = document.getElementById("zone-select");
  if (zoneSel) zoneSel.addEventListener("change", () => { if (wanted) load(); });   // another room: its own state
  const before = w.__homeExtras;
  /** @param {(id: string) => boolean} rowOn Home's own switch for a row */
  w.__homeExtras = (rowOn) => { if (before) before(rowOn); wanted = rowOn("timemachine"); if (wanted) load(); };
})();
