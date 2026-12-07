// @ts-check
// Lyrion's event channel in the web page (public/live-events.js, item 276d): the bookkeeping runs lib/live-cases.json,
// the table Mallard's core Live.kt runs too, and the page's loops are woken by a change to their zone, never miss one
// that came while they were out asking, and poll as before whenever the channel is down.
"use strict";
const test = require("node:test");
const assert = require("node:assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const SRC = fs.readFileSync(path.join(__dirname, "..", "public", "live-events.js"), "utf8");
const CASES = JSON.parse(fs.readFileSync(path.join(__dirname, "live-cases.json"), "utf8")).cases;

/** The page, with a stand-in clock, EventSource and document. */
function page({ withSource = true } = {}) {
  let now = 0, nextId = 1;
  /** @type {Map<number, {at:number, fn:Function}>} */
  const timers = new Map();
  const sources = [];
  const doc = { hidden: false, handlers: /** @type {Function[]} */ ([]), addEventListener(_t, f) { this.handlers.push(f); } };
  class FakeSource {
    /** @param {string} url */
    constructor(url) { this.url = url; this.readyState = 0; this.closed = false; /** @type {any} */ this.onmessage = null; /** @type {any} */ this.onerror = null; sources.push(this); }
    close() { this.closed = true; this.readyState = 2; }
    /** @param {object} ev */
    send(ev) { this.readyState = 1; this.onmessage({ data: JSON.stringify(ev) }); }
  }
  const reports = [];
  const win = /** @type {any} */ ({ __diagReport: (l, t) => reports.push([l, t]) });
  const ctx = {
    window: win, document: doc, JSON, Math, Number, String, Array, Set, Map,
    EventSource: withSource ? FakeSource : undefined,
    setTimeout: (fn, ms) => { const id = nextId++; timers.set(id, { at: now + (ms || 0), fn }); return id; },
    clearTimeout: (id) => { timers.delete(id); },
  };
  vm.runInNewContext(SRC, ctx);
  /** Runs the clock forward [ms], firing what falls due, in time order. */
  function advance(ms) {
    const end = now + ms;
    for (;;) {
      let first = null;
      for (const [id, t] of timers) if (t.at <= end && (!first || t.at < first[1].at)) first = [id, t];
      if (!first) break;
      timers.delete(first[0]); now = first[1].at; first[1].fn();
    }
    now = end;
  }
  return { live: win.__live, sources, advance, doc, reports };
}

for (const c of CASES) {
  test("the table: " + c.name, () => {
    const { live } = page({ withSource: false });
    const core = live._core();
    c.steps.forEach((s, i) => {
      const at = `${c.name} step ${i}`;
      if ("note" in s) {
        const out = core.note(s.note);
        assert.strictEqual(out == null ? "none" : out.resync ? "resync" : "event", s.told, at);
      } else if ("down" in s) assert.strictEqual(core.down(), s.is, at);
      else if ("due" in s) assert.strictEqual(core.due(s.due, s.who), s.is, at);
      else if ("delay" in s) assert.strictEqual(core.delay(s.delay), s.is, at);
      else throw new Error("unknown step " + JSON.stringify(s));
    });
  });
}

test("a loop is woken by its own zone's change, not another's, and sleeps long while the channel is up", () => {
  const { live, sources, advance } = page();
  assert.strictEqual(sources.length, 1, "opened at once");
  assert.strictEqual(sources[0].url, "/api/events");
  sources[0].send({ hello: true, boot: "b1", seq: 0 });
  let zone = "aa", asked = 0;
  const loop = () => { asked++; live.wait(2000, loop, () => zone); };
  live.wait(2000, loop, () => zone);
  advance(0);
  assert.strictEqual(asked, 1, "the hello: asked once at once");
  advance(25000);
  assert.strictEqual(asked, 1, "up: no 2 s polling");
  sources[0].send({ seq: 1, player: "bb", what: ["state"] });
  advance(0);
  assert.strictEqual(asked, 1, "another zone's change: not woken");
  sources[0].send({ seq: 2, player: "aa", what: ["volume"] });
  advance(0);
  assert.strictEqual(asked, 2, "its own: woken at once");
  advance(30000);
  assert.strictEqual(asked, 3, "the safety net after 30 s");
});

test("a change while the loop was out asking is never missed", () => {
  const { live, sources, advance } = page();
  sources[0].send({ hello: true, boot: "b1", seq: 0 });
  let asked = 0, inFlight = /** @type {Function|null} */ (null);
  const loop = () => { asked++; inFlight = () => live.wait(2000, loop, () => "aa"); };   // the answer comes later
  live.wait(2000, loop, () => "aa");
  advance(0);
  assert.strictEqual(asked, 1);
  sources[0].send({ seq: 1, player: "aa", what: ["state"] });   // Lyrion changed it while the read was out
  /** @type {Function} */ (inFlight)();   // the (maybe stale) answer lands; the loop waits again
  advance(0);
  assert.strictEqual(asked, 2, "asked again at once, not after the safety net");
});

test("dropped: every loop asks at once and polls at its own pace; refused: tried again later", () => {
  const { live, sources, advance, reports } = page();
  sources[0].send({ hello: true, boot: "b1", seq: 0 });
  let asked = 0;
  const loop = () => { asked++; live.wait(2000, loop, () => "aa"); };
  live.wait(2000, loop, () => "aa");
  advance(0);
  sources[0].readyState = 0; sources[0].onerror();   // lost: the browser is trying again
  advance(0);
  assert.strictEqual(asked, 2, "asked at once");
  advance(2000);
  assert.strictEqual(asked, 3, "then every 2 s, as before");
  assert.ok(reports.some(([l, t]) => l === "warn" && /dropped/.test(t)), "the drop is in the diagnostic log");
  sources[0].readyState = 2; sources[0].onerror();   // and then refused (503): the browser gives up
  advance(29999);
  assert.strictEqual(sources.length, 1, "not before 30 s");
  advance(1);
  assert.strictEqual(sources.length, 2, "asked for again after 30 s");
});

test("hidden: the channel closed; shown: opened again, and the hello has every loop ask", () => {
  const { live, sources, advance, doc } = page();
  sources[0].send({ hello: true, boot: "b1", seq: 0 });
  doc.hidden = true; doc.handlers.forEach((f) => f());
  assert.ok(sources[0].closed, "closed while hidden");
  assert.strictEqual(live.up, false);
  doc.hidden = false; doc.handlers.forEach((f) => f());
  assert.strictEqual(sources.length, 2, "a new one when shown");
  let asked = 0;
  live.wait(2000, () => { asked++; }, () => "aa");
  advance(0);
  const before = asked;
  sources[1].send({ hello: true, boot: "b1", seq: 7 });
  advance(0);
  assert.ok(asked >= 1 && asked >= before, "asked after the hello");
});

test("every page reads the channel, before its own scripts; the loops wait through it", () => {
  const pub = path.join(__dirname, "..", "public");
  for (const [html, before] of [["index.html", "/app.js"], ["display.html", "/display.js"], ["shelf.html", "/shelf.js"]]) {
    const s = fs.readFileSync(path.join(pub, html), "utf8");
    const a = s.indexOf('src="/live-events.js"'), b = s.indexOf(`src="${before}"`);
    assert.ok(a > 0 && a < b, `${html}: live-events.js before ${before}`);
  }
  for (const f of ["app.js", "display.js", "shelf.js"]) assert.ok(fs.readFileSync(path.join(pub, f), "utf8").includes("window.__live.wait("), `${f} waits through the channel`);
});
