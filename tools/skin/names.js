// @ts-check
"use strict";
/**
 * The Mallard skin's names (bug-list item 298): what turns upstream Material's source into a second, independent skin
 * inside the Mallard plugin. Every place where two copies would meet in one Lyrion is renamed here, and nothing else:
 * - the skin's folder, which is its name in Lyrion and its URL (`HTML/material` → `HTML/<dir>`, `/material/` → `/<dir>/`);
 * - its Perl packages (`Plugins::MaterialSkin::` → `Plugins::MallardHelper::Skin::`), which live one folder down (Skin/);
 * - its Lyrion commands, prefs namespace, prefs and cache folders, swap playlists and help pages (`material-skin`);
 * - its strings (`PLUGIN_MATERIAL_SKIN…`, and `MATERIAL_SKIN`, the skin selector's label: `<DIR>_SKIN`);
 * - the browser's storage on Lyrion's one origin (`lms-material::`, idb-keyval's `keyval-store`);
 * - the artwork specs it asks Lyrion for.
 * Material's internal result names (`material_home_…`, `material_skin_…` params) stay: they pass only between its own
 * two halves, and other plugins' home extras speak them.
 * Upstream's files are never edited by hand: tools/skin/build.js applies this to a pinned commit.
 */

/**
 * @typedef {{ re: RegExp, to: string, only?: RegExp }} Rule
 * @typedef {{ file: RegExp, from: string, to: string }} Patch
 */

/**
 * The renames for a skin folder [dir] (lower case, e.g. "xmallard": Lyrion leaves a skin whose name starts with "x" out
 * of its list, which keeps it hidden while it is built). Applied in order.
 * @param {string} dir @returns {Rule[]}
 */
