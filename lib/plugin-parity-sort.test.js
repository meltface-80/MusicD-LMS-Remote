"use strict";
// THE LIBRARY'S SORT BY SEVERAL KEYS (bug-list item 273), held alike in the server and the plugin: the keys read from `sort`
// and `dir` (lib/sortkeys.js = SortKeys.pm), the wall ordered by them (libraryview.js byKeys = Views.pm byKeys) and a saved
// view's sort kept (liveplaylists.js sanitizeView = LivePlaylists.pm). lms-plugin/test/parity.pl runs the Perl side.
const test = require("node:test");
const assert = require("node:assert/strict");
const path = require("path");
const fs = require("fs"), os = require("os");
const { execFileSync } = require("child_process");
const { sortKeys, sortText } = require("./sortkeys");
const LV = require("./libraryview");

/** The plugin's answers to [calls] ({ module, fn, args }). */
function perl(calls) {
  const out = execFileSync("perl", [path.join(__dirname, "..", "lms-plugin", "test", "parity.pl")], { input: JSON.stringify(calls), maxBuffer: 64 << 20 });
  return JSON.parse(out.toString("utf8"));
}

const VALID = [...LV.LIB_SORTS];
const KEYS = [[undefined, undefined], ["year", "desc"], ["nonsense", "desc"], ["artist,released", "asc,desc"], ["artist,released", "desc"],
  ["artist,artist,year", "desc,asc,desc"], ["nope,year,album", "asc,desc,desc"], ["a,b,c,d,e", ""], ["artist,year,genre,added,plays,random", "desc,desc,desc,desc,desc,desc"],
  [["artist", "released"], ["asc", "desc"]], [["artist,year", "released"], ["desc,asc", "desc"]], ["", "desc"], [",year", ",desc"], ["year,", "desc,"], ["random,artist", "asc,asc"]];

test("the keys read the same: one key as it always was, several in order, each once, four at most", () => {
  const want = KEYS.map(([s, d]) => Object.values(sortText(sortKeys(s, d, new Set(VALID)))));
  assert.deepEqual(perl(KEYS.map(([s, d]) => ({ module: "SortKeys", fn: "_text", args: [s, d, VALID] }))), want);
  assert.deepEqual(want[1], ["year", "desc"], "one key: unchanged");
  assert.deepEqual(want[2], ["album", "desc"], "none valid: album, the first direction");
  assert.deepEqual(want[3], ["artist,released", "asc,desc"], "several, each its own way");
  assert.deepEqual(want[5], ["artist,year", "desc,desc"], "each once: the second artist's place (asc) skipped, year keeps its own (desc)");
  assert.deepEqual(want[8][0].split(",").length, 4, "four at most");
});

