// @ts-check
// Mallard as one of Lyrion's skins, as Material is (bug-list item 276): the plugin's HTML/Mallard folder is a skin
// Lyrion lists, its index is the app's own page, Lyrion's other pages come from Default in Mallard's look; the apps open
// Lyrion's pages through it and never name Material's; both apps' switch says the same words.
"use strict";
const test = require("node:test");
const assert = require("node:assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const ROOT = path.join(__dirname, "..");
const SKIN = path.join(ROOT, "lms-plugin", "MallardHelper", "HTML", "Mallard");
const read = (/** @type {string} */ p) => fs.readFileSync(path.join(ROOT, p), "utf8");

test("the skin folder: a skin Lyrion lists by the string MALLARD_SKIN, Default its parent", () => {
  assert.match(read("lms-plugin/MallardHelper/strings.txt"), /^MALLARD_SKIN\n\tEN\tMallard\n/m);
  assert.match(fs.readFileSync(path.join(SKIN, "skinconfig.yml"), "utf8"), /skinparents:\n - Default\n/);
});

test("its index is the app's own page, told its home is the skin's root", () => {
  const tpl = fs.readFileSync(path.join(SKIN, "index.html"), "utf8");
  assert.match(tpl, /INSERT 'mallard-app\.html'/);
  assert.match(tpl, /meta name="mallard-home" content="' _ webroot _ '"/);
  assert.strictEqual(fs.readFileSync(path.join(SKIN, "mallard-app.html"), "utf8"), read("public/index.html"), "mallard-app.html is the app's page itself");
  assert.strictEqual(read("public/index.html").split("<head>").length, 2, "one <head> for the template to find");
  assert.ok(!/\[%|%\]/.test(read("public/index.html")), "the app's page holds nothing Lyrion's templates would read");
});

test("Lyrion's own pages under the skin wear Mallard's look, not Lyrion's base sheets", () => {
  for (const f of ["slimserver.css", "mobile.css"]) assert.ok(!/[{}]/.test(fs.readFileSync(path.join(SKIN, f), "utf8")), `${f} has no rules`);
  const skin = fs.readFileSync(path.join(SKIN, "skin.css"), "utf8");
  assert.match(skin, /@import url\("\/lms-embed-fix\.css"\)/);
  assert.match(skin, /@import url\("\/lms-embed\.css"\)/);
});

test("the apps never name Material's pages", () => {
  for (const f of ["public/lms-embed-fix.js", "public/lyrion-skin.js", "android/app/src/main/java/com/musicd/mallard/LmsSettingsLink.kt",
    "android/core/src/main/kotlin/com/musicd/mallard/client/LmsEmbed.kt", "lms-plugin/MallardHelper/ApiLyrion.pm"]) {
    assert.ok(!/\/material\b|MaterialSkin/.test(read(f)), `${f} names no Material page`);
  }
  assert.match(read("public/lms-embed-fix.js"), /\(\?:Mallard\|settings\|plugins\|Default\|DarkLogic\)/);
});

test("the web app's switch and Mallard's say the same words", () => {
  const lit = /const WORDS = (\{[\s\S]*?\n {2}\});/.exec(read("public/lyrion-skin.js"));
  assert.ok(lit, "the web table found");
  const web = vm.runInNewContext("(" + lit[1] + ")");
  assert.ok(web && web.label, "the web table read");
  const kt = read("android/core/src/main/kotlin/com/musicd/mallard/client/LyrionSkin.kt");
  /** @type {Record<string,string>} */ const core = {};
  for (const m of kt.matchAll(/"(\w+)" to "((?:[^"\\]|\\.)*)"/g)) core[m[1]] = m[2].replace(/\\(.)/g, "$1");
  assert.deepStrictEqual(core, JSON.parse(JSON.stringify(web)));
});

test("the web page loads the switch", () => assert.match(read("public/index.html"), /<script src="\/lyrion-skin\.js"><\/script>/));

