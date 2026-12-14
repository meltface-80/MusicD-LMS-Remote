"use strict";
// Apps & radio is a SCREEN (item 296: "everything there is squeezed rather small"): public/apps-screen.css, loaded after
// style.css, lets the sheet fill the window on every device and draws its rows, icons and covers larger — for
// #apps-overlay alone.
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const path = require("path");

const read = (f) => fs.readFileSync(path.join(__dirname, "..", "public", f), "utf8");
const css = read("apps-screen.css");
/** The declarations of the rule whose selector is exactly [sel]. */
function rule(sel) {
  const at = css.indexOf(sel + " {");
  assert.ok(at >= 0, "rule not found: " + sel);
  return css.slice(at, css.indexOf("}", at));
}
const px = (decl, prop) => Number((new RegExp("(?:^|[;{\\s])" + prop + ":\\s*(\\d+)px").exec(decl) || [])[1]);

test("loaded after style.css, so its rules win", () => {
  const html = read("index.html");
  const a = html.indexOf('href="/style.css"'), b = html.indexOf('href="/apps-screen.css"');
  assert.ok(a >= 0 && b > a);
});

test("the sheet fills the window: no card width, no grip", () => {
  assert.match(rule("#apps-overlay .settings-sheet"), /max-width:\s*none/);
  assert.match(rule("#apps-overlay .settings-grip"), /display:\s*none/);
});

test("rows, their second lines and the tiles' names are larger than the other sheets'", () => {
  assert.ok(px(rule("#apps-overlay .qb-node"), "font-size") >= 17);
  assert.ok(px(rule("#apps-overlay .qb-node"), "min-height") >= 56);
  assert.ok(px(rule("#apps-overlay .app-sub"), "font-size") >= 14);
  assert.ok(px(rule("#apps-overlay .app-tile-t"), "font-size") >= 15);
  assert.ok(px(rule("#apps-overlay .app-btn"), "width") >= 44);   // a finger's target
});

test("only the Apps screen: every rule starts at #apps-overlay", () => {
  const sels = css.replace(/\/\*[\s\S]*?\*\//g, "").replace(/@media[^{]*\{/g, "").match(/[^{}]+(?=\{)/g) || [];
  for (const s of sels) for (const one of s.split(",")) assert.match(one.trim(), /^#apps-overlay\b/, one);
});
