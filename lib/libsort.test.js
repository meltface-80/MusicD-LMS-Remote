"use strict";
// THE LIBRARY'S SORT BY SEVERAL KEYS in the apps (bug-list item 273): public/lib-sort.js's rules = Mallard's core
// LibrarySort (LibrarySortTest.kt runs these same cases), and the server's own reading (lib/sortkeys.js) agrees.
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const path = require("path");
const S = require("../public/lib-sort");
const { sortKeys, sortText } = require("./sortkeys");

const IDS = ["album", "artist", "genre", "year", "released", "added", "plays", "lastplayed", "random"];
const NAMES = { album: "Album name", artist: "Artist", genre: "Genre", year: "Release year", released: "Release date", added: "Date added",
  plays: "Most played", lastplayed: "Last played", random: "Random" };

test("a saved sort made clean as the server reads it: one key unchanged, several in order, each once, four at most", () => {
  const CASES = [[undefined, undefined, "album", "asc"], ["year", "desc", "year", "desc"], ["nope", "desc", "album", "desc"],
    ["artist,released", "asc,desc", "artist,released", "asc,desc"], ["artist,released", "desc", "artist,released", "desc,asc"],
    ["artist,artist,year", "desc,asc,desc", "artist,year", "desc,desc"], ["album,artist,year,genre,random", "", "album,artist,year,genre", "asc,asc,asc,asc"],
    ["random,artist", "asc,desc", "random,artist", "asc,desc"]];
  for (const [sort, dir, s, d] of CASES) {
    assert.deepEqual(S.clean(sort, dir, IDS), { sort: s, dir: d }, String(sort));
    assert.deepEqual(S.clean(sort, dir, IDS), sortText(sortKeys(sort, dir, new Set(IDS))), "the server reads it alike: " + sort);
  }
});

test("the Sort pill: one key's name, several keys each with its way (Random none)", () => {
  assert.equal(S.label("year", "desc", NAMES), "Release year");
  assert.equal(S.label("artist,released", "asc,desc", NAMES), "Artist ↑, Release date ↓");
  assert.equal(S.label("random,artist", "asc,desc", NAMES), "Random, Artist ↓");
  assert.equal(S.many("artist,released"), true);
  assert.equal(S.many("artist"), false);
  assert.equal(S.has("artist,random", "random"), true, "a random key anywhere wants a seed");
  assert.equal(S.has("album", "random"), false);
});

test("holding, tapping and taking out keys while sorting by several", () => {
  assert.deepEqual(S.start("released", "desc"), { sort: "released", dir: "desc" }, "held: that key alone");
  assert.deepEqual(S.tap("artist", "asc", "released", "desc", IDS), { sort: "artist,released", dir: "asc,desc" }, "another: added last, its own way");
  assert.deepEqual(S.tap("artist,released", "asc,desc", "artist", "asc", IDS), { sort: "artist,released", dir: "desc,desc" }, "a chosen one: reversed");
  assert.deepEqual(S.tap("artist,random", "asc,asc", "random", "asc", IDS), { sort: "artist,random", dir: "asc,asc" }, "Random: as it was (reshuffled by the caller)");
  assert.deepEqual(S.tap("album,artist,year,genre", "asc,asc,desc,asc", "plays", "desc", IDS), { sort: "album,artist,year,genre", dir: "asc,asc,desc,asc" }, "four at most");
  assert.deepEqual(S.drop("artist,released", "asc,desc", "artist", IDS), { sort: "released", dir: "desc" }, "held a chosen one: taken out");
  assert.deepEqual(S.drop("released", "desc", "released", IDS), { sort: "released", dir: "desc" }, "the only one stays");
});

test("the page loads the rules before app.js, which reads them as it starts", () => {
  const html = fs.readFileSync(path.join(__dirname, "..", "public", "index.html"), "utf8");
  const a = html.indexOf('<script src="/lib-sort.js"></script>'), b = html.indexOf('<script src="/app.js"></script>');
  assert.ok(a > 0 && a < b);
});
