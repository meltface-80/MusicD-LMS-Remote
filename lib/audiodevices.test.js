"use strict";
// Settings → Audio Devices → a player's page (items 264, 266; owner, 6 Dec: "I want the plugin updates/app updates to stop
// changing the settings for volume control … I want another app to be able to control another app's volume"). The plugin
// no longer sets a phone's player (02:6d:…) to Fixed at every start (Phones.pm _up), and while it is Variable Lyrion's
// volume is the phone's both ways (PhoneLevel.pm, lms-plugin/test/phonelevel.t). So a phone's page offers the Fixed/Variable
// choice again (item 264 had replaced it with "The phone's own"), its info saying what each does for a phone — in both apps,
// with the same words (core AudioDevices, AudioDevicesTest). The web page's own copy is run here on a stand-in page.
const fs = require("fs"), path = require("path"), vm = require("vm");
const root = path.join(__dirname, "..");
let pass = 0, fail = 0;
const ok = (label, cond) => { if (cond) { pass++; console.log("  [PASS]", label); } else { fail++; console.log("  [FAIL]", label); } };

const kt = fs.readFileSync(path.join(root, "android/core/src/main/kotlin/com/musicd/mallard/client/AudioDevices.kt"), "utf8");
const js = fs.readFileSync(path.join(root, "public/audio-devices.js"), "utf8");
for (const name of ["PHONE_VOLUME_INFO"]) {
  const k = kt.match(new RegExp(`const val ${name} = "((?:[^"\\\\]|\\\\.)*)"`));
  const w = js.match(new RegExp(`const ${name} = "((?:[^"\\\\]|\\\\.)*)";`));
  ok(`${name}: the two apps say the same`, !!k && !!w && JSON.parse(`"${k[1]}"`) === JSON.parse(`"${w[1]}"`));
}
ok("core's rule: a phone's Volume control has its own words", /fun prefInfo\(pref: String, phone: Boolean, own: String\): String = if \(phone && pref == "digitalVolumeControl"\) PHONE_VOLUME_INFO else own/.test(kt));
ok("…which say updates never change it", /PHONE_VOLUME_INFO = "[^"]*Updates never change this choice/.test(kt));
const dev = fs.readFileSync(path.join(root, "android/app/src/main/java/com/musicd/mallard/SettingsDevice.kt"), "utf8");
ok("Mallard's page offers every pref row the player has, the phone's Volume control too", /PREF_ROWS\.filter \{ prefs\.has\(it\.pref\) && !prefs\.isNull\(it\.pref\) \}/.test(dev) && !/prefShown/.test(dev));
ok("…a row's info through prefInfo", /info\(AudioDevices\.prefInfo\(row\.pref, phone, row\.info\)\)/.test(dev) && !/AudioDevices\.PHONE_VOLUME\b(?!_)/.test(dev));

// The web page's player page, drawn for a phone and for a Squeezebox from one Lyrion answer.
async function page(id) {
  const els = {};
  const el = () => ({ innerHTML: "", textContent: "", children: [], classList: { contains: () => false }, setAttribute() {}, addEventListener() {} });
  const sandbox = {
    window: {}, console,
    document: { getElementById: (k) => (els[k] = els[k] || el()), addEventListener() {}, querySelector: () => null, activeElement: null },
    setInterval: () => 0, clearInterval() {}, setTimeout, encodeURIComponent,
    fetch: async (url) => ({ ok: true, json: async () => (/\/settings$/.test(url)
      ? { name: "Test", model: "m", power: true, modes: { shuffle: 0, repeat: 0 }, prefs: { replayGainMode: 0, digitalVolumeControl: 0, powerOnResume: "PauseOff-NoneOn" } }
      : { enabled: false }) }),
  };
  sandbox.window.__settingsShow = () => {};
  vm.runInNewContext(js, sandbox);
  sandbox.window.__audioDevices.openDevice(id);
  await new Promise((r) => setTimeout(r, 20));
  return els["ad-dev-body"].innerHTML;
}
(async () => {
  const phone = await page("02:6d:dd:b2:77:23"), box = await page("00:04:20:aa:bb:cc");
  ok("a phone's page offers the Fixed/Variable choice", /data-ad="pref:digitalVolumeControl"/.test(phone) && /Fixed at 100%/.test(phone) && !phone.includes("The phone&#39;s own"));
  ok("…its info says what each does for a phone", phone.includes("Lyrion&#39;s volume is the phone&#39;s") && phone.includes("Updates never change this choice"));
  ok("…its other Lyrion settings stay", /data-ad="pref:replayGainMode"/.test(phone) && /data-ad="pref:powerOnResume"/.test(phone));
  ok("a Squeezebox's page: the choice with Lyrion's own words", /data-ad="pref:digitalVolumeControl"/.test(box) && box.includes("Fix the output at 100%") && !box.includes("Lyrion&#39;s volume is the phone&#39;s"));
  console.log(fail ? `\n${fail} FAILED (${pass} passed)` : `\n${pass}/${pass} Audio Devices checks hold.`);
  process.exit(fail ? 1 : 0);
})();
