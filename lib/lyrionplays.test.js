"use strict";
// Plays from Lyrion's own history (item 291): the plugin adds, beside its play log, one row per album standing for the
// plays Lyrion counted and the log didn't ({ lyrion: 1, n, ts }, LyrionHistory.pm). The play stats count such a row n
// times, and Smart Picks takes one of 4 track plays or more as one album play. Both twins decide the same.
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const os = require("os");
const path = require("path");
const { execFileSync } = require("child_process");
const { makePlaysLog } = require("./plays");
const { createSeedInput } = require("./smartlisten");
const search = require("./search");

const DAY = 86400000;
const NOW = 1765000000000;
const ROWS = [
  { ts: NOW - 3 * DAY, album: "Kid A", artist: "Radiohead", track: "Idioteque" },
  { ts: NOW - DAY, album: "Kid A", artist: "Radiohead", track: "", duration: 0, lyrion: 1, n: 6 },
  { ts: NOW - 9 * DAY, album: "Blue", artist: "Joni Mitchell", track: "", duration: 0, lyrion: 1, n: 3 },
  { ts: NOW - 2 * DAY, album: "Mine", artist: "Me", track: "", duration: 0, lyrion: 1, n: 0 },
];

/** The plugin's answers to [calls] ({ module, fn, args }): lms-plugin/test/parity.pl runs the twins. */
function perl(/** @type {any[]} */ calls) {
  const out = execFileSync("perl", [path.join(__dirname, "..", "lms-plugin", "test", "parity.pl")], { input: JSON.stringify(calls), maxBuffer: 64 << 20 });
  return JSON.parse(out.toString("utf8"));
}

function statsOf(/** @type {any[]} */ rows) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "lyrionplays-"));
  try {
    const file = path.join(dir, "plays.json");
    fs.writeFileSync(file, JSON.stringify(rows));
    return Object.fromEntries(makePlaysLog(file).getPlayStats());
  } finally { fs.rmSync(dir, { recursive: true, force: true }); }
}

test("a row of Lyrion's plays counts n times, a row of the log once", () => {
  const s = statsOf(ROWS);
  assert.deepEqual(s["kid a"], { count: 7, lastTs: NOW - DAY });
  assert.deepEqual(s.blue, { count: 3, lastTs: NOW - 9 * DAY });
  assert.deepEqual(s.mine, { count: 0, lastTs: NOW - 2 * DAY });
  assert.deepEqual(perl([{ module: "Views", fn: "playStats", args: [ROWS] }])[0], s, "Views.pm playStats");
});

test("Smart Picks: Lyrion's album of 4 track plays or more is one album play; its rows are never sittings", () => {
  const RECORDS = [{ id: "1", title: "Kid A", subtitle: "Radiohead" }, { id: "2", title: "Blue", subtitle: "Joni Mitchell" }, { id: "3", title: "Mine", subtitle: "Me" }];
  const input = createSeedInput({ records: () => RECORDS, rows: () => ROWS, split: search.splitArtistNames, canon: search.artistKey, now: () => NOW }).input();
  assert.deepEqual(input.albumPlays.map((p) => p.ts), [NOW - DAY], "Kid A (6) only: Blue's 3 and Mine's 0 are short of an album");
  assert.equal(input.trackPlays.length, 1, "the log's one Idioteque");
  const plain = (/** @type {any} */ v) => JSON.parse(JSON.stringify(v));
  assert.deepEqual(plain(perl([{ module: "SmartListen", fn: "_input", args: [RECORDS, ROWS] }])[0]), plain(input), "SmartListen.pm");
});
