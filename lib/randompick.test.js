"use strict";
// Random Album offers the album it chose (bug-list item 10): the page's random-pick.js and Mallard's RandomPickDialog
// choose the same way (an album not played for six months, else any: core LibraryClient.pickUnheard) and offer the same
// three choices, each sent to /api/play by the album's offset.
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const path = require("path");

const ROOT = path.join(__dirname, "..");
const read = (/** @type {string} */ f) => fs.readFileSync(path.join(ROOT, f), "utf8");
const web = read("public/random-pick.js");
const kt = read("android/core/src/main/kotlin/com/musicd/mallard/client/LibraryClient.kt");
const dialog = read("android/app/src/main/java/com/musicd/mallard/RandomPickDialog.kt");

test("the page chooses as Mallard does: unplayed first, then any", () => {
  const urls = (/** @type {string} */ s) => [...s.matchAll(/"(\/api\/(?:home\/unplayed|random-albums)\?[^"]+)"/g)].map((m) => m[1]);
  assert.deepEqual(urls(web), urls(/fun pickUnheard[\s\S]*?\n {4}\}/.exec(kt)?.[0] || ""));
  assert.equal(urls(web).length, 2);
});

test("the same three choices, sent by offset to /api/play", () => {
  const kinds = (/** @type {string} */ s, /** @type {RegExp} */ re) => [...new Set([...s.matchAll(re)].map((m) => m[1]))];
  assert.deepEqual(kinds(web, /data-kind="(\w+)"/g), ["play_now", "play_next", "queue"]);
  assert.deepEqual(kinds(dialog, /send\("(\w+)"\)/g), ["play_now", "play_next", "queue"]);
  assert.match(web, /fetch\("\/api\/play", \{[\s\S]*?offset: album\.offset, zone_or_output_id: zone, kind \}\)/);
});

test("it replaces the tile's play-at-once and is on the page", () => {
  assert.match(web, /window\.__playUnheard = playUnheard;/);
  const html = read("public/index.html");
  assert.ok(html.indexOf('<script src="/random-pick.js">') > html.indexOf('<script src="/app.js">'), "after app.js");
  assert.match(html, /<link rel="stylesheet" href="\/random-pick\.css">/);
});
