// @ts-check
/*
 * library-starting.js — "Lyrion is starting" (owner, bug-list item 243): with no library kept on disk yet (Mallard's
 * very first start in Lyrion, or a new cache folder), the plugin reads the whole library from Lyrion before any screen
 * can answer, and the screens wait. While /api/status says `ready: false, building: true`, the page says so at the top and looks again
 * every 3 s; the notice goes once the library is read. Mallard's Home says the same words (core LibraryStarting.kt;
 * lib/librarystarting.test.js holds them equal).
 */
(() => {
  "use strict";
  const WORDS = "Lyrion has just started Mallard: it is reading your library for the first time. Screens fill in as soon as it has.";
  window.__libraryStartingWords = WORDS;
  /** @type {HTMLElement|null} */ let note = null;
  const show = (/** @type {boolean} */ on) => {
    if (on && !note) {
      note = document.createElement("div");
      note.id = "library-starting";
      note.setAttribute("role", "status");
      note.textContent = WORDS;
      const bar = document.querySelector(".topbar");   // under the top bar, whatever its height (--topbar-h lives on .app)
      if (bar) note.style.top = Math.round(bar.getBoundingClientRect().bottom + 8) + "px";
      document.body.appendChild(note);
    } else if (!on && note) { note.remove(); note = null; }
  };
  const look = () => fetch("/api/status", { cache: "no-store" })
    .then((r) => (r.ok ? r.json() : null))
    .then((s) => {
      const waiting = !!s && s.app === "mallard" && s.ready === false && s.building === true;
      show(waiting);
      if (waiting) setTimeout(look, 3000);
    })
    .catch(() => { if (note) setTimeout(look, 3000); });
  look();
})();
