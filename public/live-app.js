/**
 * The remote's screens that Lyrion's event channel (live-events.js, item 276d) keeps up to date besides the transport,
 * whose poll loop it wakes itself:
 *   - the queue, while its tab is open: redrawn in place (app.js loadQueue(quiet), no "Loading…") when Lyrion says the
 *     chosen zone's queue changed, or everything did. Never under the person's hands: while they are choosing tracks,
 *     dragging one, or have a menu open, it waits and redraws once they are done;
 *   - the zones list (app.js loadZones), when a player comes, goes, syncs or powers, or everything changed.
 * Both loads keep only their newest answer (their own seq), so an older read can never draw over a newer one.
 */
(function () {
  "use strict";
  if (!window.__live) return;
  const BUSY_LOOK_MS = 1000;
  let waiting = null;
  function busy() {
    const done = document.getElementById("queue-done");
    return !!((done && !done.classList.contains("hidden")) || document.querySelector("#tab-queue .is-dragging") || document.querySelector(".dropdown-menu"));
  }
  function queueAgain() {
    if (waiting) return;
    if (busy()) { waiting = setTimeout(() => { waiting = null; queueAgain(); }, BUSY_LOOK_MS); return; }
    if (window.__loadQueue) window.__loadQueue(true);
  }
  window.__live.on((e) => {
    const what = e.what || [];
    const zone = (/** @type {HTMLSelectElement|null} */ (document.getElementById("zone-select")) || { value: "" }).value;
    if (e.resync || (what.indexOf("queue") >= 0 && e.player === zone)) queueAgain();
    if ((e.resync || what.indexOf("players") >= 0) && window.__loadZones) window.__loadZones();
  });
})();
