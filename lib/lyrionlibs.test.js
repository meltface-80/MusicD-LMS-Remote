"use strict";
// LYRION'S OWN LIBRARY VIEWS IN FOCUS (bug-list item 295): the facet `lib` lists the views an album is in (a merged set: any
// part's), Focus's other choices layer on it, and the plugin (Views.pm, over LyrionLibraries.pm's reading of Lyrion's
// library_album) and lib/libraryview.js agree. Every list of facets names it; both apps say the same about it.
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const path = require("path");
const { execFileSync } = require("child_process");
const { makeLibraryView } = require("./libraryview");

const read = (f) => fs.readFileSync(path.join(__dirname, "..", f), "utf8");
/** The plugin's answers to [calls] ({ module, fn, args }). */
function perl(calls) {
  const out = execFileSync("perl", [path.join(__dirname, "..", "lms-plugin", "test", "parity.pl")], { input: JSON.stringify(calls), maxBuffer: 64 << 20 });
  return JSON.parse(out.toString("utf8"));
}

const rec = (offset, id, title, extra) => ({ offset, id, title, artist: "A", subtitle: "A", sortTitle: title.toLowerCase(), sortArtist: "a",
  nTitle: title.toLowerCase(), nArtist: "a", year: 1990 + offset, genre: offset % 2 ? "Jazz" : "Rock", genres: [offset % 2 ? "Jazz" : "Rock"], ...extra });
const RECORDS = [rec(0, 10, "Alpha"), rec(1, 11, "Beta"), rec(2, 12, "Gamma", { partIds: [12, 13] }), rec(3, 14, "Delta"), rec(4, 15, "Epsilon")];
const LIBS = { of: { 10: ["aaaa1111"], 11: ["aaaa1111", "bbbb2222"], 13: ["bbbb2222"], 15: ["cccc3333"] },
  names: { aaaa1111: "Jazz shelf", bbbb2222: "Vinyl rips", cccc3333: "Kids" } };
const NOW = Date.UTC(2026, 11, 14);
const QUERIES = [{ sort: "album", lib: ["aaaa1111"] }, { sort: "album", lib: ["bbbb2222"], genre: ["Jazz"] }, { sort: "year", dir: "desc", lib: ["!aaaa1111"] },
  { sort: "album", lib: ["bbbb2222", "cccc3333"] }, { sort: "album" }];

function lvOf(libs) {
  const index = { records: RECORDS, shown: RECORDS, builtAt: 1 };
  const plays = { getPlayedTitlesSince: () => new Set(), getPlayStats: () => new Map() };   // no plays (the Perl side's [])
  return makeLibraryView({ index: () => index, plays: () => plays, labelName: () => null, now: () => NOW, libs: libs ? () => libs : undefined, libsRev: () => "1" });
}

test("a Lyrion view filters the wall, Focus's choices on top of it, the same in the plugin (item 295)", () => {
  const lv = lvOf(LIBS);
  const js = QUERIES.map((q) => lv.libraryView(q).map((r) => r.title));
  assert.deepEqual(js, [["Alpha", "Beta"], ["Beta"], ["Epsilon", "Delta", "Gamma"], ["Beta", "Epsilon", "Gamma"], ["Alpha", "Beta", "Delta", "Epsilon", "Gamma"]]);
  const pl = perl(QUERIES.map((q) => ({ module: "Views", fn: "_wall", args: [RECORDS, q, [], NOW, null, null, LIBS] })));
  assert.deepEqual(pl.map((w) => w.map((a) => a.title)), js, "the plugin's walls");
});

test("Focus lists the views by name and count, first, and none where Lyrion has none (item 295)", () => {
  const js = JSON.parse(JSON.stringify(lvOf(LIBS).facets()));
  const lib = js.facets[0];
  assert.equal(lib.id, "lib", "first: Focus layers on it");
  assert.deepEqual(lib.values, [{ value: "aaaa1111", label: "Jazz shelf", count: 2 }, { value: "bbbb2222", label: "Vinyl rips", count: 2 }, { value: "cccc3333", label: "Kids", count: 1 }]);
  assert.equal(lib.covered, 4, "Delta is in none");
  assert.deepEqual(perl([{ module: "Views", fn: "_facets", args: [RECORDS, [], NOW, null, null, LIBS] }])[0], js, "the plugin's facets");
  const none = JSON.parse(JSON.stringify(lvOf(null).facets())).facets[0];
  assert.deepEqual([none.id, none.values, none.covered], ["lib", [], 0]);
  assert.deepEqual(perl([{ module: "Views", fn: "_facets", args: [RECORDS, [], NOW, null, null, null] }])[0].facets[0], none, "none in the plugin");
});

test("every list of facets names lib, and both apps say the same about it (item 295)", () => {
  const LISTS = [["lib/liveplaylists.js", /FACET_IDS\s*=\s*\[([^\]]*)\]/], ["public/app.js", /LIB_FACET_IDS\s*=\s*\[([^\]]*)\]/],
    ["lms-plugin/MallardHelper/LivePlaylists.pm", /@FACET_IDS\s*=\s*qw\(([^)]*)\)/], ["lms-plugin/MallardHelper/LyrionViews.pm", /@FACETS\s*=\s*qw\(([^)]*)\)/],
    ["android/core/src/main/kotlin/com/musicd/mallard/client/LibraryView.kt", /FACET_IDS\s*=\s*listOf\(([^)]*)\)/]];
  for (const [f, re] of LISTS) {
    const m = read(f).match(re);
    assert.ok(m && m[1].split(/[\s,"]+/).includes("lib"), f + " names lib");
  }
  const web = read("public/app.js").match(/\blib: "([^"]+)"/);
  const app = read("android/app/src/main/java/com/musicd/mallard/LibrarySheets.kt").match(/"lib" to "([^"]+)"/);
  assert.ok(web && app, "a note in each");
  assert.equal(JSON.parse('"' + web[1] + '"'), app[1]);
  assert.match(app[1], /Bookmark: /, "how to make one from a Focus");
  const { sanitizeView } = require("./liveplaylists").makeRules(["album"], ["any"]);
  assert.deepEqual(sanitizeView({ lib: ["aaaa1111", "!bbbb2222"] }).lib, ["aaaa1111", "!bbbb2222"], "a Dynamic Playlist keeps it");
});
