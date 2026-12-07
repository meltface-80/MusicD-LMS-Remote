/**
 * WHAT CHANGED, AS IT CHANGES (bug-list item 276d): Lyrion's event channel, GET /api/events (the plugin's Events.pm),
 * read once per page, for every screen that used to find out only by polling.
 *
 * The channel never carries the thing that changed. It only says which player changed (or the players list, the
 * library), and each screen asks its own route again, so what it shows always comes from that answer. The screens'
 * poll loops wait through window.__live.wait(ms, fn, zone) instead of setTimeout:
 *   - while the channel is up, a loop sleeps QUIET_MS. That is a safety net, never the way it learns. An event for its
 *     zone wakes it at once;
 *   - while the channel is down (no plugin, refused, lost), a loop sleeps its own ms, as before;
 *   - an event that arrives while the loop is out asking (no one waiting) is KEPT (a count per player, and per loop what
 *     it last saw), and that loop's next wait fires at once. A change Lyrion made after the answer was read is never left for the safety net;
 *   - a hello (every connection, so after any time away), a gap in the numbers and the channel dropping all count as
 *     "everything changed": every loop asks again.
 * window.__live.on(fn) hands each event (and { resync } / { down }) to a screen that keeps something else: the queue,
 * the zones list, the Shelf's albums. The page closes the channel while hidden (the browser's six connections to one
 * server are shared by its tabs) and opens it again when shown. Dropped and refused are sent to the diagnostic log.
 * LiveTest.kt holds Mallard's core (client/Live.kt) to the same cases (lib/fixtures/live-cases.json).
 */
(function () {
  "use strict";
  const QUIET_MS = 30000;   // a loop's sleep while the channel is up
  const AGAIN_MS = 30000;   // refused or not there: asked again this much later

  /** The bookkeeping alone, no browser: the same rules as Mallard's core Live.kt. */
  function core() {
    const s = { up: false, boot: "", seq: -1, all: 0, changes: new Map(), seen: new Map() };
    return {
      get up() { return s.up; },
      get seq() { return s.seq; },
      /** One message from the channel: what to tell, or null. Everything changed: { resync, why }. */
      note(ev) {
        if (!ev || typeof ev !== "object") return null;
        if (ev.hello) {
          const fresh = ev.boot !== s.boot;
          s.up = true; s.boot = String(ev.boot || ""); s.seq = Number(ev.seq) || 0; s.all++;
          return { resync: true, why: fresh ? "hello" : "hello again" };
        }
        if (!s.up || typeof ev.seq !== "number" || ev.seq <= s.seq) return null;   // before a hello, or already heard
        const gap = ev.seq !== s.seq + 1;
        s.seq = ev.seq;
        if (gap) { s.all++; return { resync: true, why: "gap" }; }
        if (ev.player) s.changes.set(ev.player, (s.changes.get(ev.player) || 0) + 1);
        if ((ev.what || []).indexOf("players") >= 0) s.all++;   // the list itself: every screen's zone may have moved
        return ev;
      },
      /** The channel gone: every loop asks at once, then as often as before. */
      down() { if (!s.up) return false; s.up = false; s.all++; return true; },
      /** Whether loop [who] following [zone] should ask now (and it is counted as asked). Each loop keeps its own count,
       *  so two loops on one room both hear of a change. */
      due(zone, who) {
        const z = zone || "", k = (who || "") + "|" + z, n = s.changes.get(z) || 0, was = s.seen.get(k) || [0, 0];
        const now = was[0] < s.all || was[1] < n;
        if (now) s.seen.set(k, [s.all, n]);
        return now;
      },
      delay(ms) { return s.up ? Math.max(ms, QUIET_MS) : ms; },
    };
  }

  const c = core();
  const waiters = new Set();
  const listeners = new Set();
  let src = null, again = null;

  function report(level, text) { try { if (window.__diagReport) window.__diagReport(level, "events: " + text); } catch (e) { /* the log is never in the way */ } }
  function tell(ev) { for (const f of Array.from(listeners)) { try { f(ev); } catch (e) { report("error", "a screen's listener failed: " + (e && e.message)); } } }
  function wake() { for (const w of Array.from(waiters)) if (c.due(w.zone ? w.zone() : "", w.who)) w.go(); }

  function heard(m) {
    let ev; try { ev = JSON.parse(m.data); } catch (e) { return; }
    const out = c.note(ev);
    if (!out) return;
    if (out.resync) report("warn", out.why === "gap" ? "a gap in the numbers: everything asked again" : "connected (" + out.why + ")");
    tell(out);
    wake();
  }
  function lost(why) {
    if (c.down()) { report("warn", "dropped (" + why + "): the screens poll until it is back"); tell({ down: true }); wake(); }
  }
  function open() {
    if (src || document.hidden || typeof EventSource !== "function") return;
    clearTimeout(again); again = null;
    src = new EventSource("/api/events");
    src.onmessage = heard;
    src.onerror = () => {
      if (!src) return;
      if (src.readyState === 2) {   // CLOSED: refused (503), not there (404): the browser won't try again by itself
        src = null; lost("refused or not there");
        again = setTimeout(open, AGAIN_MS);
      } else lost("connection lost");   // CONNECTING: the browser tries again (retry: 2000)
    };
  }
  function close() { if (src) { src.close(); src = null; } clearTimeout(again); again = null; lost("page hidden"); }
  document.addEventListener("visibilitychange", () => { if (document.hidden) close(); else open(); });

  window.__live = {
    /** setTimeout for a poll loop: [fn] in [ms] (QUIET_MS while the channel is up), or at once for a change to [zone]().
     *  [who] names the loop when a page has more than one following the same room. */
    wait(ms, fn, zone, who) {
      let done = false;
      const w = { zone, who, go: () => { if (done) return; done = true; clearTimeout(t); waiters.delete(w); fn(); } };
      const t = setTimeout(w.go, c.delay(ms));
      if (c.due(zone ? zone() : "", who)) { clearTimeout(t); setTimeout(w.go, 0); return t; }   // changed while it was out asking
      waiters.add(w);
      return t;
    },
    on(fn) { listeners.add(fn); return () => listeners.delete(fn); },
    get up() { return c.up; },
    _core: core,
  };
  open();
})();
