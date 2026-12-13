/*
 * home-singles.js — Settings → Home Screen's "Singles on Home" (owner, bug-list item 286; a user's: "still seeing the odd
 * single showing up here"). Off (the default), Home's rows, Random Album and the random walls leave out what Lyrion calls a
 * single (its release type); the Library, Search and artist pages still show them. The plugin's /api/settings/home-singles;
 * Mallard's Settings → Home Screen reads the same one. Hidden where nothing answers (a Lyrion without the Mallard Plugin).
 * A change has Home read every row again (app.js `__homeStale`). A file of its own because app.js only shrinks.
 *
 * Copyright (c) 2026 Lewis Menzies (Music Duck / MusicD)
 * Released under the MIT License. See the LICENSE file for details.
 */
(() => {
  const block = document.getElementById("home-singles-block");
  const toggle = /** @type {HTMLInputElement|null} */ (document.getElementById("home-singles-toggle"));
  if (!block || !toggle) return;
  const shown = (/** @type {boolean} */ on) => {
    block.classList.toggle("hidden", !on);
    document.getElementById("home-singles-divider")?.classList.toggle("hidden", !on);
  };
  async function load() {
    try {
      const r = await fetch("/api/settings/home-singles", { cache: "no-store" });
      if (!r.ok) throw new Error(String(r.status));
      const j = await r.json();
      toggle.checked = !!j.show;
      shown(true);
    } catch (e) { shown(false); }
  }
  async function save() {
    const want = toggle.checked;
    try {
      const r = await fetch("/api/settings/home-singles", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ show: want }) });
      const j = await r.json().catch(() => ({}));
      if (!r.ok || !j.ok) throw new Error(j.error || "Couldn’t save that");
      toggle.checked = !!j.show;
      if (window.__homeStale) window.__homeStale();
      if (window.__showToast) window.__showToast(j.show ? "Singles are shown on Home again" : "Singles are left out of Home", "success");
    } catch (e) {
      toggle.checked = !want;
      if (window.__showToast) window.__showToast(e instanceof Error ? e.message : String(e), "error");
    }
  }
  toggle.addEventListener("change", save);
  // read again each time Settings → Home Screen opens
  document.addEventListener("click", (e) => {
    const t = e.target instanceof Element ? e.target.closest(".settings-nav-item[data-pane=\"homescreen\"]") : null;
    if (t) setTimeout(load, 50);
  });
  load();
})();
