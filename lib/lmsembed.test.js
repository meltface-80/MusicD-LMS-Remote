"use strict";
// public/lms-embed.css on LMS's settings pages with Material as the server's skin (the owner's TIDAL page): the
// dropdowns are custom-select's widget, not <select>; Save stays at the foot; the page body is no scroll box of its
// own. Static, as lib/safearea.test.js is: the end-to-end check drew the real page, this pins the rules it needed.
const fs = require("fs");
const path = require("path");

let pass = 0, fail = 0;
function ok(label, cond) { if (cond) { pass++; console.log("  [PASS]", label); } else { fail++; console.log("  [FAIL]", label); } }

const css = fs.readFileSync(path.join(__dirname, "..", "public", "lms-embed.css"), "utf8").replace(/\/\*[\s\S]*?\*\//g, "");
/** Every standalone rule for [sel] (exact selector text), its declarations joined: a selector may have several. */
function rule(sel) {
  const re = new RegExp("(?:^|})\\s*" + sel.replace(/[.*+?^${}()|[\]\\#]/g, "\\$&") + "\\s*\\{([^}]*)\\}", "gm");
  const all = [...css.matchAll(re)].map((m) => m[1].replace(/\s+/g, " "));
  return all.length ? all.join(" ") : null;
}
const has = (sel, decl) => { const r = rule(sel); return r !== null && r.includes(decl); };

ok("a dropdown's visible box is the custom-select opener, in Mallard's field",
  has(".custom-select-opener", "background: #262a2f !important") && has(".custom-select-opener", "border-radius: 12px !important"));
ok("its list is dark too", has(".custom-select-panel", "background: #262a2f !important"));
ok("Save sticks to the foot of the screen", has("#prefsSubmit", "position: sticky !important") && has("#prefsSubmit", "bottom: 0 !important"));
ok("the settings block is not LMS's fixed-height box", has("#innerSettingsBlock", "height: auto !important"));
ok("the body is no scroll box of its own (overflow-x clip, never hidden), or sticky never reaches the screen",
  has("body", "overflow-x: clip !important") && !/body\s*\{[^}]*overflow-x:\s*hidden/.test(css));
ok("a short page's Save sits at the foot too: the page is a column the screen's height, the settings taking the room",
  has("body", "min-height: 100vh !important") && has("body", "flex-direction: column !important") && has("#innerSettingsBlock", "flex: 1 0 auto !important"));

// Item 21 (and item 279's three fixes, lost when dev went back to v1.6.68 on 8 Dec): Qobuz's settings page on a phone.
const fix = fs.readFileSync(path.join(__dirname, "..", "public", "lms-embed-fix.css"), "utf8").replace(/\/\*[\s\S]*?\*\//g, "");
ok("Lyrion's pages scroll: Default's header says html { overflow: hidden } in the page, the fix lifts the vertical half too",
  /^html \{ overflow-y: auto !important; \}$/m.test(fix));
const signIn = '.settingSection table:has(input[type="password"])';
const rows = `${signIn} tr:is(:has(input[type="password"]), :has(+ tr input[type="password"]))`;
ok("a sign-in table (Qobuz's) reads down the screen, each label over its box",
  has(`${signIn} > tbody`, "flex-direction: column !important") && has(rows, "display: contents !important")
  && [["1", 1], ["2", 2], ["n+3", 3]].every(([n, o]) => has(`${rows} > :nth-child(${n})`, `order: ${o}`))
  && has(`${signIn} td > input:is([type="text"], [type="password"])`, "width: 100% !important"));
ok("…and an account's row above it wraps (Sign out under a long address, never off the edge)", has(`${signIn} tr`, "flex-wrap: wrap !important"));
ok("several settings in one section (Qobuz's groups) each a row of their own, a rule above",
  has(".settingSection > .settingGroup ~ .settingGroup", "border-top: 1px solid #30353b !important")
  && has(".settingSection > .settingGroup ~ .settingGroup", "padding-top: 18px !important"));
ok("a plugin's page loses Lyrion's settings chooser at its top (the app's head names the plugin)", has(".mallard-plugin-page #toolbar", "display: none !important"));
const kt = fs.readFileSync(path.join(__dirname, "..", "android", "app", "src", "main", "java", "com", "musicd", "mallard", "LmsSettingsLink.kt"), "utf8");
ok("Mallard's viewer lays a page out at its own height, not wrapped (a wrapped WebView lays out at height 0: blank)",
  /WebView\(ctx\)\.apply \{[\s\S]*?layoutParams = LayoutParams\(LayoutParams\.MATCH_PARENT, LayoutParams\.MATCH_PARENT\)/.test(kt));

console.log(`\n${pass}/${pass + fail} LMS embed style tests passed.`);
process.exit(fail ? 1 : 0);
