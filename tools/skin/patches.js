// @ts-check
"use strict";
/**
 * The Mallard skin's changes to Material that are not renames (bug-list item 298), applied by tools/skin/build.js to
 * the RENAMED source before it is minified. Each names the file it changes (its place in the plugin, as names.placeOf
 * gives it) and must apply exactly once, or the build stops: upstream moved, and the patch is looked at again.
 * Material's own text stays Material's; a patch only hooks the skin's own code in (the overlay, tools/skin/overlay).
 */

/** @typedef {{ file: RegExp, from: string, to: string }} Patch */

const FM = "Plugins::MallardHelper::Skin::FromMaterial::";

/** @type {Patch[]} */
const PATCHES = [
  // the skin is the Mallard plugin's: its version (cache-busting ?r=, the About box) is the plugin's own
  { file: /^Skin\/Plugin\.pm$/, from: "Slim::Utils::PluginManager->dataForPlugin($class)->{version}",
    to: "Plugins::MallardHelper::Plugin::VERSION()" },

  // ---- other plugins' integrations, registered with an installed Material (step 2; Skin/FromMaterial.pm) ----
  { file: /^Skin\/Plugin\.pm$/, from: "use Async::Util;\n", to: "use Async::Util;\nuse Plugins::MallardHelper::Skin::FromMaterial;\n" },
  // CSS and JS a plugin gave Material for its own pages' rows
  { file: /^Skin\/Plugin\.pm$/, from: "sub getPluginCSS {\n    return \\@PLUGIN_CSS;",
    to: "sub getPluginCSS {\n    return " + FM + "files(\\@PLUGIN_CSS, 'getPluginCSS');" },
  { file: /^Skin\/Plugin\.pm$/, from: "sub getPluginJS {\n    return \\@PLUGIN_JS;",
    to: "sub getPluginJS {\n    return " + FM + "files(\\@PLUGIN_JS, 'getPluginJS');" },
  // home rows (Listen Later's, ListenBrainz's, Qobuz's…): listed, and filled by the plugin's own handler
  { file: /^Skin\/Plugin\.pm$/, from: "    return $HOME_EXTRAS->{'3rdparty_' . $_[0]};",
    to: "    return $HOME_EXTRAS->{'3rdparty_' . $_[0]} || " + FM + "homeExtra($_[0]);" },
  { file: /^Skin\/Plugin\.pm$/, from: "    return map { s/^3rdparty_//; $_ } keys %$HOME_EXTRAS;",
    to: "    return " + FM + "homeExtraIds(map { s/^3rdparty_//; $_ } keys %$HOME_EXTRAS);" },
  { file: /^Skin\/Plugin\.pm$/, from: "sub getHomeExtra3rdPartyItems {\n",
    to: "sub getHomeExtra3rdPartyItems {\n    return " + FM + "homeItems(_ownHomeExtra3rdPartyItems());\n}\n\nsub _ownHomeExtra3rdPartyItems {\n" },
  // row actions: those registered with Material, and Material's shared actions file
  { file: /^Skin\/Plugin\.pm$/, from: "    if ($cmd eq 'plugin-actions') {\n        if (scalar(keys(%{$PLUGIN_CUSTOM_ACTIONS}))>0) {\n            $request->addResult(\"actions\", Encode::decode_utf8(encode_json($PLUGIN_CUSTOM_ACTIONS)));",
    to: "    if ($cmd eq 'plugin-actions') {\n        my $actions = " + FM + "actions($PLUGIN_CUSTOM_ACTIONS);\n        if (scalar(keys(%{$actions}))>0) {\n            $request->addResult(\"actions\", Encode::decode_utf8(encode_json($actions)));" },
  { file: /^Skin\/Plugin\.pm$/, from: "    $response->code(RC_OK);\n    if (-e $filePath) {\n        Slim::Web::HTTP::sendStreamingFile( $httpClient, $response, 'application/json', $filePath, '', 'noAttachment' );",
    to: "    $response->code(RC_OK);\n    my $merged = " + FM + "actionsFile($filePath);\n    if (defined $merged) {\n        utf8::encode($merged) if utf8::is_utf8($merged);\n" +
      "        $response->content_type('application/json');\n        $response->header('Content-Length' => length $merged);\n" +
      "        Slim::Web::HTTP::addHTTPResponse($httpClient, $response, \\$merged, 1, 0);\n" +
      "    } elsif (-e $filePath) {\n        Slim::Web::HTTP::sendStreamingFile( $httpClient, $response, 'application/json', $filePath, '', 'noAttachment' );" },
];

/**
 * Each patch of [list] for [rel] applied to [text]: exactly once, or an error naming it.
 * @param {string} text @param {string} rel @param {Patch[]} [list] @returns {string}
 */
function patch(text, rel, list = PATCHES) {
  let out = text;
  for (const p of list) {
    if (!p.file.test(rel)) continue;
    const n = out.split(p.from).length - 1;
    if (n !== 1) throw new Error(`patch for ${rel} found ${n} times: ${p.from.slice(0, 120)}`);
    out = out.replace(p.from, () => p.to);
  }
  return out;
}

module.exports = { PATCHES, patch };
