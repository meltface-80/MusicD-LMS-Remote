// @ts-check
// Mallard as one of Lyrion's skins, as Material is (bug-list item 276): the plugin's HTML/Mallard folder is a skin
// Lyrion lists, its index is the app's own page, Lyrion's other pages come from Default in Mallard's look; the apps open
// Lyrion's pages through it and never name Material's; both apps' switch says the same words.
"use strict";
const test = require("node:test");
const assert = require("node:assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const ROOT = path.join(__dirname, "..");
const SKIN = path.join(ROOT, "lms-plugin", "MallardHelper", "HTML", "Mallard");
const read = (/** @type {string} */ p) => fs.readFileSync(path.join(ROOT, p), "utf8");

test("the skin folder: a skin Lyrion lists by the string MALLARD_SKIN, Default its parent", () => {
  assert.match(read("lms-plugin/MallardHelper/strings.txt"), /^MALLARD_SKIN\n\tEN\tMallard\n/m);
  assert.match(fs.readFileSync(path.join(SKIN, "skinconfig.yml"), "utf8"), /skinparents:\n - Default\n/);
});

test("its index is the app's own page, told its home is the skin's root", () => {
  const tpl = fs.readFileSync(path.join(SKIN, "index.html"), "utf8");
  assert.match(tpl, /INSERT 'mallard-app\.html'/);
  assert.match(tpl, /meta name="mallard-home" content="' _ webroot _ '"/);
  assert.strictEqual(fs.readFileSync(path.join(SKIN, "mallard-app.html"), "utf8"), read("public/index.html"), "mallard-app.html is the app's page itself");
  assert.strictEqual(read("public/index.html").split("<head>").length, 2, "one <head> for the template to find");
  assert.ok(!/\[%|%\]/.test(read("public/index.html")), "the app's page holds nothing Lyrion's templates would read");
});

test("Lyrion's own pages under the skin wear Mallard's look, not Lyrion's base sheets", () => {
  for (const f of ["slimserver.css", "mobile.css"]) assert.ok(!/[{}]/.test(fs.readFileSync(path.join(SKIN, f), "utf8")), `${f} has no rules`);
  const skin = fs.readFileSync(path.join(SKIN, "skin.css"), "utf8");
  assert.match(skin, /@import url\("\/lms-embed-fix\.css"\)/);
  assert.match(skin, /@import url\("\/lms-embed\.css"\)/);
});

test("the apps never name Material's pages", () => {
  for (const f of ["public/lms-embed-fix.js", "public/lyrion-skin.js", "android/app/src/main/java/com/musicd/mallard/LmsSettingsLink.kt",
    "android/core/src/main/kotlin/com/musicd/mallard/client/LmsEmbed.kt", "lms-plugin/MallardHelper/ApiLyrion.pm"]) {
    assert.ok(!/\/material\b|MaterialSkin/.test(read(f)), `${f} names no Material page`);
  }
  assert.match(read("public/lms-embed-fix.js"), /\(\?:Mallard\|settings\|plugins\|Default\|DarkLogic\)/);
});

test("the web app's switch and Mallard's say the same words", () => {
  const lit = /const WORDS = (\{[\s\S]*?\n {2}\});/.exec(read("public/lyrion-skin.js"));
  assert.ok(lit, "the web table found");
  const web = vm.runInNewContext("(" + lit[1] + ")");
  assert.ok(web && web.label, "the web table read");
  const kt = read("android/core/src/main/kotlin/com/musicd/mallard/client/LyrionSkin.kt");
  /** @type {Record<string,string>} */ const core = {};
  for (const m of kt.matchAll(/"(\w+)" to "((?:[^"\\]|\\.)*)"/g)) core[m[1]] = m[2].replace(/\\(.)/g, "$1");
  assert.deepStrictEqual(core, JSON.parse(JSON.stringify(web)));
});

test("the web page loads the switch", () => assert.match(read("public/index.html"), /<script src="\/lyrion-skin\.js"><\/script>/));
