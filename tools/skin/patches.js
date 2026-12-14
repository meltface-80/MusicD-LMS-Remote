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

  // ---- Mallard's look: its dark and light themes, its brass, its fonts (step 3; overlay html/css) ----
  // the default theme and colour, for a browser that has chosen none; Material's own stay in the list
  { file: /^HTML\/[a-z0-9]+\/html\/js\/constants\.js$/, from: "const LMS_DEFAULT_THEME = 'dark';", to: "const LMS_DEFAULT_THEME = 'dark-mallard';" },
  { file: /^HTML\/[a-z0-9]+\/html\/js\/constants\.js$/, from: "const LMS_DEFAULT_COLOR = 'blue';", to: "const LMS_DEFAULT_COLOR = 'mallard';" },
  { file: /^HTML\/[a-z0-9]+\/html\/js\/ui-settings\.js$/, from: "                { key: AUTO_THEME,   label:i18n('Automatic')},\n",
    to: "                { key: AUTO_THEME,   label:i18n('Automatic')},\n                { key:'dark-mallard', label:'Mallard'},\n                { key:'light-mallard', label:'Mallard (' + i18n('Light') + ')'},\n" },
  { file: /^HTML\/[a-z0-9]+\/html\/misc\/colors\.json$/, from: ' "colors":[\n',
    to: ' "colors":[\n  { "key":"mallard",    "color":"#c9a45c", "lcolor":"#8a5a35" },\n' },
  // Automatic follows the system's light or dark in Mallard's two themes
  { file: /^HTML\/[a-z0-9]+\/html\/js\/store\.js$/, from: "function autoTheme() {\n    const prefersLight = window.matchMedia && window.matchMedia('(prefers-color-scheme: light)').matches;\n",
    to: "function autoTheme() {\n    const prefersLight = window.matchMedia && window.matchMedia('(prefers-color-scheme: light)').matches;\n    return prefersLight ? \"light-mallard\" : \"dark-mallard\";\n" },
  // the page's first paint: Mallard's theme, brass, ground colour, and the skin's own stylesheet after Material's
  { file: /^HTML\/[a-z0-9]+\/index\.html$/, from: "  my $theme='dark';\n  my $themeColor='212121';\n", to: "  my $theme='dark-mallard';\n  my $themeColor='17191c';\n" },
  { file: /^HTML\/[a-z0-9]+\/index\.html$/, from: 'html/css/colors/blue.css?r=$version\\" rel=\\"stylesheet\\" id=\\"colorcss\\"',
    to: 'html/css/colors/mallard.css?r=$version\\" rel=\\"stylesheet\\" id=\\"colorcss\\"' },
  { file: /^HTML\/[a-z0-9]+\/index\.html$/, from: '  print("  <link href=\\"html/css/variant/standard.css?r=$version\\" rel=\\"stylesheet\\" id=\\"variantcss\\">\\n");\n',
    to: '  print("  <link href=\\"html/css/variant/standard.css?r=$version\\" rel=\\"stylesheet\\" id=\\"variantcss\\">\\n");\n  print("  <link href=\\"html/css/mallard.css?r=$version\\" rel=\\"stylesheet\\" id=\\"mallardcss\\">\\n");\n' },
  // Lyrion's own pages inside the skin (settings, help): the same theme, brass and fonts
  ...["standardheader", "materialhelpheader"].flatMap((page) => {
    const file = new RegExp("^HTML\\/[a-z0-9]+\\/" + page + "\\.html$");
    return [
      { file, from: "theme = 'dark';\n", to: "theme = 'dark-mallard';\n" },
      { file, from: "theme = prefersLight ? 'light' : 'dark';", to: "theme = prefersLight ? 'light-mallard' : 'dark-mallard';" },
      { file, from: '.href = "[% webroot %]html/css/themes/light.css?r=MATERIAL_VERSION";',
        to: '.href = "[% webroot %]html/css/themes/" + (themeName == "light-mallard" ? themeName : "light") + ".css?r=MATERIAL_VERSION";' },
      { file, from: 'let col = window.localStorage.getItem("lms-mallard::color");', to: 'let col = window.localStorage.getItem("lms-mallard::color") || "mallard";' },
      { file, from: '<link rel="stylesheet" type="text/css" href="[% webroot %]html/css/colors/blue.css?r=MATERIAL_VERSION"/>\n',
        to: '<link rel="stylesheet" type="text/css" href="[% webroot %]html/css/colors/blue.css?r=MATERIAL_VERSION"/>\n<link rel="stylesheet" type="text/css" href="[% webroot %]html/css/mallard.css?r=MATERIAL_VERSION"/>\n' },
    ];
  }),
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
