/* ------------------------------------------------------------------ */
/*  Random Album: the album chosen, offered (bug-list item 10)          */
/* ------------------------------------------------------------------ */
// Mandarin's play-unheard.js, as Mallard's RandomPickDialog: the tile spins, an album not played for six months is
// CHOSEN (else any, as Mallard's LibraryClient.pickUnheard) and offered — Play now, Play next or Queue — rather than
// played at once over whatever was on. Replaces app.js's window.__playUnheard, which the Home tile calls at the tap.
(function initRandomPick() {
  "use strict";
  const zoneSelect = document.getElementById("zone-select");
  const toast = (t, kind) => { if (window.__showToast) window.__showToast(t, kind); };
  const SAID = { play_now: "Playing", play_next: "Playing next", queue: "Queued" };

  // The box, beside the confirm dialog's and like it outside the app shell, so it sits above the mini player.
  const ov = document.createElement("div");
  ov.id = "random-pick-overlay";
  ov.className = "confirm-overlay random-pick hidden";
  ov.setAttribute("role", "dialog");
  ov.setAttribute("aria-modal", "true");
  ov.setAttribute("aria-labelledby", "random-pick-title");
  ov.innerHTML =
    '<div class="confirm-backdrop"></div>' +
    '<div class="confirm-box random-pick-box">' +
      '<button class="random-pick-close" id="random-pick-close" type="button" aria-label="Close">' +
        '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18"/></svg>' +
      '</button>' +
      '<div class="random-pick-art" id="random-pick-art"></div>' +
      '<p class="random-pick-title" id="random-pick-title"></p>' +
      '<p class="random-pick-artist" id="random-pick-artist"></p>' +
      '<div class="random-pick-actions">' +
        '<button class="confirm-btn confirm-primary" type="button" data-kind="play_now">Play now</button>' +
        '<button class="confirm-btn" type="button" data-kind="play_next">Play next</button>' +
        '<button class="confirm-btn" type="button" data-kind="queue" aria-label="Queue — add to the end">' +
          '<svg class="random-pick-icon" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M3 5h11M3 10h11M3 15h7"/><path d="M18 5v12"/><path d="M14.5 13.5L18 17l3.5-3.5"/><path d="M3 20h18"/></svg>' +
          'Queue' +
        '</button>' +
      '</div>' +
    '</div>';
  document.body.appendChild(ov);
  const art = ov.querySelector("#random-pick-art");
  const title = ov.querySelector("#random-pick-title");
  const artist = ov.querySelector("#random-pick-artist");
  const kinds = () => ov.querySelectorAll("[data-kind]");
  let picked = null;

  async function firstOf(url) {
    const r = await fetch(url, { cache: "no-store" });
    const j = await r.json().catch(() => ({}));
    if (!r.ok) throw new Error(j.error || ("HTTP " + r.status));
    return (j.albums || [])[0] || null;
  }

  // The tile's own tap: spin it two seconds (as before), then choose.
  async function playUnheard(spinEl) {
    const zone = zoneSelect && zoneSelect.value;
    if (!zone) { toast("Select a zone first"); return; }
    if (spinEl && spinEl.classList.contains("spinning")) return;
    if (spinEl) spinEl.classList.add("spinning");
    await new Promise(r => setTimeout(r, 2000));
    let album = null;
    try {
      album = await firstOf("/api/home/unplayed?months=6&count=1&any=1") || await firstOf("/api/random-albums?count=1&fresh=1");
      if (!album) toast("No album to offer", "error");
    } catch (e) {
      toast(e.message || "Could not choose an album", "error");
    } finally {
      if (spinEl) spinEl.classList.remove("spinning");
    }
    if (album) show(album);
  }

  function show(album) {
    picked = album;
    title.textContent = album.title || "Untitled";
    artist.textContent = album.subtitle || "";
    art.textContent = "";
    art.classList.toggle("no-image", !album.image_key);
    if (album.image_key) {
      const img = document.createElement("img");
      img.alt = "";
      img.addEventListener("error", () => { img.remove(); art.classList.add("no-image"); });
      img.src = "/api/image/" + encodeURIComponent(album.image_key) + "?size=600";
      art.appendChild(img);
    }
    for (const b of kinds()) b.disabled = false;
    ov.classList.remove("hidden");
    try { ov.querySelector('[data-kind="play_now"]').focus({ preventScroll: true }); } catch (e) { /* focus is a courtesy */ }
  }

  function close() { ov.classList.add("hidden"); picked = null; }

  // One send per choice: a second tap while the first is on its way would add the album twice.
  async function send(kind) {
    const album = picked;
    if (!album) return;
    const zone = zoneSelect && zoneSelect.value;
    if (!zone) { toast("Select a zone first"); return; }
    for (const b of kinds()) b.disabled = true;
    try {
      const r = await fetch("/api/play", {
        method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ offset: album.offset, zone_or_output_id: zone, kind })
      });
      const j = await r.json().catch(() => ({}));
      if (!r.ok) throw new Error(j.error || ("HTTP " + r.status));
      toast(SAID[kind] + ": " + (album.title || "random album"));
      if (picked === album) close();
    } catch (e) {
      toast(e.message || "Could not start playback", "error");
      for (const b of kinds()) b.disabled = false;
    }
  }

  for (const b of kinds()) b.addEventListener("click", () => send(b.dataset.kind));
  ov.querySelector("#random-pick-close").addEventListener("click", close);
  ov.addEventListener("click", (e) => { if (e.target.classList && e.target.classList.contains("confirm-backdrop")) close(); });
  // Captured on the window, ahead of the album view's and the side menu's own Escape: one Escape closes the top popup.
  window.addEventListener("keydown", (e) => {
    if (e.key !== "Escape" || ov.classList.contains("hidden")) return;
    e.stopImmediatePropagation();
    e.preventDefault();
    close();
  }, true);

  window.__playUnheard = playUnheard;
  window.__randomPick = { show, close, send };   // for the test
})();
