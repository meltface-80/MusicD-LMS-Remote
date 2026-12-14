// @ts-check
"use strict";
/**
 * The Mallard skin (bug-list item 298): Material renamed so that it and stock Material (or any Material installed as
 * Plugins::MaterialSkin) live in one Lyrion without meeting. tools/skin/names.js is the table; the committed output in
 * lms-plugin/MallardHelper is what Lyrion runs — both are held here.
 */
const test = require("node:test");
const assert = require("node:assert");
const fs = require("fs");
const path = require("path");
const names = require("../tools/skin/names");
const patches = require("../tools/skin/patches");
const { mergeStrings, MARK_START, MARK_END } = require("../tools/skin/build");

const ROOT = path.join(__dirname, "..");
const PLUGIN = path.join(ROOT, "lms-plugin", "MallardHelper");
const PIN = JSON.parse(fs.readFileSync(path.join(ROOT, "tools", "skin", "pin.json"), "utf8"));

// upstream's lines (as Material 6.5.2 writes them) → what the Mallard skin must say instead
const CASES = [
  ["Skin/Plugin.pm", "package Plugins::MaterialSkin::Plugin;", "package Plugins::MallardHelper::Skin::Plugin;"],
  ["Skin/Settings.pm", "return 'plugins/MaterialSkin/settings/basic.html';", "return 'plugins/MallardHelper/skin/settings/basic.html';"],
  ["Skin/Plugin.pm", 'my $dir = dirname(__FILE__) . "/HTML/material/html/lang/";', 'my $dir = dirname(__FILE__) . "/../HTML/mallard/html/lang/";'],
  ["Skin/Plugin.pm", "my $prefs = preferences('plugin.material-skin');", "my $prefs = preferences('plugin.mallard-skin');"],
  ["Skin/Plugin.pm", "addDispatch(['material-skin-client', '_cmd'], [1, 0, 1, \\&_cliClientCommand]);", "addDispatch(['mallard-skin-client', '_cmd'], [1, 0, 1, \\&_cliClientCommand]);"],
  ["Skin/Plugin.pm", "my $SVG_URL_PARSER_RE = qr{material/svg/([a-z0-9-]+)}i;", "my $SVG_URL_PARSER_RE = qr{mallard/svg/([a-z0-9-]+)}i;"],
  ["Skin/Plugin.pm", "'artworkspec', 'add', '300x300_f', 'Material Skin (Grid)' ]", "'artworkspec', 'add', '300x300_f', 'Mallard (Grid)' ]"],
  ["Skin/Plugin.pm", "my $name = 'material-skin-swap-' . $id;", "my $name = 'mallard-skin-swap-' . $id;"],
  ["Skin/Settings.pm", "return 'MATERIAL_SKIN';", "return 'MALLARD_SKIN';"],
  ["strings.txt", "PLUGIN_MATERIAL_SKIN_SHOW_BAND", "PLUGIN_MALLARD_SKIN_SHOW_BAND"],
  ["strings.txt", "PLUGIN_MATERIAL_COMBINE_APPS_AND_RADIO", "PLUGIN_MALLARD_COMBINE_APPS_AND_RADIO"],
  ["HTML/mallard/html/js/utils.js", 'const LS_PREFIX="lms-material::";', 'const LS_PREFIX="lms-mallard::";'],
  ["HTML/mallard/html/lib/idb-keyval-iife.min.js", 'constructor(e="keyval-store",t="keyval")', 'constructor(e="mallard-keyval-store",t="keyval")'],
  ["HTML/mallard/html/js/queue-page.js", "url='material/backdrops/queue.jpg';", "url='mallard/backdrops/queue.jpg';"],
  ["HTML/mallard/index.html", '<script src="material/custom.js"></script>', '<script src="mallard/custom.js"></script>'],
  ["HTML/mallard/html/material.webmanifest", '"scope": "/material",', '"scope": "/mallard",'],
  ["HTML/mallard/html/js/iframe-dialog.js", 'page.replace("material/settings/server/basic.html", x)', 'page.replace("mallard/settings/server/basic.html", x)'],
  // left as they are: Material's own two halves speak these, other plugins' home extras too; and upstream's address
  ["Skin/Plugin.pm", '$request->addResult("material_home_${id}_obj", $res);', '$request->addResult("material_home_${id}_obj", $res);'],
  ["HTML/mallard/html/js/browse-resp.js", "params.push('material_skin_artist_id:'+id);", "params.push('material_skin_artist_id:'+id);"],
  ["Skin/Plugin.pm", "# https://github.com/CDrummond/lms-material/issues/12", "# https://github.com/CDrummond/lms-material/issues/12"],
];