test("the wall ordered by several keys reads the same in both, and as the owner asked: artist, then release date", () => {
  const search = require("./search");
  const { makeAlbumVersions } = require("./albumversions");
  const { bareTitle } = require("./qobuzlibrary");
  const { baseOf } = require("./discography");
  const NOW = Date.UTC(2026, 11, 6, 12), DAY = 86400;
  let n = 0;
  const row = (/** @type {string} */ title, /** @type {string} */ artist, /** @type {any} */ year, extra = {}) => ({ id: String(700 + n), offset: n++, title, subtitle: artist, year, coverId: "c" + n, ...extra });
  const ROWS = [row("OK Computer", "Radiohead", 1997, { released: "1997-05-21", genre: "Rock", addedAt: NOW / 1000 - 5 * DAY }),
    row("Kid A", "Radiohead", 2000, { released: "2000-10-02", genre: "Rock", addedAt: NOW / 1000 - 50 * DAY }),
    row("Pablo Honey", "Radiohead", 1993, { genre: "Rock" }), row("Amnesiac", "Radiohead", null, { genre: "Rock" }),
    row("Homogenic", "Björk", 1997, { released: "1997-09", genre: "Électronique", addedAt: NOW / 1000 - 2 * DAY }), row("Post", "Björk", 1995, { genre: "Électronique" }),
    row("Debut", "Björk", 1993, { released: "1993-07-05", genre: "electronic" }), row("Mezzanine", "Massive Attack", 1998, { genre: "Trip-Hop" }),
    row("Blue Lines", "Massive Attack", 1991, { genre: "Trip-Hop", addedAt: NOW / 1000 - 1 * DAY }), row("Greatest Hits", "Queen", 1981, { genre: "Rock" }), row("Greatest Hits", "ABBA", 1992, { genre: "Pop" })];
  const index = search.makeIndex(); search.loadRecords(index, ROWS);
  for (const r of index.records) { const src = /** @type {any} */ (ROWS[r.offset]); for (const k of ["addedAt", "genre", "released"]) if (src[k] !== undefined) /** @type {any} */ (r)[k] = src[k]; }
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "parity-sort-"));
  makeAlbumVersions({ dataDir: dir, artistKey: search.artistKey, normalize: search.normalize, baseOf: (t) => baseOf(t, bareTitle), log: { warn() {} } }).apply(index);
  const PLAYS = [{ ts: NOW - 5 * 864e5, album: "Kid A" }, { ts: NOW - 4 * 864e5, album: "Kid A" }, { ts: NOW - 2 * 864e5, album: "Debut" }];
  fs.writeFileSync(path.join(dir, "plays.json"), JSON.stringify(PLAYS));
  const plays = require("./plays").makePlaysLog(path.join(dir, "plays.json"));
  const lv = LV.makeLibraryView({ index: () => index, plays: () => plays, labelName: () => null, now: () => NOW, tags: () => [] });
  const QUERIES = [{ sort: "artist,released" }, { sort: "artist,released", dir: "asc,desc" }, { sort: "artist,released", dir: "desc,desc" }, { sort: "artist,year", dir: "asc,desc" },
    { sort: "genre,added", dir: "asc,desc" }, { sort: "year,album", dir: "desc,asc" }, { sort: "artist,random", seed: "9" }, { sort: "random,album", seed: "3" },
    { sort: "plays,lastplayed,album", dir: "desc,desc,asc" }, { sort: ["artist", "released"], dir: ["asc", "desc"] }, { sort: "artist,released", genre: "Rock" }, { sort: "artist,released", prefix: "b" }];
  const want = QUERIES.map((q) => lv.libraryView(q).map(LV.albumOut));
  assert.deepEqual(perl(QUERIES.map((q) => ({ module: "Views", fn: "_wall", args: [index.records, q, PLAYS, NOW, {}, {}] }))), want, "the wall");
  const names = (/** @type {any} */ q) => lv.libraryView(q).map(LV.albumOut).map((/** @type {any} */ r) => r.subtitle + " – " + r.title);
  assert.deepEqual(names({ sort: "artist,released", dir: "asc,desc" }).filter((s) => /Radiohead|Björk/.test(s)),
    ["Björk – Homogenic", "Björk – Post", "Björk – Debut", "Radiohead – Kid A", "Radiohead – OK Computer", "Radiohead – Pablo Honey", "Radiohead – Amnesiac"],
    "artist A–Z, each artist's newest release first (a year when there is no date), the undated last");
  assert.deepEqual(names({ sort: "artist,released", dir: "asc,asc" }).filter((s) => /Radiohead/.test(s)),
    ["Radiohead – Pablo Honey", "Radiohead – OK Computer", "Radiohead – Kid A", "Radiohead – Amnesiac"], "oldest first: the undated still last");
  assert.deepEqual(names({ sort: "artist" }), names({ sort: "artist", dir: "asc" }), "one key: the single sort, unchanged");
  fs.rmSync(dir, { recursive: true, force: true });
});

test("a saved view keeps its several keys, alike in both (bookmarks and Dynamic Playlists sanitise on read)", () => {
  const LP = require("./liveplaylists");
  const rules = LP.makeRules(VALID, ["any", "never", "6", "12"]);
  const VIEWS = [{ sort: "artist,released", dir: "asc,desc" }, { sort: "artist,released" }, { sort: "year", dir: "desc" }, { sort: "nope", dir: "desc" },
    { sort: "artist,nope,random", dir: "desc,asc,asc", seed: 4 }, { sort: "a,b,c,d,e,f" }, {}];
  const want = VIEWS.map((v) => rules.sanitizeView(v));
  const DOC = { playlists: VIEWS.map((v, i) => ({ id: "p" + i, name: "P" + i, view: v, limit: 100, order: "album", at: 1 })) };
  assert.deepEqual(perl([{ module: "LivePlaylists", fn: "_rows", args: [DOC, 42] }])[0].map((/** @type {any} */ r) => r.view), want);
  assert.equal(want[0].sort + " " + want[0].dir, "artist,released asc,desc");
  assert.equal(want[1].dir, "asc,asc", "a missing direction: ascending");
  assert.equal(want[4].sort + " " + want[4].dir, "artist,random desc,asc", "the invalid left out, each keeping its own direction");
});
