// @ts-check
/*
 * lyrion-skin.js — MALLARD AS LYRION'S WEB PAGE (owner, 7 Dec, bug-list item 276: "exactly what Material is, a dedicated
 * skin"). Settings → LMS server gains one switch: Mallard is one of Lyrion's own skins (the plugin's HTML/Mallard,
 * LyrionSkin.pm), and switched on it is the skin Lyrion's own address opens (http://<lyrion>:9000/); switched off, the skin
 * before it comes back. Lyrion's Settings → Interface → Web Interface is the same choice. Mallard's Settings → LMS server
 * (SettingsLyrionSkin.kt) shows the same switch in the same words (core LyrionSkin.WORDS = WORDS, lib/lyrionskin.test.js).
 */
(() => {
  "use strict";
  const open = document.getElementById("lms-open-settings");
  const anchor = open && open.closest(".settings-block");
  if (!anchor || !anchor.parentNode) return;

  const WORDS = {
    "label": "Mallard as Lyrion's web page",
    "on": "On: Lyrion's own address opens Mallard.",
    "off": "Off: Lyrion's own address opens its skin (%s).",
    "missing": "Lyrion lists the Mallard skin after its next restart.",
    "info": "Mallard is one of Lyrion's own skins, as Material is. Switched on, opening Lyrion's address in any browser (port 9000) opens Mallard; switched off, the skin you had before comes back. The same choice is Lyrion's Settings → Interface → Web Interface.",
  };

  /** @param {string} s */
  const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c] || c);
  const divider = document.createElement("div");
  divider.className = "settings-divider";
  const block = document.createElement("div");
  block.className = "settings-block lyrion-skin";
  block.innerHTML = `<div class="settings-row"><span class="settings-label">${esc(WORDS.label)} <button class="settings-info-btn" data-info="${esc(WORDS.info)}" aria-label="Info">ⓘ</button></span>`
    + `<label class="switch"><input type="checkbox" id="lyrion-skin-toggle" aria-label="${esc(WORDS.label)}" disabled><span class="switch-track"><span class="switch-thumb"></span></span></label></div>`
    + `<div class="settings-note" id="lyrion-skin-note"></div>`;
  anchor.parentNode.insertBefore(divider, anchor.nextSibling);
  anchor.parentNode.insertBefore(block, divider.nextSibling);
  const box = /** @type {HTMLInputElement} */ (block.querySelector("#lyrion-skin-toggle"));
  const note = /** @type {HTMLElement} */ (block.querySelector("#lyrion-skin-note"));

  let gen = 0;   // an answer older than the last tap or read is dropped
  /** @param {{skin?: string, mallard?: boolean, offered?: boolean}|undefined} s */
  function draw(s) {
    if (!s) return;
    box.checked = !!s.mallard;
    box.disabled = !s.offered && !s.mallard;
    note.textContent = !s.offered && !s.mallard ? WORDS.missing : s.mallard ? WORDS.on : WORDS.off.replace("%s", s.skin || "Default");
  }
  async function load() {
    const me = ++gen;
    try {
      const r = await fetch("/api/lms/settings-info", { cache: "no-store" });
      const j = await r.json();
      if (me === gen && r.ok) draw(j.skin);
    } catch (_) { /* the pane says the server isn't reached */ }
  }
  box.addEventListener("change", async () => {
    const me = ++gen;
    const want = box.checked;
    box.disabled = true;
    try {
      const r = await fetch("/api/lms/skin", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ mallard: want }) });
      const j = await r.json().catch(() => ({}));
      if (me !== gen) return;
      if (!r.ok) { note.textContent = j.error || `HTTP ${r.status}`; box.checked = !want; box.disabled = false; return; }
      draw(j.skin);
    } catch (e) {
      if (me === gen) { note.textContent = String(/** @type {any} */ (e).message || e); box.checked = !want; box.disabled = false; }
    }
  });
  // read each time the pane is opened
  document.addEventListener("click", (e) => {
    const t = /** @type {any} */ (e.target);
    if (t && t.closest && t.closest('.settings-nav-item[data-pane="lms"]')) load();
  });
  /** @type {any} */ (window).__lyrionSkinWords = WORDS;
  load();
})();
