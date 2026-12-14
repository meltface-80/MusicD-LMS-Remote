"use strict";
// Albums and Appearances by Lyrion's roles (item 293): Lyrion files an album under an artist's Albums when they are its
// album artist, or an artist with no other album artist on it (Releases.pm); every other role is an Appearance. Mallard
// used to decide from the album's artist STRING alone, so "Metheny / Mehldau" (album artists Pat Metheny AND Brad
// Mehldau, Lyrion's albums row naming Pat Metheny) was Metheny's album and only Mehldau's Appearance.
const test = require("node:test");
const assert = require("node:assert/strict");
const path = require("path");
const { execFileSync } = require("child_process");
const browse = require("./browse");
const search = require("./search");

const rec = (/** @type {number} */ id, /** @type {string} */ title, /** @type {string} */ subtitle) => /** @type {any} */ (search.indexRecord({ id: String(id), offset: id, title, subtitle, year: 2006 }));
const index = (/** @type {any[]} */ rs) => ({ records: rs, shown: rs, byId: new Map(rs.map((r) => [String(r.id), r])), byOffset: new Map(rs.map((r) => [r.offset, r])) });
const out = (/** @type {any} */ r) => r.title;
const ix = index([rec(1, "Metheny Mehldau", "Pat Metheny"), rec(2, "Bright Size Life", "Pat Metheny"), rec(3, "Guest Spot", "Pat Metheny")]);

test("an album artist the albums row doesn't name: the album is theirs", () => {
  const a = browse.artistAlbums(ix, "Brad Mehldau", ["1"], out, "year", { "1": 1 });
  assert.deepEqual([a.primary, a.featured], [["Metheny Mehldau"], []]);
});

test("a track artist only: an Appearance", () => {
  const a = browse.artistAlbums(ix, "Larry Grenadier", ["1"], out, "year", { "1": 0 });
  assert.deepEqual([a.primary, a.featured], [[], ["Metheny Mehldau"]]);
});

test("Lyrion's word wins over the name; an album it didn't speak of goes by the name", () => {
  const a = browse.artistAlbums(ix, "Pat Metheny", ["1", "3"], out, "year", { "1": 1, "3": 0 });
  assert.deepEqual([a.primary.sort(), a.featured], [["Bright Size Life", "Metheny Mehldau"], ["Guest Spot"]]);
});

test("without Lyrion's roles, as before", () => {
  const a = browse.artistAlbums(ix, "Brad Mehldau", ["1"], out);
  assert.deepEqual([a.primary, a.featured], [[], ["Metheny Mehldau"]]);
});

// Owner, 14 Dec (a user's screenshot on Lyrion's forum): ABBA's page listed Black Sabbath's albums under Appears on —
// an album Lyrion didn't speak of was credited when the artist's name was anywhere INSIDE its artist line, and
// "black sabbath" holds "abba". A name in the line counts only as whole words.
const named = index([rec(1, "Paranoid", "Black Sabbath"), rec(2, "Master of Reality", "Black Sabbath"), rec(3, "Duets", "Frida & ABBA Tribute Band")]);

test("a name inside another artist's word is not a credit", () => {
  const a = browse.artistAlbums(named, "ABBA", [], out);
  assert.deepEqual([a.primary, a.featured], [[], ["Duets"]]);
});

/** The plugin's answers to [calls] ({ module, fn, args }): lms-plugin/test/parity.pl runs Browse.pm, the twin. */
function perl(/** @type {any[]} */ calls) {
  const out = execFileSync("perl", [path.join(__dirname, "..", "lms-plugin", "test", "parity.pl")], { input: JSON.stringify(calls), maxBuffer: 64 << 20 });
  return JSON.parse(out.toString("utf8"));
}

test("the plugin decides the same (Browse.pm, the twin)", () => {
  const { albumOut } = require("./libraryview");
  const strip = JSON.parse(JSON.stringify(ix.records));
  const CASES = [[{ "1": 1 }, "Brad Mehldau"], [{ "1": 0 }, "Larry Grenadier"], [{ "1": 1, "3": 0 }, "Pat Metheny"], [{ "2": 0 }, "Pat Metheny"], [{}, "Brad Mehldau"]];
  for (const [roles, artist] of CASES) {
    const ids = Object.keys(roles);
    assert.deepEqual(perl([{ module: "Browse", fn: "_artistAlbums", args: [strip, artist, ids, null, roles] }])[0],
      JSON.parse(JSON.stringify(browse.artistAlbums(ix, /** @type {string} */ (artist), ids, albumOut, undefined, /** @type {any} */ (roles)))), JSON.stringify(roles) + " " + artist);
  }
  for (const artist of ["ABBA", "Sabbath", "Black Sabbath"]) {
    assert.deepEqual(perl([{ module: "Browse", fn: "_artistAlbums", args: [JSON.parse(JSON.stringify(named.records)), artist, [], null, {}] }])[0],
      JSON.parse(JSON.stringify(browse.artistAlbums(named, artist, [], albumOut))), artist);
  }
});