test("every place two copies would meet is renamed, and nothing else", () => {
  for (const [rel, up, want] of CASES) assert.strictEqual(names.rename(up, rel, "mallard"), want, rel + ": " + up);
});

test("a renamed line is clean; an upstream one is caught", () => {
  for (const [rel, up, want] of CASES) {
    assert.deepStrictEqual(names.leftovers(want), [], "left in " + want);
    if (up !== want && rel !== "strings.txt") assert.notDeepStrictEqual(names.leftovers(up), [], "not caught: " + up);
  }
});

test("the folder may be neither Material's nor a bad name", () => {
  assert.throws(() => names.rules("material"));
  assert.throws(() => names.rules("Mallard"));
  assert.throws(() => names.rules("x/y"));
  assert.ok(names.rules("mallard").length > 5);
});

test("files go to the plugin's places, its install.xml stays the plugin's own", () => {
  assert.strictEqual(names.placeOf("Plugin.pm", "mallard"), "Skin/Plugin.pm");
  assert.strictEqual(names.placeOf("HTML/material/index.html", "mallard"), "HTML/mallard/index.html");
  assert.strictEqual(names.placeOf("HTML/EN/plugins/MaterialSkin/settings/basic.html", "mallard"), "HTML/EN/plugins/MallardHelper/skin/settings/basic.html");
  assert.strictEqual(names.placeOf("HTML/EN/html/material-skin/index.html.fr", "mallard"), "HTML/EN/html/mallard-skin/index.html.fr");
  assert.strictEqual(names.placeOf("install.xml", "mallard"), null);
});

test("a patch applies exactly once or stops the build", () => {
  const line = "$pluginVersion = Slim::Utils::PluginManager->dataForPlugin($class)->{version};";
  const one = patches.PATCHES.slice(0, 1);
  assert.strictEqual(patches.patch(line, "Skin/Plugin.pm", one), "$pluginVersion = Plugins::MallardHelper::Plugin::VERSION();");
  assert.throws(() => patches.patch("nothing here", "Skin/Plugin.pm", one), /found 0 times/);
  assert.throws(() => patches.patch(line + "\n" + line, "Skin/Plugin.pm", one), /found 2 times/);
  assert.strictEqual(patches.patch("nothing here", "Skin/Search.pm"), "nothing here");
});

test("the skin's own strings: its name in Lyrion's list is Mallard, in every language", () => {
  const up = "MATERIAL_SKIN\n\tCS\tMaterial Skin\n\tEN\tMaterial Skin\n\nOTHER\n\tEN\tx\n";
  assert.strictEqual(names.withStrings(up, { MATERIAL_SKIN: "Mallard" }), "MATERIAL_SKIN\n\tEN\tMallard\n\nOTHER\n\tEN\tx\n");
  assert.throws(() => names.withStrings(up, { NONE: "x" }), /no string NONE/);
  const merged = mergeStrings("A\n\tEN\ta\n", "B\n\tEN\tb\n");
  assert.ok(merged.startsWith("A\n\tEN\ta\n\n" + MARK_START) && merged.endsWith(MARK_END + "\n"));
  assert.strictEqual(mergeStrings(merged, "C\n\tEN\tc\n"), mergeStrings("A\n\tEN\ta\n", "C\n\tEN\tc\n"), "a rebuild replaces the block");
});

/** Every file the build wrote, relative to the plugin. */
function built() {
  /** @type {string[]} */ const out = [];
  const walk = (/** @type {string} */ rel) => {
    const p = path.join(PLUGIN, rel);
    if (!fs.existsSync(p)) return;
    if (fs.statSync(p).isDirectory()) for (const n of fs.readdirSync(p)) walk(rel + "/" + n); else out.push(rel);
  };
  for (const d of ["Skin", "HTML/" + PIN.dir, "HTML/EN/plugins/MallardHelper/skin", "HTML/EN/html/mallard-skin"]) walk(d);
  return out;
}

test("the committed skin: built from the pin, nothing in it would meet stock Material's", () => {
  const files = built();
  assert.ok(files.length > 300, "the skin is there: " + files.length);
  assert.match(fs.readFileSync(path.join(PLUGIN, "Skin", "SOURCE"), "utf8"), new RegExp(`Material ${PIN.tag} \\(.* at ${PIN.commit}\\)`));
  /** @type {string[]} */ const left = [];
  for (const rel of files.concat(["custom-types.conf", "strings.txt"])) {
    if (!names.TEXT.test("/" + rel)) continue;
    if (names.READS_MATERIAL.test(rel)) continue;
    const text = fs.readFileSync(path.join(PLUGIN, rel), "utf8");
    for (const l of names.leftovers(text)) left.push(rel + ":" + l);
  }
  assert.deepStrictEqual(left, []);
  for (const f of ["material.min.js", "material-deferred.min.js"]) assert.ok(fs.statSync(path.join(PLUGIN, "HTML", PIN.dir, "html", "js", f)).size > 100000, f);
});

