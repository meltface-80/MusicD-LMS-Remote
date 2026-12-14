"use strict";
// The artist page's name (item 292): the count bar reads "N albums · Name" and, for two albums or more, app.js puts the
// order pill ("Newest first ▾") beside those words in the same bar. The name is read from the words alone, or the
// Overview asks for "NameNewest first ▾" and shows nothing (the iPad report). page-menu.js reads it the same way.
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const read = (f) => fs.readFileSync(path.join(__dirname, "..", "public", f), "utf8");

/** A count bar as app.js draws it: the words, then (more than one album) the order pill. */
function bar(words, pill) {
  const text = { textContent: words };
  return {
    classList: { contains: () => false },
    get textContent() { return words + (pill || ""); },
    querySelector: (sel) => (sel === ".count-text" ? text : null),
  };
}

function load() {
  const count = bar(""), grid = { querySelector: () => null, querySelectorAll: () => [] };
  const win = {};
  const ctx = {
    window: win,
    document: { getElementById: (id) => (id === "content-count" ? count : id === "album-grid" ? grid : null), documentElement: { dataset: {} } },
    MutationObserver: class { observe() {} },
  };
  vm.runInNewContext(read("artist-page.js"), ctx);
  return win.__artistPage;
}

test("the artist's name is the count's words, never the order pill beside them", () => {
  const a = load();
  assert.equal(a.nameIn(bar("3 albums · Pat Metheny", "Newest first ▾")), "Pat Metheny");
  assert.equal(a.nameIn(bar("1 album · Brad Mehldau")), "Brad Mehldau");
  assert.equal(a.nameIn(bar("Loading…")), "");
});

test("the page menu reads the artist the same way", () => {
  assert.match(read("page-menu.js"), /__artistPage\.nameIn\(count\)/);
  assert.doesNotMatch(read("page-menu.js"), /nameOf\(count\.textContent\)/);
});
