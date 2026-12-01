// @ts-check
"use strict";
/*
 * helper-pack.js — Mallard helper at its fixed public address (owner): the project's website (GitHub Pages, docs/ on
 * main) serves docs/helper/repo.xml and docs/helper/MallardHelper.zip, the same zip the server itself serves
 * (lib/lmshelper.js pack: the same files make the same bytes, so the sha1 in repo.xml holds). Run it after changing
 * lms-plugin/MallardHelper: `npm run helper:pack`. `--check` only says whether docs/helper is out of date (the test does
 * the same, so a plugin change that isn't packed fails `npm test`).
 * `--test <N> <dir>` writes the TEST channel's pair into <dir> instead: the plugin stamped <version>.<N> (helper-test.yml,
 * N its run number), its repo.xml naming the zip on the rolling `mallard-helper-test` pre-release.
 */
const fs = require("fs");
const path = require("path");
const { pack, repoXml, PUBLIC, TEST } = require("../lib/lmshelper");

const OUT = path.join(__dirname, "..", "docs", "helper");

/** What docs/helper should hold. @returns {Record<string, Buffer>} */
function wanted() {
  const p = pack();
  return { "MallardHelper.zip": p.zip, "repo.xml": Buffer.from(repoXml("", p, PUBLIC.zip)) };
}

/** The test channel's pair for build [n]: the version stamped <install.xml's>.<n>. @param {number} n */
function testBuild(n) {
  const base = pack().version, p = pack(undefined, `${base}.${n}`);
  return { version: p.version, files: { "MallardHelper.zip": p.zip, "repo.xml": Buffer.from(repoXml("", p, TEST.zip)) } };
}

/** The files in docs/helper that differ from what the plugin packs to (empty when up to date). */
function stale() {
  return Object.entries(wanted()).filter(([n, b]) => { try { return !fs.readFileSync(path.join(OUT, n)).equals(b); } catch (e) { return true; } }).map(([n]) => n);
}

if (require.main === module) {
  const t = process.argv.indexOf("--test");
  if (t > 0) {
    const n = parseInt(process.argv[t + 1], 10), out = process.argv[t + 2];
    if (!(n > 0) || !out) { console.error("usage: helper-pack.js --test <N> <dir>"); process.exit(2); }
    const b = testBuild(n);
    fs.mkdirSync(out, { recursive: true });
    for (const [name, data] of Object.entries(b.files)) fs.writeFileSync(path.join(out, name), data);
    console.log(b.version);
    process.exit(0);
  }
  if (process.argv.includes("--check")) {
    const s = stale();
    console.log(s.length ? "docs/helper is out of date: " + s.join(", ") + " — run npm run helper:pack" : "docs/helper is up to date");
    process.exit(s.length ? 1 : 0);
  }
  fs.mkdirSync(OUT, { recursive: true });
  for (const [n, b] of Object.entries(wanted())) fs.writeFileSync(path.join(OUT, n), b);
  console.log("docs/helper written: " + PUBLIC.repo);
}

module.exports = { wanted, stale, testBuild, OUT };