function rules(dir) {
  if (!/^[a-z][a-z0-9]*$/.test(dir) || /material/.test(dir)) throw new Error("bad skin folder: " + dir);
  const DIR = dir.toUpperCase();
  return [
    { re: /Plugins::MaterialSkin::/g, to: "Plugins::MallardHelper::Skin::" },
    { re: /plugins\/MaterialSkin\//g, to: "plugins/MallardHelper/skin/" },
    // the Perl lives in Skin/, one folder below the plugin's HTML/
    { re: /\/HTML\/material\//g, to: "/../HTML/" + dir + "/", only: /\.pm$/ },
    { re: /PLUGIN_MATERIAL_/g, to: "PLUGIN_MALLARD_" },
    { re: /\bMATERIAL_SKIN\b/g, to: DIR + "_SKIN" },
    { re: /material-skin/g, to: "mallard-skin" },
    { re: /lms-material::/g, to: "lms-mallard::" },
    { re: /(['"])keyval-store\1/g, to: "$1mallard-keyval-store$1" },
    { re: /'Material Skin \(/g, to: "'Mallard (" },
    { re: /(?<![\w.-])material\//g, to: dir + "/" },
    { re: /(?<![\w.-])\/material(?=["'?#])/g, to: "/" + dir },
  ];
}

/**
 * Changes that are not renames: each must apply exactly once, or the build stops (upstream moved).
 * @type {Patch[]}
 */
const PATCHES = [
  // the skin is the Mallard plugin's: its version (cache-busting ?r=, the About box) is the plugin's own
  { file: /^Skin\/Plugin\.pm$/, from: "Slim::Utils::PluginManager->dataForPlugin($class)->{version}",
    to: "Plugins::MallardHelper::Plugin::VERSION()" },
];

/**
 * The strings this skin says differently: its name in Lyrion's skin list (`<DIR>_SKIN`) and its log and settings
 * description — every language's line replaced by these.
 * @param {string} dir @returns {Record<string, string>}
 */
function ownStrings(dir) {
  return { [dir.toUpperCase() + "_SKIN"]: "Mallard", PLUGIN_MALLARD_SKIN: "Mallard skin" };
}

/**
 * A strings.txt [text] with each token of [own] holding only its EN line, [own]'s text. A token it lacks is an error
 * (upstream moved).
 * @param {string} text @param {Record<string, string>} own @returns {string}
 */
function withStrings(text, own) {
  const lines = text.split("\n");
  for (const [token, words] of Object.entries(own)) {
    const at = lines.indexOf(token);
    if (at < 0) throw new Error("no string " + token);
    let end = at + 1;
    while (end < lines.length && /^\s+\S/.test(lines[end])) end++;
    lines.splice(at + 1, end - at - 1, "\tEN\t" + words);
  }
  return lines.join("\n");
}

/** What must not be left anywhere once renamed: each would meet stock Material's. */
const LEFTOVERS = [
  /Plugins::MaterialSkin\b/, /plugins\/MaterialSkin\//, /PLUGIN_MATERIAL_/, /material-skin/, /lms-material::/, /\bMATERIAL_SKIN\b/,
  /(?<![\w.-])material\//, /(?<![\w.-])\/material(?=["'?#])/, /HTML\/material\b/, /(['"])keyval-store\1/, /'Material Skin \(/,
];

/** The text files the renames read (everything else is copied as it is). */
const TEXT = /\.(pm|pl|html|js|css|json|yml|txt|webmanifest|conf|xml|svg)(\.[a-z_]+)?$|\/cmdwrappers_\w+$|\/index\.html\.[a-z_]+$/;

/**
 * [text] (the file at [rel], relative to the renamed plugin folder) renamed for [dir].
 * @param {string} text @param {string} rel @param {string} dir @returns {string}
 */
function rename(text, rel, dir) {
  let out = text;
  for (const r of rules(dir)) if (!r.only || r.only.test(rel)) out = out.replace(r.re, r.to);
  return out;
}

/**
 * Where upstream's file [up] (relative to its MaterialSkin/) goes in the Mallard plugin, or null to leave it out.
 * @param {string} up @param {string} dir @returns {string | null}
 */
function placeOf(up, dir) {
  if (/^[A-Za-z]+\.pm$/.test(up)) return "Skin/" + up;
  if (up.startsWith("HTML/material/")) return "HTML/" + dir + "/" + up.slice("HTML/material/".length);
  if (up.startsWith("HTML/EN/plugins/MaterialSkin/")) return "HTML/EN/plugins/MallardHelper/skin/" + up.slice("HTML/EN/plugins/MaterialSkin/".length);
  if (up.startsWith("HTML/EN/html/material-skin/")) return "HTML/EN/html/mallard-skin/" + up.slice("HTML/EN/html/material-skin/".length);
  // Lyrion reads these only at a plugin's top: the build merges the strings into the plugin's own (between markers);
  // the Mallard plugin has no types file of its own, so Material's is it
  if (up === "strings.txt" || up === "custom-types.conf") return up;
  return null;   // install.xml: the Mallard plugin's own
}

/**
 * Each patch applied to [text] (the file [rel]): exactly once, or an error naming it.
 * @param {string} text @param {string} rel @returns {string}
 */
function patch(text, rel) {
  let out = text;
  for (const p of PATCHES) {
    if (!p.file.test(rel)) continue;
    const n = out.split(p.from).length - 1;
    if (n !== 1) throw new Error(`patch for ${rel} found ${n} times: ${p.from}`);
    out = out.replace(p.from, () => p.to);
  }
  return out;
}

/**
 * Every leftover in [text], as "line: match" — empty when the file is clean.
 * @param {string} text @returns {string[]}
 */
function leftovers(text) {
  /** @type {string[]} */ const found = [];
  text.split("\n").forEach((line, i) => {
    for (const re of LEFTOVERS) { const m = re.exec(line); if (m) found.push(`${i + 1}: ${m[0]}`); }
  });
  return found;
}

module.exports = { rules, rename, placeOf, patch, leftovers, ownStrings, withStrings, PATCHES, TEXT };
