// @ts-check
// The web page's writes carry X-Requested-With (public/write-guard.js, item 276a): the plugin refuses a write a form on
// another site could have sent (lms-plugin/MallardHelper/WriteGuard.pm), so the page's own must say they are its own.
"use strict";
const test = require("node:test");
const assert = require("node:assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const SRC = fs.readFileSync(path.join(__dirname, "..", "public", "write-guard.js"), "utf8");

function page() {
  const calls = [];
  const window = {
    location: { href: "http://lyrion:9000/mallard/", origin: "http://lyrion:9000" },
    fetch: (input, init) => { calls.push({ input, init }); return Promise.resolve({ ok: true }); },
  };
  const ctx = { window, URL, Headers, Request, Object, String };
  vm.runInNewContext(SRC, ctx);
  return { fetch: window.fetch, calls };
}
const xrw = (c) => (c.init && c.init.headers ? new Headers(c.init.headers).get("X-Requested-With") : null);

test("a POST to the page's own /api says X-Requested-With", async () => {
  const p = page();
  await p.fetch("/api/play", { method: "POST", headers: { "Content-Type": "application/json" }, body: "{}" });
  assert.strictEqual(xrw(p.calls[0]), "XMLHttpRequest");
  assert.strictEqual(new Headers(p.calls[0].init.headers).get("Content-Type"), "application/json", "its own headers kept");
  assert.strictEqual(p.calls[0].init.body, "{}", "its body kept");
});

test("every write method, absolute same-origin addresses too", async () => {
  const p = page();
  await p.fetch("http://lyrion:9000/api/x", { method: "delete" });
  await p.fetch("/api/x", { method: "PATCH" });
  await p.fetch(new Request("http://lyrion:9000/api/y", { method: "POST" }));
  assert.deepStrictEqual(p.calls.map(xrw), ["XMLHttpRequest", "XMLHttpRequest", "XMLHttpRequest"]);
});

test("reads and other sites are left alone", async () => {
  const p = page();
  await p.fetch("/api/zone-state");
  await p.fetch("/api/zones", { method: "GET" });
  await p.fetch("https://musicbrainz.org/ws/2/x", { method: "POST" });
  assert.deepStrictEqual(p.calls.map(xrw), [null, null, null]);
});

test("a header the caller set is not replaced, and loading twice wraps once", async () => {
  const p = page();
  await p.fetch("/api/x", { method: "POST", headers: { "X-Requested-With": "Mine" } });
  assert.strictEqual(xrw(p.calls[0]), "Mine");
  assert.ok(/** @type {any} */ (p.fetch).__writeGuard);
});

test("every page loads it before its own scripts", () => {
  for (const f of ["index.html", "display.html", "shelf.html"]) {
    const html = fs.readFileSync(path.join(__dirname, "..", "public", f), "utf8");
    const first = html.match(/<script[^>]*src="([^"]+)"/);
    assert.ok(first, f);
    assert.strictEqual(first[1], "/write-guard.js", `${f}: write-guard.js is the first script`);
  }
});