// Item 277: Default's settings index is a desktop frame laid out by ExtJS from the window's size at load — empty in
// Mallard's viewer, its bar over the page in the web app's frame. The skin draws its own, with no ExtJS.
const FRAME = fs.readFileSync(path.join(SKIN, "settings", "index.html"), "utf8");

test("the skin's own settings frame: Lyrion's tabs, its pages in a frame, Apply — no ExtJS, no phone sheet over it", () => {
  assert.ok(!/js\.html|Ext\.|ext-all/.test(FRAME), "no ExtJS");
  assert.match(FRAME, /<meta name="viewport" content="width=device-width/);
  assert.match(FRAME, /<style id="musicd-embed-fix">/, "the apps' phone sheet stays off it (lms-embed-fix.js, LmsEmbed)");
  assert.match(FRAME, /FOREACH tab = topLevelItems/, "Lyrion's own tabs");
  assert.match(FRAME, /<iframe id="page" name="settings"/, "Lyrion's pages find their frame by name, as in Default's");
  for (const s of ["SETTINGS_CHANGED_CONFIRM", "APPLY"]) assert.ok(FRAME.includes(`'${s}' | string`), `Lyrion's word ${s}`);
});

/** The frame's script run over a stand-in page: [tabs] as (id, url), [modified] what the framed page says. */
function frameRun(/** @type {[string, string][]} */ tabs, modified = false) {
  const script = /<script>\n(\(function \(\) \{[\s\S]*?\}\)\(\);)\n<\/script>/.exec(FRAME);
  assert.ok(script, "the frame's script found");
  /** @param {Record<string,string>} a */
  const el = (a = {}) => ({ hidden: true, attrs: { ...a }, on: /** @type {Record<string,Function>} */ ({}),
    getAttribute(/** @type {string} */ k) { return k in this.attrs ? this.attrs[k] : null; },
    setAttribute(/** @type {string} */ k, /** @type {string} */ v) { this.attrs[k] = String(v); },
    addEventListener(/** @type {string} */ t, /** @type {Function} */ f) { this.on[t] = f; }, scrollIntoView() {},
    closest() { return this; },
    set src(v) { this.attrs.src = v; }, get src() { return this.attrs.src; } });
  const buttons = tabs.map(([id, url], i) => el({ "data-id": id, "data-url": url, "aria-selected": i === 0 ? "true" : "false" }));
  const byId = { page: el(), ask: el(), apply: el() };
  const submitted = /** @type {any[]} */ ([]);
  const page = { isModified: () => modified, submit: (/** @type {any} */ cb) => { submitted.push(cb); if (cb) cb(); }, resetModified() { modified = false; } };
  const win = /** @type {any} */ ({ webroot: "/Mallard/", playerid: "aa:bb", frames: { settings: { Settings: { Page: page } } },
    document: { cookie: "", getElementById: (/** @type {string} */ id) => /** @type {any} */ (byId)[id], querySelectorAll: () => buttons } });
  win.window = win;
  vm.runInNewContext(script[1], win);
  return { win, buttons, byId, submitted, setModified: (/** @type {boolean} */ m) => { modified = m; } };
}

test("the frame opens the chosen tab's page for the player, and keeps Player's and Advanced's last page", () => {
  const r = frameRun([["BASIC_SERVER_SETTINGS", "settings/server/basic.html?"], ["PLAYER", "settings/player/basic.html?"], ["ADVANCED_SETTINGS", "settings/server/formatting.html?"]]);
  assert.strictEqual(r.byId.page.src, "/Mallard/settings/server/basic.html?playerid=aa%3Abb");
  r.win.SqueezeJS.setCookie("Squeezebox-advancedsettings", "settings/server/performance.html?");
  r.win.Settings.activate("ADVANCED_SETTINGS");
  assert.strictEqual(r.byId.page.src, "/Mallard/settings/server/performance.html?playerid=aa%3Abb");
  assert.strictEqual(r.buttons[2].attrs["aria-selected"], "true");
  assert.strictEqual(r.buttons[0].attrs["aria-selected"], "false");
  r.buttons[1].on.click();
  assert.strictEqual(r.byId.page.src, "/Mallard/settings/player/basic.html?playerid=aa%3Abb");
  assert.strictEqual(r.win.Settings.mallard, true, "Lyrion's pages framed here know it (footer.html keeps its own Apply hidden)");
});

test("Apply saves the framed page; changes not applied ask first — Yes applies, No leaves them, Cancel stays", () => {
  const r = frameRun([["A", "a.html?"], ["B", "b.html?"]]);
  r.byId.apply.on.click();
  assert.strictEqual(r.submitted.length, 1);
  r.setModified(true);
  r.buttons[1].on.click();
  assert.strictEqual(r.byId.ask.hidden, false, "asked");
  assert.match(r.byId.page.src, /\/a\.html/, "not gone yet");
  r.byId.ask.on.click({ target: { closest: () => ({ getAttribute: () => "cancel" }) } });
  assert.match(r.byId.page.src, /\/a\.html/, "Cancel stays");
  r.buttons[1].on.click();
  r.setModified(true);
  r.byId.ask.on.click({ target: { closest: () => ({ getAttribute: () => "yes" }) } });
  assert.strictEqual(r.submitted.length, 2, "Yes applied the page first");
  assert.match(r.byId.page.src, /\/b\.html/, "then went");
});

test("a page of Lyrion's opened on its own (a plugin's settings) has an Apply of its own; framed here, the frame's", () => {
  const foot = fs.readFileSync(path.join(SKIN, "settings", "footer.html"), "utf8");
  assert.match(foot, /<div id="prefsSubmit" hidden><input type="button" id="mallardApply"/);
  assert.match(foot, /window\.parent\.Settings && window\.parent\.Settings\.mallard/);
  assert.match(foot, /Settings\.Page\.submit\(\)/);
  assert.match(foot, /<\/form>\s*<\/div>/, "Default's footer closes what its header opened");
});

// Item 279 (owner, 8 Dec, Daphile's Lyrion 9.0.2): in Mallard the frame's pages were blank, a plugin's page (Qobuz's)
// could not be scrolled, its password box was squeezed to nothing, and two tabs read "Basic Settings".
test("Mallard's viewer lays a page out at its own height, not wrapped (a wrapped WebView lays out at height 0)", () => {
  const kt = read("android/app/src/main/java/com/musicd/mallard/LmsSettingsLink.kt");
  assert.match(kt, /WebView\(ctx\)\.apply \{[\s\S]*?layoutParams = LayoutParams\(LayoutParams\.MATCH_PARENT, LayoutParams\.MATCH_PARENT\)/);
});

test("Lyrion's pages scroll: Default's header says html { overflow: hidden } in the page, our sheet lifts both halves", () => {
  const fix = read("public/lms-embed-fix.css");
  assert.match(fix, /^html \{ overflow-y: auto !important; \}$/m);
});

test("a sign-in table (Qobuz's) reads down the screen: each label over its box", () => {
  const css = read("public/lms-embed.css");
  const t = '.settingSection table:has(input[type="password"])';
  const rows = `${t} tr:is(:has(input[type="password"]), :has(+ tr input[type="password"]))`;
  assert.ok(css.includes(`${t} > tbody { display: flex !important; flex-direction: column !important; }`));
  assert.ok(css.includes(`${rows} { display: contents !important; }`), "the label row and the box row give up being rows");
  for (const [n, o] of [["1", 1], ["2", 2], ["n+3", 3]]) assert.ok(css.includes(`${rows} > :nth-child(${n}) { order: ${o}; }`), `column ${n} in order`);
});

test("the player's tab is named Player, not its page's \"Basic Settings\" (the server's first tab's name too)", () => {
  assert.match(FRAME, /IF id == 'BASIC_PLAYER_SETTINGS'; id = 'PLAYER'; tabLabel = 'PLAYER';/);
  assert.match(FRAME, /tabs\.push\(\{ id => id, url => url, title => tabLabel \}\)/);
  assert.match(FRAME, /\[% t\.title \| string \| html %\]/, "the label is Lyrion's string, translated");
});
