"use strict";
// A release's notes as the plain text the apps show (lib/releasenotes.js, bug-list item 61), on the real v1.0.89 notes.
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const path = require("path");
const { plainNotes } = require("./releasenotes");

const changelog = fs.readFileSync(path.join(__dirname, "..", "CHANGELOG.md"), "utf8");
const v89 = (/\n## v1\.0\.89\n([\s\S]*?)\n## /.exec(changelog) || [])[1];

test("the v1.0.89 notes read as plain text: no Markdown marks, no line broken where the file wraps it", () => {
  assert.ok(v89, "CHANGELOG.md's v1.0.89 section found");
  const s = /** @type {string} */ (plainNotes(v89, 2000));
  assert.ok(!/#|\*\*|`/.test(s), "no #, ** or back-ticks: " + s.slice(0, 80));
  assert.ok(s.startsWith("What's new\n\n• Mallard helper, Mallard's own small Lyrion plugin (optional): your Qobuz and TIDAL favourites read straight from their plugins,"),
    "the heading plain, its item one line: " + s.slice(0, 160));
  assert.ok(s.includes("\n\nWhat's changed\n\n• ") && s.includes("\n\nWhat's fixed\n\n• "), "each heading after a blank line");
  assert.ok(s.endsWith("Smart Picks show on Home as soon as they are made."), "the whole of it, under 2000: " + s.slice(-60));
  for (const l of s.split("\n")) assert.ok(l === "" || l.startsWith("• ") || /^What's/.test(l), "every line a heading or an item: " + l);
});

test("over the cap: whole lines kept and … says there is more — never a word cut", () => {
  const s = /** @type {string} */ (plainNotes(v89, 600));
  assert.ok(s.length <= 600, "within the cap: " + s.length);
  assert.ok(s.endsWith("\n…"));
  const lines = s.split("\n").slice(0, -1).filter(Boolean);
  for (const l of lines) assert.ok((/** @type {string} */ (plainNotes(v89, 2000))).split("\n").includes(l), "a whole line: " + l);
});

test("links keep their words, numbered lists stay numbered, nothing is null", () => {
  assert.equal(plainNotes("See [the site](https://x.y/) and __this__.", 100), "See the site and this.");
  assert.equal(plainNotes("1. one\n   more\n2. two", 100), "1. one more\n2. two");
  assert.equal(plainNotes("  \n", 100), null);
  assert.equal(plainNotes(/** @type {any} */ (null), 100), null);
});

// The Release workflow takes a version's notes from CHANGELOG.md's "## v<version>" section (release.yml's awk). v1.6.67's
// bump renamed the intro's mention of "## Unreleased" instead of the heading, so the section had none and the release went
// out as "Mallard v1.6.67." with no notes: package.json's version always has its section (or "## Unreleased" waits above).
test("CHANGELOG.md has a section for package.json's version, as the Release workflow reads it", () => {
  const { execFileSync } = require("child_process");
  const v = JSON.parse(fs.readFileSync(path.join(__dirname, "..", "package.json"), "utf8")).version;
  const wf = fs.readFileSync(path.join(__dirname, "..", ".github/workflows/release.yml"), "utf8");
  const prog = (/awk -v h="## \$TAG" '([^']*)' CHANGELOG\.md/.exec(wf) || [])[1];
  assert.ok(prog, "release.yml's notes awk found");
  const notes = execFileSync("awk", ["-v", "h=## v" + v, prog, path.join(__dirname, "..", "CHANGELOG.md")], { encoding: "utf8" });
  assert.ok(/\S/.test(notes) && notes.includes("### What's new"), `the v${v} section, with its What's new: ` + notes.slice(0, 80));
  assert.ok(/goes under `## Unreleased` until the owner says to cut a version/.test(changelog), "the intro says how the file works, untouched");
  const first = (/\n(## [^\n]*)/.exec(changelog) || [])[1];
  assert.ok(first === "## Unreleased" || first === "## v" + v, "the first section is Unreleased or this version: " + first);
});
