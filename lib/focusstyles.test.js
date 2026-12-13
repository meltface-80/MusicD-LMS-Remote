// @ts-check
// The Library's Focus has a STYLE facet (item 287: "genres and styles … LMS really does not handle it well"): Discogs'
// styles, looked up by the plugin in the background (OnlineGenres.pm) and carried on each record as `styles`; counted
// right after Genre, an album with none in none; a style chosen (or left out) narrows the wall. The server
// (lib/libraryview.js) and the plugin (Views.pm) agree, Live Playlists keep the rule, every FACET_IDS list has it and
// the two apps say the same about where styles come from.
const test = require("node:test");
const assert = require("node:assert/strict");
const path = require("path");
const fs = require("fs");
const os = require("os");
const { execFileSync } = require("child_process");
const search = require("./search");
const LV = require("./libraryview");

const ROOT = path.join(__dirname, "..");
const read = (/** @type {string} */ f) => fs.readFileSync(path.join(ROOT, f), "utf8");
/** @param {any[]} calls */
const perl = (calls) => JSON.parse(execFileSync("perl", [path.join(ROOT, "lms-plugin", "test", "parity.pl")], { input: JSON.stringify(calls), maxBuffer: 64 << 20 }).toString());

const row = (/** @type {number} */ n, /** @type {string} */ title, /** @type {any} */ styles) => ({ id: String(800 + n), offset: n, title, subtitle: "Artist " + n, year: 1990 + n, coverId: "c" + n, styles });
const ROWS = [row(0, "Loveless", ["Shoegaze", "Noise Pop"]), row(1, "Souvlaki", ["Shoegaze", "Dream Pop"]), row(2, "Heaven or Las Vegas", ["Dream Pop"]),
  row(3, "Selected Ambient Works", ["Ambient", "IDM"]), row(4, "No Styles", null), row(5, "Empty Styles", [])];
const index = search.makeIndex(); search.loadRecords(index, ROWS);
// The styles are stamped onto the built records, as OnlineGenres::stamp does after the plugin's build.
for (const r of index.records) r.styles = /** @type {any} */ (ROWS.find((x) => x.id === r.id)).styles;
const dir = fs.mkdtempSync(path.join(os.tmpdir(), "focusstyles-"));
const plays = require("./plays").makePlaysLog(path.join(dir, "plays.json"));
test.after(() => fs.rmSync(dir, { recursive: true, force: true }));
const lv = LV.makeLibraryView({ index: () => index, plays: () => plays, labelName: () => null, now: () => 0 });

test("Style in the Focus sheet: right after Genre, most-used first, an album with none in none", () => {
  const f = lv.facets().facets;
  const style = f.find((x) => x.id === "style");
  assert.ok(style, "a Style facet");
  assert.equal(style.label, "Style");
  assert.deepEqual(style.values.slice(0, 2).map((v) => [v.value, v.count]), [["Dream Pop", 2], ["Shoegaze", 2]]);
  assert.deepEqual(style.values.map((v) => v.value).sort(), ["Ambient", "Dream Pop", "IDM", "Noise Pop", "Shoegaze"]);
  assert.equal(style.covered, 4, "the albums with no styles are in none");
  const ids = f.map((x) => x.id);
  assert.equal(ids.indexOf("style"), ids.indexOf("genre") + 1, "after Genre");
});

test("a style narrows the wall, and a style left out is left out", () => {
  assert.deepEqual(lv.libraryView({ style: "Shoegaze" }).map((r) => r.title).sort(), ["Loveless", "Souvlaki"]);
  assert.deepEqual(lv.libraryView({ style: ["Dream Pop", "!Shoegaze"] }).map((r) => r.title), ["Heaven or Las Vegas"]);
  assert.equal(lv.libraryView({ style: "!Shoegaze" }).length, ROWS.length - 2, "albums with no styles pass a leave-out");
});

test("a Live Playlist keeps a Style rule, and every list of facets names it", () => {
  const { sanitizeView } = require("./liveplaylists").makeRules([...LV.LIB_SORTS], ["any", "never", "6", "12"]);
  assert.deepEqual(sanitizeView({ style: ["Shoegaze", "!IDM"] }).style, ["Shoegaze", "!IDM"]);
  const LISTS = [
    ["public/app.js", /LIB_FACET_IDS\s*=\s*\[([^\]]*)\]/],
    ["lms-plugin/MallardHelper/LivePlaylists.pm", /@FACET_IDS\s*=\s*qw\(([^)]*)\)/],
    ["lms-plugin/MallardHelper/LyrionViews.pm", /@FACETS\s*=\s*qw\(([^)]*)\)/],
    ["android/core/src/main/kotlin/com/musicd/mallard/client/LibraryView.kt", /FACET_IDS\s*=\s*listOf\(([^)]*)\)/],
  ];
  for (const [file, re] of LISTS) {
    const m = read(/** @type {string} */ (file)).match(/** @type {RegExp} */ (re));
    assert.ok(m, file + " has its list");
    const ids = m[1].split(/[\s,"]+/).filter(Boolean);
    assert.equal(ids.indexOf("style"), ids.indexOf("genre") + 1, file + " names style after genre");
  }
});

test("both apps say where styles come from, in the same words", () => {
  const web = read("public/app.js").match(/\bstyle: "([^"]+)"/);
  const app = read("android/app/src/main/java/com/musicd/mallard/LibrarySheets.kt").match(/"style" to "([^"]+)"/);
  assert.ok(web && app, "a note in each");
  assert.equal(web[1], app[1]);
  assert.match(web[1], /Discogs/);
});

test("the plugin lists and narrows by style as the server does", () => {
  const PLAYS = /** @type {any[]} */ ([]);
  const [facets] = perl([{ module: "Views", fn: "_facets", args: [index.records, PLAYS, 0, {}, {}] }]);
  const js = JSON.parse(JSON.stringify(lv.facets()));
  assert.deepEqual(facets.facets.find((/** @type {any} */ f) => f.id === "style"), js.facets.find((/** @type {any} */ f) => f.id === "style"));
  const QUERIES = [{ style: "Shoegaze" }, { style: ["Dream Pop", "!Shoegaze"] }, { style: "!Shoegaze", sort: "year" }];
  assert.deepEqual(perl(QUERIES.map((q) => ({ module: "Views", fn: "_wall", args: [index.records, q, PLAYS, 0, {}, {}] }))),
    QUERIES.map((q) => lv.libraryView(q).map(LV.albumOut)));
  const [view] = perl([{ module: "LivePlaylists", fn: "sanitizeView", args: [{ style: ["Shoegaze", "!IDM"] }] }]);
  assert.deepEqual(view.style, ["Shoegaze", "!IDM"], "the plugin's Live Playlists keep it too");
});