test("strings.txt: the skin's block once, its name Mallard, no token twice", () => {
  const text = fs.readFileSync(path.join(PLUGIN, "strings.txt"), "utf8");
  assert.strictEqual(text.split(MARK_START).length, 2);
  assert.match(text, new RegExp(`\\n${PIN.dir.toUpperCase()}_SKIN\\n\\tEN\\tMallard\\n`));
  const tokens = text.split("\n").filter((l) => /^[A-Z][A-Z0-9_]+$/.test(l));
  assert.deepStrictEqual(tokens.filter((t, i) => tokens.indexOf(t) !== i), []);
});

test("the plugin starts the skin, and a failure there stops nothing else", () => {
  const pm = fs.readFileSync(path.join(PLUGIN, "Plugin.pm"), "utf8");
  assert.match(pm, /eval \{ require Plugins::MallardHelper::Skin::Plugin; Plugins::MallardHelper::Skin::Plugin->initPlugin\(\); 1 \}\s*or \$log->error/);
});

test("other plugins' integrations with an installed Material are read, and only read", () => {
  const fm = fs.readFileSync(path.join(PLUGIN, "Skin", "FromMaterial.pm"), "utf8");
  assert.strictEqual(fm, fs.readFileSync(path.join(ROOT, "tools", "skin", "overlay", "FromMaterial.pm"), "utf8"), "the overlay as it is");
  // Material's functions only through ->can, its command only its read; nothing registered, dispatched or written there
  assert.doesNotMatch(fm, /Plugins::MaterialSkin::Plugin(::|->)(?!can\b)/);
  assert.doesNotMatch(fm, /\bregister(HomeExtra|CustomAction|PluginCSS|PluginJS)\s*\(|addDispatch|setHomeExtraTitle|signalHomeExtraUpdate/);
  assert.deepStrictEqual(fm.match(/executeRequest\(undef, \[[^\]]*\]/g), ["executeRequest(undef, ['material-skin', 'plugin-actions']"]);
  assert.deepStrictEqual(fm.match(/open\([^)]*\)/g), ["open(my $fh, '<:raw', $path)"], "it opens a file only to read it");
  // and the skin asks it: every hook is in the Perl Lyrion runs
  const pm = fs.readFileSync(path.join(PLUGIN, "Skin", "Plugin.pm"), "utf8");
  for (const hook of ["files(\\@PLUGIN_CSS, 'getPluginCSS')", "files(\\@PLUGIN_JS, 'getPluginJS')", "homeExtra($_[0])",
    "homeExtraIds(", "homeItems(_ownHomeExtra3rdPartyItems())", "actions($PLUGIN_CUSTOM_ACTIONS)", "actionsFile($filePath)"]) {
    assert.ok(pm.includes("Plugins::MallardHelper::Skin::FromMaterial::" + hook), hook);
  }
});

