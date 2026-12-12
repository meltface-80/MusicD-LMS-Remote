"use strict";
// Singles on Home (owner, 12 Dec, bug-list item 286): the plugin leaves Lyrion's singles out of Home's rows and the random
// walls (lms-plugin/test/homesingles.t holds that); here, both apps ask for it the same way and say the same words —
// the page's home-singles.js and Settings → Home Screen, Mallard's core HomeSingles (HomeSinglesTest) and SettingsHome.
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const path = require("path");

const root = path.join(__dirname, "..");
const read = (/** @type {string[]} */ ...p) => fs.readFileSync(path.join(root, ...p), "utf8");
const kt = read("android", "core", "src", "main", "kotlin", "com", "musicd", "mallard", "client", "HomeSingles.kt");
const ktWord = (/** @type {RegExp} */ re) => { const m = re.exec(kt); assert.ok(m, String(re)); return m[1]; };

test("the page's switch says what Mallard's says, off until switched on", () => {
  const html = read("public", "index.html");
  const web = /<span class="settings-label">([^<]*)<\/span>\s*<label class="switch">\s*<input type="checkbox" id="home-singles-toggle"([^>]*)>[\s\S]*?<div class="settings-note">([^<]*)</.exec(html);
  assert.ok(web, "the switch in Settings → Home Screen");
  assert.equal(web[1], ktWord(/const val NAME = "([^"]*)"/));
  assert.equal(web[3], ktWord(/const val NOTE = "([^"]*)"/));
  assert.doesNotMatch(web[2], /checked/, "off until switched on");
  const pane = html.slice(html.indexOf('data-pane="homescreen"', html.indexOf("settings-view settings-pane")), html.indexOf("<!-- Smart Picks -->"));
  assert.ok(pane.includes('id="home-singles-toggle"'), "in the Home Screen pane");
  assert.match(html, /<script src="\/home-singles\.js"><\/script>/);
});

test("a change: the same words, the plugin's own setting, Home read again", () => {
  const js = read("public", "home-singles.js");
  const [on, off] = [ktWord(/if \(show\) "([^"]*)"/), ktWord(/else "([^"]*)"/)];
  assert.ok(js.includes(`j.show ? "${on}" : "${off}"`), "the page's words");
  assert.match(js, /fetch\("\/api\/settings\/home-singles", \{ method: "POST"[\s\S]*?JSON\.stringify\(\{ show: want \}\)/);
  assert.match(js, /window\.__homeStale\(\)/);
  assert.match(read("public", "app.js"), /window\.__homeStale = \(\) => \{ homeRowsLoadedAt = 0; homeLibraryStale = true; \}/);
  const settings = read("android", "app", "src", "main", "java", "com", "musicd", "mallard", "SettingsHome.kt");
  assert.match(settings, /saveSetting\(scope, context, client, "home-singles", JSONObject\(\)\.put\("show", singles\), HomeSingles\.said\(singles\)[^\n]*HomeKept\.stale\(\)/);
  assert.match(settings, /readSetting\(client, "home-singles"\)/);
});

test("Home's Library row asks as Home (home=1) in both apps; the Library wall doesn't", () => {
  const app = read("public", "app.js");
  assert.match(app, /fetch\("\/api\/library\/albums\?offset=0&count=30&home=1&" \+ homeLibraryFor/);
  assert.equal((app.match(/&home=1&/g) || []).length, 1, "only the Home row");
  assert.match(read("android", "app", "src", "main", "java", "com", "musicd", "mallard", "HomeRows.kt"), /plainRow\("library", lib\) \{ it\.albums\(0, 30, com\.musicd\.mallard\.client\.HomeSingles\.rowQuery\(order\)\)/);
  assert.match(kt, /"home=1&\$order"/);
});
