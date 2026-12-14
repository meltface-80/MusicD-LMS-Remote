/* Lyrion's own mixes on the Dynamic Playlists screen (bug-list item 297; a user, 14 Dec: "support the plugins that aren't
 * apps, and show my existing Dynamic Playlists"). Random Mix (Lyrion's own) and the Dynamic Playlists plugin's lists fill
 * a player's queue by themselves; the plugin's GET/POST /api/lms/player/<id>/mixes (ApiMixes.pm) asks and starts them on
 * the chosen room. A section of its own at the top of the screen's list (#lp-body, drawn by app.js), put back each time
 * the list is drawn; nothing when Lyrion has neither (or the server is the old one, which has no such route). Mallard
 * draws the same (LyrionMixes.kt, core Mixes.kt: the same words, lib/lyrionmixes.test.js). */
(function () {
  "use strict";
  const body = document.getElementById("lp-body");
  if (!body) return;
  const W = {
    head: "From Lyrion",
    random: "Random Mix",
    randomNote: "Lyrion keeps adding at random while it plays.",
    dynamic: "Lyrion's Dynamic Playlists",
    more: (n) => n + (n === 1 ? " more asks" : " more ask") + " for choices first: start " + (n === 1 ? "it" : "them") + " from Lyrion.",
    stop: "Stop",
    playing: (name) => "Playing " + name,
    stopped: "Stopped",
  };
  window.__mixWords = W;   // lib/lyrionmixes.test.js
  const zone = () => (typeof window.__selectedZoneId === "function" ? window.__selectedZoneId() : "") || "";
  const toast = (t, kind) => { if (window.__showToast) window.__showToast(t, kind); };
  const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };
  const kept = {};   // the last answer per room: drawn at once, then asked again (item 56)

  async function ask(id) {
    const r = await fetch("/api/lms/player/" + encodeURIComponent(id) + "/mixes", { cache: "no-store" });
    if (!r.ok) return null;
    return r.json();
  }
  async function start(id, body2, said) {
    try {
      const r = await fetch("/api/lms/player/" + encodeURIComponent(id) + "/mixes", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body2) });
      const j = await r.json().catch(() => ({}));
      if (!r.ok) throw new Error(j.error || ("HTTP " + r.status));
      toast(said);
    } catch (e) { toast(e.message, "error"); }
    refresh();
  }

  function pill(label, on, fn) {
    const b = el("button", "lpm-pill" + (on ? " is-on" : ""), label); b.type = "button";
    b.setAttribute("aria-pressed", on ? "true" : "false");
    b.addEventListener("click", fn);
    return b;
  }

  function draw(sec, id, j) {
    sec.textContent = "";
    const rnd = j && j.random, dyn = j && j.dynamic;
    const hasR = !!(rnd && rnd.have), hasD = !!(dyn && dyn.have && (dyn.playlists.length || dyn.more));
    sec.hidden = !(hasR || hasD);
    if (sec.hidden) return;
    sec.appendChild(el("h3", "lpm-head", W.head));
    if (hasR) {
      const box = el("div", "lpm-block");
      box.appendChild(el("div", "lpm-title", W.random));
      const row = el("div", "lpm-pills");
      for (const m of rnd.modes) row.appendChild(pill(m.label, rnd.active === m.id, () => start(id, { random: m.id }, W.playing(W.random + " · " + m.label))));
      if (rnd.active) row.appendChild(pill(W.stop, false, () => start(id, { random: "stop" }, W.stopped)));
      box.append(row, el("div", "lpm-note", W.randomNote));
      sec.appendChild(box);
    }
    if (hasD) {
      const box = el("div", "lpm-block");
      box.appendChild(el("div", "lpm-title", W.dynamic));
      let cat = null;
      for (const p of dyn.playlists) {
        if (p.category && p.category !== cat) { cat = p.category; box.appendChild(el("div", "lpm-cat", cat)); }
        const row = el("button", "lpm-row" + (dyn.active === p.id ? " is-on" : "")); row.type = "button";
        row.append(el("span", "lpm-name", p.name), el("span", "lpm-play", dyn.active === p.id ? "♪" : "▶"));
        row.addEventListener("click", () => start(id, { dynamic: p.id }, W.playing(p.name)));
        box.appendChild(row);
      }
      if (dyn.active) { const r = el("div", "lpm-pills"); r.appendChild(pill(W.stop, false, () => start(id, { dynamic: "stop" }, W.stopped))); box.appendChild(r); }
      if (dyn.more) box.appendChild(el("div", "lpm-note", W.more(dyn.more)));
      sec.appendChild(box);
    }
  }

  let seq = 0;
  async function refresh() {
    const sec = body.querySelector("#lp-lyrion");
    const id = zone();
    if (!sec || !id) return;
    const mine = ++seq;
    const j = await ask(id).catch(() => null);   // unreachable: what was last known stays
    if (mine !== seq || !sec.isConnected) return;
    if (j) kept[id] = j;
    draw(sec, id, j || kept[id]);
  }

  // The list drawn (its intro there, no playlist's page): the section at its top, from what was last known, then asked.
  function place() {
    if (!body.querySelector(".lp-intro") || body.querySelector(".lp-detail-head") || body.querySelector("#lp-lyrion")) return;
    const sec = el("section", "lp-lyrion"); sec.id = "lp-lyrion"; sec.hidden = true;
    body.insertBefore(sec, body.firstChild);
    const id = zone();
    if (id && kept[id]) draw(sec, id, kept[id]);
    refresh();
  }
  new MutationObserver(place).observe(body, { childList: true });
})();
