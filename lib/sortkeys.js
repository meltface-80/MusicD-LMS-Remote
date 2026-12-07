// @ts-check
"use strict";
/*
 * sortkeys.js — the Library's sort as SEVERAL keys (bug-list item 273, owner: "sortby artist and release date"): `sort` one
 * id or several in order ("artist,released", or the key repeated), `dir` each key's direction in the same places
 * ("asc,desc"; a missing one ascending). Each id once, four at most, ids not in [valid] left out; none valid is album, in
 * the first direction — so one key reads exactly as it always did. Used by the wall (libraryview.js) and by every saved
 * view's check (liveplaylists.js sanitizeView: bookmarks, Dynamic Playlists). The plugin's copy is SortKeys.pm
 * (lib/plugin-parity-sort.test.js runs both).
 */
const MAX = 4;

/** A value's comma-separated parts, a list's in turn (String(): a missing value is one empty part). @param {any} v @returns {string[]} */
function parts(v) {
  /** @type {string[]} */ const out = [];
  for (const x of Array.isArray(v) ? v : [v]) out.push(...String(x == null ? "" : x).split(","));
  return out;
}

/** The keys in order: [{ id, desc }]. @param {any} sort @param {any} dir @param {Set<string>} valid @returns {{ id: string, desc: boolean }[]} */
function sortKeys(sort, dir, valid) {
  const dirs = parts(dir);
  /** @type {{ id: string, desc: boolean }[]} */ const out = [];
  parts(sort).forEach((id, i) => {
    if (valid.has(id) && out.length < MAX && !out.some((k) => k.id === id)) out.push({ id, desc: dirs[i] === "desc" });
  });
  return out.length ? out : [{ id: "album", desc: dirs[0] === "desc" }];
}

/** The keys written back as a view keeps them: { sort: "artist,released", dir: "asc,desc" }. @param {{ id: string, desc: boolean }[]} keys */
function sortText(keys) {
  return { sort: keys.map((k) => k.id).join(","), dir: keys.map((k) => (k.desc ? "desc" : "asc")).join(",") };
}

module.exports = { sortKeys, sortText, MAX };
