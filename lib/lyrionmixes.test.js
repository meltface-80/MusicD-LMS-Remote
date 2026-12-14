"use strict";
// LYRION'S OWN MIXES (bug-list item 297): the page (public/lyrion-mixes.js) and Mallard (core Mixes.kt, LyrionMixes.kt) say
// the same about Random Mix and the Dynamic Playlists plugin; the plugin's routes are held by lms-plugin/test/mixes.t.
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const read = (f) => fs.readFileSync(path.join(__dirname, "..", f), "utf8");

/** The page's words, its module run with a body to hang on and nothing else. */
function pageWords() {
  /** @type {any} */ const win = {};
  const doc = { getElementById: () => ({}), createElement: () => ({}) };
  vm.runInNewContext(read("public/lyrion-mixes.js"), { window: win, document: doc, MutationObserver: function () { return { observe() {} }; } });
  return win.__mixWords;
}

test("both apps name the mixes in the same words (item 297)", () => {
  const W = pageWords();
  const kt = read("android/core/src/main/kotlin/com/musicd/mallard/client/Mixes.kt");
  const konst = (/** @type {string} */ name) => { const m = kt.match(new RegExp("const val " + name + " = \"([^\"]+)\"")); assert.ok(m, name); return m[1]; };
  assert.equal(W.head, konst("HEAD"));
  assert.equal(W.random, konst("RANDOM"));
  assert.equal(W.randomNote, konst("RANDOM_NOTE"));
  assert.equal(W.dynamic, konst("DYNAMIC"));
  assert.equal(W.stop, konst("STOP"));
  assert.equal(W.stopped, konst("STOPPED"));
  assert.equal(W.more(1), "1 more asks for choices first: start it from Lyrion.");
  assert.equal(W.more(3), "3 more ask for choices first: start them from Lyrion.");
  assert.match(kt, /fun more\(n: Int\) = "\$n " \+ \(if \(n == 1\) "more asks" else "more ask"\) \+ " for choices first: start " \+ \(if \(n == 1\) "it" else "them"\) \+ " from Lyrion\."/);
  assert.equal(W.playing("Rainy day"), "Playing Rainy day");
});

test("the page and Mallard put the section on the Dynamic Playlists screen (item 297)", () => {
  assert.match(read("public/index.html"), /<script src="\/lyrion-mixes\.js"><\/script>/);
  assert.match(read("public/index.html"), /<link rel="stylesheet" href="\/lyrion-mixes\.css">/);
  assert.match(read("android/app/src/main/java/com/musicd/mallard/LivePlaylistsScreen.kt"), /item \{ LyrionMixes\(zone, client\) \}/);
});
