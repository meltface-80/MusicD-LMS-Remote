// @ts-check
// Lyrion's own settings in both apps (bug-list item 276e): the plugin's LyrionPrefs.pm sends the list, Lyrion's words and
// choices; the web app's lyrion-prefs.js and Mallard's core LyrionPrefs draw it and say the same words of their own.
"use strict";
const test = require("node:test");
const assert = require("node:assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const ROOT = path.join(__dirname, "..");
const read = (/** @type {string} */ p) => fs.readFileSync(path.join(ROOT, p), "utf8");

test("the web app's words and Mallard's are the same", () => {
  const lit = /const WORDS = (\{[\s\S]*?\n {2}\});/.exec(read("public/lyrion-prefs.js"));
  assert.ok(lit, "the web table found");
  const web = vm.runInNewContext("(" + lit[1] + ")");
  const kt = read("android/core/src/main/kotlin/com/musicd/mallard/client/LyrionPrefs.kt");
  /** @type {Record<string,string>} */ const core = {};
  for (const m of kt.matchAll(/"(\w+)" to "((?:[^"\\]|\\.)*)"/g)) core[m[1]] = m[2].replace(/\\(.)/g, "$1");
  assert.ok(Object.keys(core).length >= 5, "the Kotlin table found");
  assert.deepStrictEqual(core, JSON.parse(JSON.stringify(web)));
});

test("both apps ask the plugin's one route and name no setting of their own", () => {
  assert.match(read("lms-plugin/MallardHelper/ApiLyrion.pm"), /'lms\/prefs' => \\&_prefs/);
  assert.match(read("lms-plugin/MallardHelper/ApiLyrion.pm"), /'lms\/prefs' => \\&_setPrefs/);
  for (const f of ["public/lyrion-prefs.js", "android/app/src/main/java/com/musicd/mallard/SettingsLyrionPrefs.kt"]) {
    assert.ok(!/transitionType|replayGainMode|groupdiscs|browseagelimit/.test(read(f)), `${f} carries no setting's name`);
  }
  assert.match(read("android/core/src/main/kotlin/com/musicd/mallard/client/LyrionPrefs.kt"), /const val PATH = "\/api\/lms\/prefs"/);
});

test("the web page loads it after the skin switch", () => assert.match(read("public/index.html"), /<script src="\/lyrion-skin\.js"><\/script>\s*<script src="\/lyrion-prefs\.js"><\/script>/));
