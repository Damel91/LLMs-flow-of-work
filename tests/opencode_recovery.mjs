import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { readFileSync, symlinkSync, unlinkSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

const [base, integrated] = process.argv.slice(2);
const original = "REQUIREMENTS_DIFF_v1.1-SAMPLE.md";
const successor = "REQUIREMENTS_DIFF_v1.2-SAMPLE.md";
const plugin = (await import(pathToFileURL(join(integrated, ".opencode/plugins/flow-doc-context.js")))).default;
const hooks = new Map(), sessions = new Map([["fixture", integrated], ["sibling", base]]);
let checkpoint;
const ctx = {
  location: { directory: integrated },
  event: { async *subscribe() {} },
  session: {
    hook(name, callback) {
      hooks.set(name, callback);
      return { dispose() { hooks.delete(name); } };
    },
    get: async ({ sessionID }) => ({ location: { directory: sessions.get(sessionID) } }),
    context: async () => checkpoint ? [{ type: "compaction", status: "completed", id: checkpoint }] : [],
  },
};

async function observe(sessionID = "fixture") {
  const event = { sessionID, system: [] };
  await hooks.get("context")(event);
  return event.system.map(part => part.text).join("\n");
}

const gitArgs = ["-c", "core.hooksPath=/dev/null", "-c", "user.name=Flow fixture", "-c", "user.email=fixture@example.invalid"];
const git = (...args) => execFileSync("git", [...gitArgs, ...args], { cwd: integrated, encoding: "utf8" }).trimEnd();
const before = git("rev-parse", "HEAD");
const vision = join(integrated, "authorities/directions/vision.md");
const dispose = await plugin.setup(ctx);
try {
  assert.equal(await observe(), "");
  hooks.get("compaction")({ sessionID: "fixture" });
  checkpoint = "first";
  const first = await observe();
  assert.match(first, /Route: normal-work/);
  assert.ok(first.includes(original));
  assert.match(first, /IMPL-1-BASE\.md \(Pending acceptance\)/);
  assert.match(first, /^> Maintainers need a clear origin for work\.$/m);
  assert.ok(first.includes("Checkout HEAD (not a session commit): " + before));
  assert.equal(await observe(), "");

  const dryRun = spawnSync("git", [...gitArgs, "commit", "-q", "--dry-run", "-m", "Not written"], { cwd: integrated });
  assert.ifError(dryRun.error);
  assert.equal(git("rev-parse", "HEAD"), before);

  const diffs = join(integrated, "authorities/diffs");
  const index = join(diffs, "REQUIREMENTS_DIFF_INDEX.md");
  writeFileSync(join(diffs, successor), "# Alternate worktree diff\n");
  writeFileSync(index, readFileSync(index, "utf8").replaceAll(original, successor));
  writeFileSync(vision, "# Revised vision\n\nKeep project decisions recoverable.\n");
  hooks.get("compaction")({ sessionID: "fixture" });
  checkpoint = "second";
  const second = await observe();
  assert.ok(second.includes(successor));
  assert.ok(!second.includes(original));
  assert.ok(!second.includes("IMPL-1-BASE.md"));
  assert.ok(second.includes("No matching packet plan projected."));
  assert.ok(second.includes("Checkout HEAD (not a session commit): " + before));
  assert.ok(!second.includes("Not written"));
  assert.match(second, /^> Keep project decisions recoverable\.$/m);
  assert.doesNotMatch(second, /Maintainers need a clear origin for work\./);
  assert.match(await observe("sibling"), /recovery unavailable/);

  writeFileSync(vision, "Oversized vision marker ".repeat(512));
  hooks.get("compaction")({ sessionID: "fixture" });
  checkpoint = "third";
  const oversized = await observe();
  assert.ok(oversized.includes(successor));
  assert.match(oversized, /vision\.md exceeds 8 KiB/);
  assert.doesNotMatch(oversized, /Oversized vision marker/);

  unlinkSync(vision);
  symlinkSync(join(base, "authorities/directions/vision.md"), vision);
  hooks.get("compaction")({ sessionID: "fixture" });
  checkpoint = "fourth";
  const unscoped = await observe();
  assert.ok(unscoped.includes(successor));
  assert.match(unscoped, /Project vision not available/);
  assert.doesNotMatch(unscoped, /Maintainers need a clear origin for work\./);

  writeFileSync(index, readFileSync(index, "utf8").replace("| Active diff | " + successor + " |", "| Active diff | none |")
    .replace("| Active state | active head |", "| Active state | none |"));
  hooks.get("compaction")({ sessionID: "fixture" });
  checkpoint = "fifth";
  const blocked = await observe();
  assert.match(blocked, /recovery unavailable/);
  assert.ok(!blocked.includes(successor));
  assert.equal(await observe(), "");
} finally {
  await dispose();
}
