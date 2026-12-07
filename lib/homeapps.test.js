// @ts-check
"use strict";
/*
 * A plugin's page on Home (item 270; public/home-apps.js = Mallard core HomeApps.kt, HomeAppsTest holds the same cases):
 * where a long press offers Add to Home, the pages named from the layout's answer, a batch's tokens in the order the
 * server runs them, what a batch and Add to Home say, the wall's ⋯.
 */
const test = require("node:test");
const assert = require("node:assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

/** @type {any} */ const win = {};
vm.runInNewContext(fs.readFileSync(path.join(__dirname, "..", "public", "home-apps.js"), "utf8"), { window: win });
const H = win.__homeApps;
const plain = (/** @type {any} */ x) => JSON.parse(JSON.stringify(x));
const album = (/** @type {number} */ n, play = true) => ({ kind: "playable", title: "Album " + n, go: "go" + n, play: play ? "play" + n : undefined, add: "add" + n, insert: "insert" + n, album_page: true });
const tab = { kind: "node", title: "New Releases", go: "new", image_path: "plugins/Qobuz/html/images/new.png" };
const top = { token: "root-q", term: "", menu: { rows: [tab] } };

test("a long press offers Add to Home only on an app's top page, on a tab that opens a page", () => {
  assert.strictEqual(H.canAdd(tab, top, "qobuz"), true);
  assert.strictEqual(H.canAdd(tab, top, undefined), false, "deeper in the app (no app's top page by that token)");
  assert.strictEqual(H.canAdd(tab, { ...top, term: "x" }, "qobuz"), false, "a search's answer");
  assert.strictEqual(H.canAdd(album(1), top, "qobuz"), false, "an album");
  assert.strictEqual(H.canAdd({ kind: "search", title: "Search", search: "s" }, top, "qobuz"), false, "a search row");
  assert.strictEqual(H.canAdd({ ...tab, go: null }, top, "qobuz"), false, "a tab that opens nothing");
  assert.strictEqual(H.canAdd({ ...tab, title: "  " }, top, "qobuz"), false, "a tab with no name");
});

test("the pages named from the server's answer; an older server's answer names none", () => {
  assert.deepStrictEqual(plain(H.appsOf({ rows: [], apps: [{ id: "app:qobuz:0123456789", tag: "qobuz", title: "New Releases" }, { id: "bad", tag: "x", title: "Y" }, { id: "app:qobuz:aaaaaaaaaa", tag: "qobuz", title: "" }] })),
    [{ id: "app:qobuz:0123456789", tag: "qobuz", title: "New Releases" }]);
  assert.strictEqual(H.appsOf({ rows: [] }), null, "left as they were");
  assert.strictEqual(H.added("New Releases", false), "“New Releases” added to Home");
  assert.strictEqual(H.added("New Releases", true), "“New Releases” is on Home already");
});

test("a batch's tokens, in the order the server runs them", () => {
  const rows = [album(1), album(2), album(3)];
  assert.deepStrictEqual(plain(H.tokens(rows, "play_now")), ["play1", "add2", "add3"], "the first played, the rest added after it");
  assert.deepStrictEqual(plain(H.tokens(rows, "play_next")), ["insert3", "insert2", "insert1"], "each inserted, the last first: they play in the grid's order");
  assert.deepStrictEqual(plain(H.tokens(rows, "queue")), ["add1", "add2", "add3"]);
  assert.deepStrictEqual(plain(H.tokens([album(1, false), album(2), album(3)], "play_now")), ["play2", "add3"], "the first that plays starts it");
  assert.deepStrictEqual(plain(H.tokens([album(1, false)], "play_now")), [], "nothing that plays: nothing");
});

test("what a batch says, and the wall's ⋯", () => {
  assert.strictEqual(H.said("play_now", 3, 0, "Kitchen"), "Playing 3 albums → Kitchen");
  assert.strictEqual(H.said("queue", 1, 2, null), "Queued 1 album (2 no longer there) → the room");
  assert.strictEqual(H.said("play_next", 2, 0, "Den"), "Playing next: 2 albums → Den");
  assert.deepStrictEqual(plain(H.pageOf(5)), { count: 5, app: true, rows: ["play", "queue", "select"] });
  assert.strictEqual(H.pageOf(0), null);
});