test("Mallard's look is the skin's default: its dark and light themes, its brass, its fonts", () => {
  const html = path.join(PLUGIN, "HTML", PIN.dir);
  const read = (/** @type {string} */ rel) => fs.readFileSync(path.join(html, rel), "utf8");
  for (const f of ["themes/dark-mallard", "themes/light-mallard", "colors/mallard", "mallard"]) {
    assert.ok(fs.existsSync(path.join(html, "html", "css", f + ".min.css")), f);
  }
  for (const f of ["manrope.woff2", "young-serif.woff2"]) {
    assert.ok(fs.readFileSync(path.join(html, "html", "font", f)).equals(fs.readFileSync(path.join(ROOT, "public", "fonts", f))), "the app's own " + f);
  }
  const js = read("html/js/material.min.js");
  assert.match(js, /LMS_DEFAULT_THEME="dark-mallard"/);
  assert.match(js, /LMS_DEFAULT_COLOR="mallard"/);
  assert.match(read("html/js/material-deferred.min.js"), /key:"dark-mallard",label:"Mallard"/, "the theme list offers it");
  const index = read("index.html");
  assert.match(index, /my \$theme='dark-mallard';\s+my \$themeColor='17191c';/);
  assert.match(index, /html\/css\/colors\/mallard\.min\.css/);
  assert.ok(index.indexOf("html/css/mallard.min.css") > index.indexOf("html/css/variant/standard.min.css"), "the skin's stylesheet after Material's");
  for (const page of ["standardheader.html", "materialhelpheader.html"]) {
    const t = read(page);
    assert.match(t, /html\/css\/mallard\.min\.css/, page);
    assert.match(t, /theme = 'dark-mallard';/, page);
    assert.match(t, /lms-mallard::color"\) \|\| "mallard"/, page);
  }
  assert.ok(JSON.parse(read("html/misc/colors.json")).colors.some((/** @type {{key: string}} */ c) => c.key === "mallard"));
  // Mallard's rule: nothing that scrolls is blurred
  assert.doesNotMatch(read("html/css/mallard.min.css"), /backdrop-filter:(?!none)/);
});

test("Mallard's look on Material's components: Home's greeting, a flat untinted brass ground, every switch kept", () => {
  const html = path.join(PLUGIN, "HTML", PIN.dir);
  const read = (/** @type {string} */ rel) => fs.readFileSync(path.join(html, rel), "utf8");
  const js = read("html/js/material.min.js"), deferred = read("html/js/material-deferred.min.js");
  // the greeting above Home's bar, and the browse view told it is Home (its lists move down with the greeting)
  const has = (/** @type {string} */ src, /** @type {RegExp} */ re, /** @type {string} */ what) => assert.ok(re.test(src), what);
  has(js, /Vue\.component\("mallard-greeting",/, "the greeting's component");
  has(js, /Good morning[^;]*Good afternoon[^;]*Good evening/, "its words");
  has(js, /mallard-home-bar"><mallard-greeting><\/mallard-greeting>/, "above Home's bar");
  has(js, /mallard-home\\?':0==history\.length && 0==selection\.size && !searchActive/, "the browse view knows Home");
  // Mallard's defaults, in the store and in Interface's own defaults — and Interface still offers each switch
  for (const [src, what] of [[js, "the store"], [deferred, "Interface"]]) {
    has(src, /useDefaultBackdrops:!1,/, what + ": no default backdrops");
    has(src, /tinted:!1,/, what + ": no tint");
    has(src, /colorUsage:COLOR_USE_STANDARD,/, what + ": the chosen colour, brass");
  }
  for (const s of ["useDefaultBackdrops = !useDefaultBackdrops", "tinted = !tinted", "roundCovers = !roundCovers"]) assert.ok(deferred.includes(s), "Interface keeps " + s);
  const css = read("html/css/mallard.min.css");
  assert.match(css, /#browse-view\.mallard-home\{--sub-toolbar-height:118px;?\}/);
  assert.match(css, /\.mallard-greeting-text\{[^}]*font-family:var\(--m-font-display\)/);
  assert.match(css, /\.grid-header \.v-list__tile__title[^{]*\{[^}]*text-transform:uppercase/);
  assert.doesNotMatch(css, /display:none/, "the look hides nothing Material shows");
});

test("the skin is Mallard at /mallard/: in Lyrion's skin list by that name, its page, its installed app and its icons", () => {
  assert.strictEqual(PIN.dir, "mallard", "no longer the hidden x folder");
  const html = path.join(PLUGIN, "HTML", PIN.dir);
  const read = (/** @type {string} */ rel) => fs.readFileSync(path.join(html, rel), "utf8");
  assert.match(fs.readFileSync(path.join(PLUGIN, "strings.txt"), "utf8"), /\nMALLARD_SKIN\n\tEN\tMallard\n/, "Lyrion's skin list says Mallard");
  const perl = fs.readFileSync(path.join(PLUGIN, "Skin", "Plugin.pm"), "utf8");
  assert.ok(perl.includes("$windowTitle = 'Mallard';"), "the page's title");
  const manifest = JSON.parse(read("html/material.webmanifest"));
  assert.strictEqual(manifest.name, "Mallard");
  assert.strictEqual(manifest.start_url, "/mallard");
  assert.strictEqual(manifest.background_color, "#17191c");
  for (const f of ["icon.png", "icon-192.png", "icon-1024.png", "icon-80.png", "icon-maskable.png", "icon-maskable-192.png", "icon-maskable-1024.png"]) {
    assert.ok(fs.readFileSync(path.join(html, "html", "images", f)).equals(fs.readFileSync(path.join(ROOT, "tools", "skin", "overlay", "HTML", "material", "html", "images", f))), "Mallard's mark: " + f);
  }
  // upstream counted "/material/" (14 characters) by hand; the skin's own folder is another length
  assert.doesNotMatch(perl, /substr \$request->uri->path, 14/);
  assert.ok(perl.includes("(my $path = $request->uri->path) =~ s{^/[^/]+/svg/}{};"));
  assert.ok(perl.includes('s/\\"start_url\\": \\"\\/mallard\\"/'), "the manifest's start keeps its query");
  // the web app moved aside: WebApp.pm claims /mallard-app/, never the skin's /mallard/
  const webapp = fs.readFileSync(path.join(PLUGIN, "WebApp.pm"), "utf8");
  assert.match(webapp, /use constant HOME => '\/mallard-app\/';/);
  assert.doesNotMatch(webapp, /'mallard\(\?:/);
});
