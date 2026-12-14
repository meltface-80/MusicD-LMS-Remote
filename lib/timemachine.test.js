"use strict";
// AUDIO TIME-MACHINE ON HOME (bug-list item 311): the page (public/home-timemachine.js) and Mallard (core TimeMachine.kt,
// HomeTimeMachine.kt) say the same about it; the plugin's routes are held by lms-plugin/test/timemachine.t.
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const read = (/** @type {string} */ f) => fs.readFileSync(path.join(__dirname, "..", f), "utf8");

/** The page's words, its module run with nothing to draw into. */
function pageWords() {
  /** @type {any} */ const win = {};
  const doc = { getElementById: () => null, querySelector: () => null, createElement: () => ({}) };
  vm.runInNewContext(read("public/home-timemachine.js"), { window: win, document: doc, setTimeout });
  return win.__timeMachineWords;
}

test("both apps name it in the same words (item 311)", () => {
  const W = pageWords();
  const kt = read("android/core/src/main/kotlin/com/musicd/mallard/client/TimeMachine.kt");
  const konst = (/** @type {string} */ name) => { const m = kt.match(new RegExp("const val " + name + " = \"([^\"]+)\"")); assert.ok(m, name); return m[1]; };
  assert.equal(W.head, konst("HEAD"));
  assert.equal(W.stop, konst("STOP"));
  assert.equal(W.stopNote, konst("STOP_NOTE"));
  assert.equal(W.stopped, konst("STOPPED"));
  assert.equal(W.starting("On This Day"), "Starting On This Day…");
  assert.match(kt, /fun starting\(title: String\) = "Starting \$title…"/);
  assert.equal(W.nothing("On This Day"), "Audio Time-Machine found nothing for On This Day in your library");
  assert.match(kt, /fun nothing\(title: String\) = "Audio Time-Machine found nothing for \$title in your library"/);
});

test("both apps put the row on Home, after Random albums (item 311)", () => {
  const html = read("public/index.html");
  assert.match(html, /<script src="\/home-timemachine\.js"><\/script>/);
  assert.match(html, /data-row="random"[\s\S]*?data-row="timemachine"[\s\S]*?id="home-timemachine"/);
  assert.match(read("public/app.js"), /timemachine: "Audio Time-Machine"/);
  assert.match(read("android/core/src/main/kotlin/com/musicd/mallard/client/HomeRowsSettings.kt"), /"random" to "Random albums",\s*"timemachine" to "Audio Time-Machine"/);
  assert.match(read("android/app/src/main/java/com/musicd/mallard/HomeScreen.kt"), /"timemachine" -> /);
});
