// @ts-check
"use strict";
/*
 * THE REST FOLLOWS THE RELEASE MARKED LATEST (item 284): .github/follow-latest.sh, run by release.yml ("latest" ticked)
 * and by latest.yml (Latest set on GitHub's own release page — v1.6.69 was, and neither the website nor the app moved).
 * Run here with stand-ins for gh and git: what it starts, for which release, and what it refuses.
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const os = require("os");
const path = require("path");
const { spawnSync } = require("child_process");
const root = path.join(__dirname, "..");
const read = (/** @type {string} */ f) => fs.readFileSync(path.join(root, f), "utf8");

// gh: releases/latest → $LATEST, the releases list → $RELEASES through the real jq, `release view mallard-vX` → found
// when X is in $APPS, `workflow run …` → a line in $LOG. git show <ref>:… → that ref's versionName ($VN_MAIN for main).
const GH = `#!/usr/bin/env bash
if [ "$1" = api ]; then
  case "$2" in
    */releases/latest) echo "$LATEST" ;;
    */releases\\?per_page=100) echo "$RELEASES" | jq -r "$4" ;;
  esac
elif [ "$1" = release ] && [ "$2" = view ]; then
  for a in $APPS; do [ "mallard-v$a" = "$3" ] && exit 0; done; exit 1
elif [ "$1" = workflow ] && [ "$2" = run ]; then
  echo "$*" >> "$LOG"
fi
`;
const GIT = `#!/usr/bin/env bash
case "$2" in origin/main:*) v="$VN_MAIN" ;; *) v="$VN_TAG" ;; esac
printf '        versionName = "%s" + (testBuild?.let { "-t$it" } ?: "")\\n' "$v"
`;

function run(/** @type {Record<string, string>} */ env, tag = "v1.6.70") {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "follow-"));
  try {
    fs.writeFileSync(path.join(dir, "gh"), GH, { mode: 0o755 });
    fs.writeFileSync(path.join(dir, "git"), GIT, { mode: 0o755 });
    const log = path.join(dir, "log");
    const releases = JSON.stringify((env.TAGS || "v1.6.68 v1.6.69 v1.6.70").split(" ").map((t) => ({ tag_name: t, draft: false, prerelease: false }))
      .concat([{ tag_name: "mallard-v0.7.9", draft: false, prerelease: true }, { tag_name: "v1.7.0", draft: true, prerelease: false }]));
    const r = spawnSync("bash", [path.join(root, ".github/follow-latest.sh"), tag, "refs/tags/" + tag], {
      encoding: "utf8",
      env: { PATH: dir + ":" + process.env.PATH, GH_REPO: "o/r", FOLLOW_WAIT: "0", LOG: log, RELEASES: releases,
        LATEST: "v1.6.70", APPS: "0.7.8", VN_TAG: "0.7.9", VN_MAIN: "0.7.9", ...env },
    });
    const started = fs.existsSync(log) ? fs.readFileSync(log, "utf8").trim().split("\n") : [];
    return { ok: r.status === 0, out: r.stdout + r.stderr, started };
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

test("the release marked Latest, the newest: the website and the app's release start", () => {
  const r = run({});
  assert.equal(r.ok, true, r.out);
  assert.deepEqual(r.started, ["workflow run pages.yml --repo o/r --ref main", "workflow run mallard.yml --repo o/r --ref main -f stable=true"]);
  assert.match(r.out, /Mallard app: releasing v0\.7\.9/);
});

test("the app's version already released: only the website", () => {
  const r = run({ APPS: "0.7.8 0.7.9" });
  assert.equal(r.ok, true, r.out);
  assert.deepEqual(r.started, ["workflow run pages.yml --repo o/r --ref main"]);
  assert.match(r.out, /already released/);
});

test("main's app has moved on: the website, and a warning in place of the wrong app", () => {
  const r = run({ VN_MAIN: "0.8.0" });
  assert.deepEqual(r.started, ["workflow run pages.yml --repo o/r --ref main"]);
  assert.match(r.out, /::warning::Mallard app v0\.7\.9 is this release's, main is at v0\.8\.0/);
});

test("a release that isn't Latest (an edit of its notes): nothing starts", () => {
  const r = run({ LATEST: "v1.6.69" });
  assert.equal(r.ok, true, r.out);
  assert.deepEqual(r.started, []);
  assert.match(r.out, /not the release marked Latest/);
});

test("an older release marked Latest by an edit: nothing goes back, and it says so", () => {
  const r = run({ LATEST: "v1.6.68" }, "v1.6.68");
  assert.equal(r.ok, true, r.out);
  assert.deepEqual(r.started, []);
  assert.match(r.out, /::warning::v1\.6\.68 is marked Latest but v1\.6\.70 is newer/);
  // Numbers, not text: 1.6.100 is newer than 1.6.99.
  const big = run({ LATEST: "v1.6.100", TAGS: "v1.6.99 v1.6.100" }, "v1.6.100");
  assert.equal(big.started[0], "workflow run pages.yml --repo o/r --ref main", big.out);
});

test("both workflows run the one script", () => {
  assert.match(read(".github/workflows/release.yml"), /run: \.github\/follow-latest\.sh "v\$\(jq -r \.version package\.json\)" HEAD/);
  const latest = read(".github/workflows/latest.yml");
  assert.match(latest, /release:\s*\n\s*types: \[published, edited\]/);
  assert.match(latest, /run: \.github\/follow-latest\.sh "\$TAG" "refs\/tags\/\$TAG"/);
  assert.match(latest, /fetch-depth: 0/, "the tag and origin/main are there to read the app's version from");
});

test("a Mallard release publishes the website again once mallard-latest names it (the two ran side by side)", () => {
  const wf = read(".github/workflows/mallard.yml");
  const step = wf.slice(wf.indexOf("- name: Publish a Mallard release"));
  assert.ok(step.indexOf("gh workflow run pages.yml") > step.indexOf("for T in \"$TAG\" mallard-latest"), "pages.yml after mallard-latest is written");
  assert.match(wf, /^permissions:\n {2}contents: write\n {2}actions: write/m, "allowed to start it");
});

test("the website's deploy is tried again in the same attempt when GitHub's Pages fails (item 285)", () => {
  const wf = read(".github/workflows/pages.yml");
  assert.match(wf, /- id: deploy\n\s+uses: actions\/deploy-pages@v4\n\s+continue-on-error: true/, "a failed first deploy doesn't end the run");
  assert.match(wf, /- id: again\n\s+if: steps\.deploy\.outcome == 'failure'\n\s+uses: actions\/deploy-pages@v4/, "tried once more");
  assert.ok(wf.indexOf("sleep") > wf.indexOf("- id: deploy") && wf.indexOf("sleep") < wf.indexOf("- id: again"), "after a pause");
  assert.match(wf, /url: \$\{\{ steps\.deploy\.outputs\.page_url \|\| steps\.again\.outputs\.page_url \}\}/);
});
