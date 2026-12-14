// @ts-check
/*
 * artist-disc.js — an artist's page lists every album of theirs (owner, bug-list item 32; Mandarin's artist-discography):
 * after the library's, the ones the library hasn't, from each streaming service Lyrion has (lib/discography.js: Qobuz
 * first, then TIDAL…), one edition each, newest first, under "More on Qobuz and TIDAL". Each tile wears its service's
 * mark (source-badge.js) and a ＋ that puts it in that service's library (item 30's /api/streaming/library); a tap opens
 * its album page (app-album.js). Asked once the library's are drawn, so the page never waits on a service; nothing is
 * added once another screen has the grid. Mallard's ArtistTabs serviceShelf does the same.
 * Item 294 (a user: it repeated their albums): the services' singles and EPs (`short`) wait behind a switch in the heading;
 * a long press says "I have this album" (POST /api/artist-discography/owned), and those are kept apart (`marked`) under
 * a line that shows them, where a long press puts one back.
 */
(() => {
  "use strict";
  /** @type {any} */ const w = window;
  const zone = () => { const z = /** @type {HTMLSelectElement|null} */ (document.getElementById("zone-select")); return (z && z.value) || ""; };
  const NAMES = /** @type {Record<string, string>} */ ({ qobuz: "Qobuz", tidal: "TIDAL", deezer: "Deezer", spotty: "Spotify" });
  const toast = (/** @type {string} */ m, /** @type {string} */ [k] = "") => { if (w.__showToast) w.__showToast(m, k || undefined); };

  /** What item 30's route needs to name [r] on its service: TIDAL's by its url, Qobuz's by its names. @param {any} r */
  const refOf = (r) => (r.url ? { url: r.url } : r.service === "qobuz" ? { service: "qobuz", title: r.title, artist: String(r.subtitle || "").replace(/\s*\(\d{4}\)\s*$/, "") } : null);

  /** ＋ on a tile: into its service's library, then ✓. @param {any} r @param {HTMLElement} tile */
  function plus(r, tile) {
    const ref = refOf(r);
    if (!ref) return;
    const b = document.createElement("button");
    b.type = "button"; b.className = "disc-add"; b.textContent = "＋";
    b.setAttribute("aria-label", "Add to your " + (NAMES[r.service] || r.service) + " library");
    b.addEventListener("click", async (e) => {
      e.stopPropagation();
      if (b.classList.contains("is-done")) return;
      b.disabled = true;
      try {
        const res = await fetch("/api/streaming/library", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ ...ref, add: true }) });
        const j = await res.json().catch(() => ({}));
        if (!res.ok || j.in_library === false) throw new Error(j.error || "Couldn’t add that album");
        b.textContent = "✓"; b.classList.add("is-done");
        toast("Added to your " + (NAMES[r.service] || r.service) + " library");
      } catch (err) { toast(/** @type {Error} */ (err).message, ["error"]); }
      finally { b.disabled = false; }
    });
    (tile.querySelector(".album-art-wrap") || tile).appendChild(b);
  }

  const SHORT_KEY = "mallard-disc-short";   // Singles & EPs shown (item 294): off until asked, on this device
  const shortsOn = () => { try { return localStorage.getItem(SHORT_KEY) === "1"; } catch (e) { return false; } };

  /** "I have this album" ([on]) or not, for [r] on [artist]'s page; then the section is drawn again. */
  async function own(/** @type {string} */ artist, /** @type {any} */ r, /** @type {boolean} */ on, /** @type {() => void} */ again) {
    try {
      const res = await fetch("/api/artist-discography/owned", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ artist, title: r.title, on }) });
      const j = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(j.error || "Couldn’t keep that");
      toast(on ? "Marked as in your library" : "Back under " + (NAMES[r.service] || r.service));
      again();
    } catch (err) { toast(/** @type {Error} */ (err).message, ["error"]); }
  }

  /** A long press on [t]: its one choice. */
  function menuOf(/** @type {HTMLElement} */ t, /** @type {string} */ artist, /** @type {any} */ r, /** @type {boolean} */ marked, /** @type {() => void} */ again) {
    if (!w.__openOptionsMenu) return;
    w.__openOptionsMenu(t, (/** @type {HTMLElement} */ menu) => {
      const b = document.createElement("button"); b.type = "button"; b.className = "lib-sort-row"; b.setAttribute("role", "menuitem");
      const l = document.createElement("div"); l.className = "lib-sort-label";
      l.textContent = marked ? "Not in my library" : "I have this album";
      b.appendChild(l);
      b.addEventListener("click", () => { if (w.__closeOptionsMenu) w.__closeOptionsMenu(); own(artist, r, !marked, again); });
      menu.appendChild(b);
    }, r.title);
  }

  /** After the library's albums in [grid]: [artist]'s on the services. @param {string} artist @param {HTMLElement} grid */
  w.__artistDiscography = async (artist, grid) => {
    const here = document.createElement("div"); here.className = "artist-disc-anchor"; grid.appendChild(here);   // still this page while it's in the grid
    try {
      const res = await fetch("/api/artist-discography?" + new URLSearchParams({ artist, zone: zone() }), { cache: "no-store" });
      const j = res.ok ? await res.json() : null;
      const albums = (j && j.albums) || [], marked = (j && j.marked) || [];
      if (!here.isConnected || (!albums.length && !marked.length)) return;
      /** @type {HTMLElement[]} */ const nodes = [];
      const again = () => {   // drawn again where it stands: the server keeps the services' answer, so it is at once
        const at = document.createElement("div"); at.className = "artist-disc-anchor";
        if (nodes[0] && nodes[0].isConnected) nodes[0].before(at); else return;
        nodes.forEach((n) => n.remove()); at.remove(); w.__artistDiscography(artist, grid);
      };
      const frag = document.createDocumentFragment();
      const put = (/** @type {HTMLElement} */ n) => { n.classList.add("artist-disc-node"); nodes.push(n); frag.appendChild(n); return n; };
      const hdr = put(document.createElement("div")); hdr.className += " artist-section-header artist-disc";
      const words = document.createElement("span"); words.textContent = j.heading; hdr.appendChild(words);
      const shorts = albums.filter((r) => r.short).length;
      if (shorts) {   // the services' singles and EPs, a switch (item 294)
        const b = document.createElement("button"); b.type = "button"; b.className = "lib-ctl disc-short-btn";
        b.setAttribute("aria-pressed", String(shortsOn()));
        b.textContent = (shortsOn() ? "Hide" : "Show") + " singles & EPs (" + shorts + ")";
        b.addEventListener("click", () => { try { localStorage.setItem(SHORT_KEY, shortsOn() ? "0" : "1"); } catch (e) { /* this visit */ } again(); });
        hdr.appendChild(b);
      }
      const tile = (/** @type {any} */ r, /** @type {boolean} */ isMarked) => {
        const t = w.__buildAlbumTile({ title: r.title, subtitle: r.year ? String(r.year) : (r.subtitle || ""), year: null, image_key: r.image_key || null, source: r.service },
          () => (w.__openAppAlbum ? w.__openAppAlbum(r) : null));
        t.__longPress = () => menuOf(t, artist, r, isMarked, again);
        if (isMarked) t.classList.add("is-marked"); else plus(r, t);
        return t;
      };
      for (const r of albums) if (!r.short || shortsOn()) put(tile(r, false));
      if (marked.length) {   // told "I have this": apart, to be put back
        const line = put(document.createElement("button")); line.setAttribute("type", "button"); line.className += " disc-marked-line";
        line.textContent = marked.length + (marked.length === 1 ? " album" : " albums") + " you have · Show";
        const kept = marked.map((r) => put(tile(r, true)));
        kept.forEach((t) => t.classList.add("hidden"));
        line.addEventListener("click", () => {
          const show = kept[0].classList.contains("hidden");
          kept.forEach((t) => t.classList.toggle("hidden", !show));
          line.textContent = marked.length + (marked.length === 1 ? " album" : " albums") + " you have · " + (show ? "Hide" : "Show");
        });
      }
      here.replaceWith(frag);
      if (albums.length) { const empty = grid.querySelector(".artist-view-empty"); if (empty) empty.remove(); }   // an artist the library hasn't (item 105)
    } catch (e) { /* the services away: the library's stand alone */ }
  };
})();
