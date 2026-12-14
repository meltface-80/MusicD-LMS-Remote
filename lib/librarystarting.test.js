"use strict";
// "Lyrion is starting" (bug-list item 243): both apps say the same words while Mallard in Lyrion reads its first library
// (public/library-starting.js = Mallard core LibraryStarting.kt), the page only while the plugin says ready false AND
// building, and the plugin says building (Api.pm _status).
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const ROOT = path.join(__dirname, "..");
const read = (/** @type {string} */ f) => fs.readFileSync(path.join(ROOT, f), "utf8");

/** Runs the page's script against an answer of /api/status; what is on the page after it settles. @param {any} status */
async function page(status) {
  const added = /** @type {any[]} */ ([]), timers = /** @type {Function[]} */ ([]);
  const doc = { querySelector: () => null, body: { appendChild: (/** @type {any} */ e) => added.push(e) }, createElement: () => ({ style: {}, setAttribute() {}, remove() { added.splice(added.indexOf(this), 1); } }) };
  const ctx = { window: /** @type {any} */ ({}), document: doc, setTimeout: (/** @type {Function} */ f) => timers.push(f),
    fetch: async () => ({ ok: true, json: async () => status() }) };
  vm.runInNewContext(read("public/library-starting.js"), ctx);
  const settle = () => new Promise((r) => setImmediate(r));
  await settle();
  return { added, timers, words: ctx.window.__libraryStartingWords, settle };
}

test("both apps say the same words", () => {
  const web = /const WORDS = "([^"]+)"/.exec(read("public/library-starting.js"));
  const kt = /const val WORDS = "([^"]+)"/.exec(read("android/core/src/main/kotlin/com/musicd/mallard/client/LibraryStarting.kt"));
  assert.ok(web && kt);
  assert.equal(web[1], kt[1]);
});

test("the page: the notice while the first library is read, gone once it is", async () => {
  let s = { app: "mallard", ready: false, building: true };
  const p = await page(() => s);
  assert.equal(p.added.length, 1, "shown");
  assert.equal(p.added[0].textContent, p.words);
  s = { app: "mallard", ready: true, building: false };
  /** @type {Function} */ (p.timers.shift())(); await p.settle();
  assert.equal(p.added.length, 0, "gone");
  assert.equal(p.timers.length, 0, "and not asked again");
});

test("the page: nothing when ready, when not reading, or from a Mallard server", async () => {
  for (const s of [{ app: "mallard", ready: true, building: false }, { app: "mallard", ready: false, building: false }, { app: "musicd-lms-remote", paired: true }]) {
    const p = await page(() => s);
    assert.deepEqual([p.added.length, p.timers.length], [0, 0], JSON.stringify(s));
  }
});

test("the plugin says building beside ready, and both apps place the notice", () => {
  assert.match(read("lms-plugin/MallardHelper/Api.pm"), /building => \(!\$ix && Plugins::MallardHelper::Index::building\(\)\)/);
  assert.match(read("public/index.html"), /<script src="\/library-starting\.js"><\/script>/);
  assert.match(read("android/app/src/main/java/com/musicd/mallard/HomeScreen.kt"), /LibraryStartingNote\(client\)/);
});
