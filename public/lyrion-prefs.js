// @ts-check
/*
 * lyrion-prefs.js — LYRION'S OWN SETTINGS, IN THE APP (bug-list item 276e: "a native approach to LMS core server", as
 * Material is). Settings → LMS server gains Lyrion's common settings for the chosen player (crossfade, ReplayGain, what a
 * tap on a track plays…) and for its library (multi-disc sets, compilations, watching the folders…), read and written
 * through Lyrion's own prefs by the plugin (LyrionPrefs.pm, GET/POST /api/lms/prefs). The plugin sends the list, Lyrion's
 * words, the choices and the values: this page draws whatever it answers and carries no setting of its own. Mallard's
 * Settings → LMS server (SettingsLyrionPrefs.kt, core LyrionPrefs) draws the same, with these same WORDS
 * (lib/lyrionprefs.test.js holds the two tables to each other).
 * Every answer replaces what is drawn only if it is the newest asked (gen); a change shows what Lyrion read back. A setting
 * Lyrion clears and rescans its library for ("wipe") is asked about first and sent with confirm.
 */
(() => {
  "use strict";
  const after = document.querySelector(".settings-block.lyrion-skin") || (document.getElementById("lms-open-settings") || { closest: () => null }).closest(".settings-block");
  if (!after || !after.parentNode) return;

  const WORDS = {
    "label": "Lyrion's settings",
    "info": "Lyrion's own settings, in Lyrion's words, for the player chosen in Mallard and for Lyrion's library. Every other setting is on Lyrion's own pages (Server settings, above).",
    "rescan": "Lyrion uses this from its next scan (Rescan media library, below).",
    "wipe": "Lyrion clears its library and scans all your music again as soon as this changes. Until it finishes, albums may be missing. Change it?",
    "wiping": "Lyrion is clearing its library and scanning everything again.",
    "asking": "Asking Lyrion…",
    "failed": "Couldn't change Lyrion's setting",
  };

  /** @param {any} s */
  const esc = (s) => String(s == null ? "" : s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c] || c);
  const divider = document.createElement("div");
  divider.className = "settings-divider";
  const block = document.createElement("div");
  block.className = "settings-block lyrion-prefs";
  after.parentNode.insertBefore(divider, after.nextSibling);
  after.parentNode.insertBefore(block, divider.nextSibling);

  let gen = 0;
  const zone = () => (/** @type {HTMLSelectElement|null} */ (document.getElementById("zone-select")) || { value: "" }).value || "";

  /** @param {any} item */
  function row(item) {
    const id = "lyrion-pref-" + item.key;
    const info = item.note ? ` <button class="settings-info-btn" data-info="${esc(item.note)}" aria-label="Info">ⓘ</button>` : "";
    const control = item.kind === "text"
      ? `<input id="${id}" type="text" class="settings-token-input" autocomplete="off" spellcheck="false" value="${esc(item.value)}" aria-label="${esc(item.label)}">`
      : `<select id="${id}" class="settings-select" aria-label="${esc(item.label)}">${(item.choices || []).map((c) => `<option value="${esc(c.value)}"${c.value === item.value ? " selected" : ""}>${esc(c.label)}</option>`).join("")}</select>`;
    return `<div class="settings-row lyrion-pref" data-key="${esc(item.key)}" data-scope="${esc(item.scope)}" data-after="${esc(item.after || "")}"><span class="settings-label">${esc(item.label)}${info}</span>${control}</div>`
      + `<div class="settings-note hidden" data-note="${esc(item.key)}"></div>`;
  }
  /** @param {any} a */
  function draw(a) {
    const sections = (a && a.sections) || [];
    block.innerHTML = `<div class="settings-row"><span class="settings-label">${esc(WORDS.label)} <button class="settings-info-btn" data-info="${esc(WORDS.info)}" aria-label="Info">ⓘ</button></span></div>`
      + sections.map((s) => `<div class="settings-sub lyrion-prefs-head">${esc(s.title)}</div>` + (s.items || []).map(row).join("")).join("");
    block.dataset.player = (a && a.player && a.player.id) || "";
  }
  async function load() {
    const me = ++gen;
    try {
      const r = await fetch("/api/lms/prefs?player=" + encodeURIComponent(zone()), { cache: "no-store" });
      if (!r.ok) { if (me === gen) { block.classList.add("hidden"); divider.classList.add("hidden"); } return; }   // an older plugin
      const j = await r.json();
      if (me !== gen) return;
      block.classList.remove("hidden"); divider.classList.remove("hidden");
      draw(j);
    } catch (_) { /* the pane says the server isn't reached */ }
  }
  /** @param {HTMLElement} rowEl @param {string} value */
  async function change(rowEl, value) {
    const key = rowEl.dataset.key || "";
    const wipe = rowEl.dataset.after === "wipe";
    if (wipe && !window.confirm(WORDS.wipe)) { load(); return; }   // no: show what Lyrion has
    const note = /** @type {HTMLElement|null} */ (block.querySelector(`[data-note="${CSS.escape(key)}"]`));
    const control = /** @type {HTMLInputElement|HTMLSelectElement} */ (rowEl.querySelector("select, input"));
    const me = ++gen;
    control.disabled = true;
    try {
      const r = await fetch("/api/lms/prefs", { method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ key, value, player: rowEl.dataset.scope === "player" ? block.dataset.player : undefined, confirm: wipe || undefined }) });
      const j = await r.json().catch(() => ({}));
      if (!r.ok || !j.item) throw new Error(j.error || `HTTP ${r.status}`);
      control.value = j.item.value;
      const said = wipe ? WORDS.wiping : j.item.after === "rescan" ? WORDS.rescan : "";
      if (note) { note.textContent = said; note.classList.toggle("hidden", !said); }
    } catch (e) {
      const w = /** @type {any} */ (window);
      if (w.__showToast) w.__showToast(WORDS.failed + ": " + (/** @type {any} */ (e).message || e), "error");
      if (me === gen) load();   // show what Lyrion really has
    } finally { control.disabled = false; }
  }
  block.addEventListener("change", (e) => {
    const t = /** @type {HTMLInputElement|HTMLSelectElement} */ (e.target);
    const rowEl = /** @type {HTMLElement|null} */ (t && t.closest && t.closest(".lyrion-pref"));
    if (rowEl) change(rowEl, t.value);
  });
  block.addEventListener("keydown", (e) => { const t = /** @type {any} */ (e.target); if (e.key === "Enter" && t && t.tagName === "INPUT") t.blur(); });
  // read each time the pane is opened, and when the zone chosen changes
  document.addEventListener("click", (e) => {
    const t = /** @type {any} */ (e.target);
    if (t && t.closest && t.closest('.settings-nav-item[data-pane="lms"]')) load();
  });
  const zs = document.getElementById("zone-select");
  if (zs) zs.addEventListener("change", load);
  /** @type {any} */ (window).__lyrionPrefsWords = WORDS;
  load();
})();
