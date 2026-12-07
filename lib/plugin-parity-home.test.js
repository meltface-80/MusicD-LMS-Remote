"use strict";
// A PLUGIN'S PAGE ON HOME (bug-list item 270): the plugin's Settings.pm and lib/features.js keep the pages added to Home
// and repair the layout alike (lms-plugin/test/parity.pl runs the Perl). Change one, change both.
const test = require("node:test");
const assert = require("node:assert/strict");
const path = require("path");
const { execFileSync } = require("child_process");
const f = require("./features");

/** The plugin's answers to [calls] ({ module, fn, args }). */
function perl(calls) {
  const out = execFileSync("perl", [path.join(__dirname, "..", "lms-plugin", "test", "parity.pl")], { input: JSON.stringify(calls), maxBuffer: 64 << 20 });
  return JSON.parse(out.toString("utf8"));
}

test("the pages added to Home: kept while defined, one the layout lacks at the top, a bad definition dropped", () => {
  const APPS = [{ id: "app:qobuz:0123456789", tag: "qobuz", title: "New Releases", image_path: "plugins/Qobuz/html/images/new.png", index: 3 },
    { id: "app:qobuz:abcdef0123", tag: "qobuz", title: "Bestsellers", index: "2" }, { id: "app:qobuz:0123456789", tag: "qobuz", title: "Again" },
    { id: "app:bad tag:0123456789", tag: "bad tag", title: "X" }, { id: "nope", tag: "qobuz", title: "Y" }, { id: "app:tidal:aaaaaaaaaa", tag: "tidal", title: "" }, null, 5];
  const WITH = [null, [{ id: "random", on: false }, { id: "app:qobuz:abcdef0123", on: true }, { id: "app:gone:1234567890", on: true }], [{ id: "app:qobuz:0123456789", on: false }]];
  assert.deepEqual(perl(WITH.map((s) => ({ module: "Settings", fn: "repairHomeRows", args: [s, APPS] }))), WITH.map((s) => f.repairHomeRows(s, f.HOME_ROW_IDS, APPS)), "home rows with pages added");
  assert.deepEqual(perl([{ module: "Settings", fn: "homeApps", args: [APPS] }])[0], f.homeApps(APPS), "pages added, cleaned");
  assert.deepEqual(f.repairHomeRows(null, f.HOME_ROW_IDS, APPS).slice(0, 2).map((r) => r.id), ["app:qobuz:abcdef0123", "app:qobuz:0123456789"], "just added: at the top, the newest first");
  assert.deepEqual(f.repairHomeRows(WITH[1], f.HOME_ROW_IDS, APPS).map((r) => r.id).filter((id) => id.startsWith("app:")), ["app:qobuz:0123456789", "app:qobuz:abcdef0123"], "an undefined page dropped, a kept one where it was");
});
