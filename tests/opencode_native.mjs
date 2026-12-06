import assert from "node:assert/strict";
import { execFileSync, spawn } from "node:child_process";
import { randomUUID } from "node:crypto";
import { once } from "node:events";
import { createServer } from "node:http";
import { copyFile, mkdir, mkdtemp, readFile, realpath, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { setTimeout as pause } from "node:timers/promises";
import { fileURLToPath } from "node:url";

const binary = process.argv[2];
assert.ok(binary, "Pass the absolute path to the OpenCode CLI.");
const tests = fileURLToPath(new URL(".", import.meta.url));
const root = await realpath(await mkdtemp(join(tmpdir(), "flow-native-")));
const fixture = join(root, "fixture repo");
const home = join(root, "home"), config = join(root, "opencode.json"), password = randomUUID();
const env = {
  PATH: process.env.PATH, HOME: home, PWD: fixture, TMPDIR: join(root, "tmp"),
  GIT_CONFIG_GLOBAL: "/dev/null", GIT_CONFIG_NOSYSTEM: "1",
  OPENCODE_CONFIG: config, OPENCODE_CONFIG_DIR: join(root, "config"),
  OPENCODE_TEST_HOME: home, OPENCODE_DISABLE_AUTOUPDATE: "1", OPENCODE_DISABLE_MODELS_FETCH: "1",
  OPENCODE_PASSWORD: password, OPENCODE_SERVER_PASSWORD: password,
};
for (const key of ["XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME", "XDG_CACHE_HOME"]) env[key] = join(root, key);

let host, hostUrl, output = "", providerFailure, phase = 0, summaries = 0;
const turns = new Map(), checkpoints = [];
const provider = createServer(async (req, res) => {
  try {
    let raw = "";
    for await (const chunk of req) raw += chunk.toString();
    const messages = JSON.parse(raw).messages;
    const summarizing = /You MUST summarize the conversation|Update the existing checkpoint in the conversation above/.test(JSON.stringify(messages));
    if (summarizing) summaries++;
    else turns.set(phase, messages.filter(message => message.role === "system").map(message => message.content).join("\n"));
    const chunk = (delta, finish) => JSON.stringify({
      id: randomUUID(), object: "chat.completion.chunk", model: "fixture",
      choices: [{ index: 0, delta, finish_reason: finish }],
    });
    const content = summarizing ? "## Objective\nVerify recovery.\n## Work State\nInitial turn complete." : "Fixture response.";
    res.writeHead(200, { "Content-Type": "text/event-stream" });
    res.write("data: " + chunk({ role: "assistant", content }, null) + "\n\n");
    res.end("data: " + chunk({}, "stop") + "\n\ndata: [DONE]\n\n");
  } catch (error) {
    providerFailure = error;
    res.writeHead(500).end("Synthetic provider error");
  }
});

async function waitFor(fn, label) {
  const deadline = Date.now() + 25000;
  while (Date.now() < deadline) {
    if (providerFailure) throw providerFailure;
    if (host?.exitCode != null) throw new Error("OpenCode exited while waiting for " + label);
    if (await fn()) return;
    await pause(125);
  }
  throw new Error("Timed out waiting for " + label);
}

async function api(path, body) {
  const response = await fetch(hostUrl + "/api/" + path, {
    headers: { Authorization: "Basic " + Buffer.from("opencode:" + password).toString("base64"),
      "Content-Type": "application/json" },
    method: body === undefined ? "GET" : "POST",
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(10000),
  });
  assert.ok(response.ok, "Isolated OpenCode API " + path + " returned " + response.status);
  const text = await response.text();
  return text ? JSON.parse(text).data : null;
}

try {
  await Promise.all([home, env.TMPDIR, env.OPENCODE_CONFIG_DIR].map(path => mkdir(path)));
  execFileSync("python3", ["-B", "-c",
    "import sys; from pathlib import Path; sys.path.insert(0,sys.argv[1]); from test_documentary_plane import install_fixture; install_fixture(Path(sys.argv[2]))",
    tests, fixture], { env });
  const plugins = join(fixture, ".opencode", "plugins");
  await mkdir(plugins, { recursive: true });
  await copyFile(fileURLToPath(new URL("../integrations/opencode/flow-doc-context.js", import.meta.url)), join(plugins, "flow-doc-context.js"));
  const git = (...args) => execFileSync("git", ["-c", "core.hooksPath=/dev/null", "-c", "user.name=Flow fixture",
    "-c", "user.email=fixture@example.invalid", ...args], { cwd: fixture, env, encoding: "utf8" }).trim();
  git("init", "-q");
  git("add", ".");
  git("commit", "-qm", "Initial fixture");

  provider.listen(0, "127.0.0.1");
  await once(provider, "listening");
  await writeFile(config, JSON.stringify({
    share: "disabled", update: "disable", snapshots: false, warming: false,
    permissions: [{ action: "*", resource: "*", effect: "allow" }],
    providers: { fixture: { package: "@opencode/ai/providers/openai-compatible",
      settings: { baseURL: "http://127.0.0.1:" + provider.address().port + "/v1", apiKey: "synthetic" },
      models: { fixture: { limit: { context: 32768, output: 1024 }, capabilities: { tools: true } } } } },
  }));
  const version = execFileSync(binary, ["--version"], { cwd: fixture, env, encoding: "utf8" }).trim();
  host = spawn(binary, ["serve", "--hostname", "127.0.0.1", "--port", "0"], { cwd: fixture, env, stdio: ["ignore", "pipe", "pipe"] });
  host.stdout.on("data", chunk => { output += chunk.toString(); });
  host.stderr.on("data", chunk => { output += chunk.toString(); });
  await waitFor(() => hostUrl = output.match(/http:\/\/127\.0\.0\.1:\d+/)?.[0], "server address");
  const session = await api("session", { title: "Flow documentary fixture", model: { providerID: "fixture", id: "fixture" },
    location: { directory: fixture } });
  assert.equal(session.location.directory, fixture);
  const sessionPath = "session/" + session.id;
  const idle = async () => Object.keys(await api("session/active")).length === 0;
  await api(sessionPath + "/prompt", { text: "Initial isolated turn." });
  await waitFor(async () => turns.has(0) && await idle(), "initial turn");
  assert.doesNotMatch(turns.get(0), /Flow of Work documentary recovery/);

  const index = join(fixture, "authorities/diffs/REQUIREMENTS_DIFF_INDEX.md");
  const initial = await readFile(index, "utf8");
  const direction = "authorities/directions/DIRECTION-FIXTURE.md";
  await writeFile(join(fixture, direction), "# Fixture direction\nPRIVATE_BODY_NOT_INJECTED\n");
  async function compact(number) {
    phase = number;
    await api(sessionPath + "/compact", {});
    await waitFor(async () => {
      const current = (await api(sessionPath + "/context")).findLast(entry => entry.type === "compaction");
      if (!current || checkpoints.includes(current.id)) return false;
      assert.notEqual(current.status, "failed");
      if (current.status !== "completed") return false;
      checkpoints.push(current.id);
      return true;
    }, "native compaction");
    await waitFor(idle, "compaction idle");
    if (!turns.has(phase)) await api(sessionPath + "/prompt", { text: "Resume the isolated fixture." });
    await waitFor(async () => turns.has(phase) && await idle(), "resumed model request");
    return turns.get(phase);
  }
  await writeFile(index, initial.replace("| Direction in definition | none |", "| Direction in definition | " + direction + " |"));
  const first = await compact(1);
  assert.match(first, /Route: direction-definition/);
  assert.ok(first.includes(direction));
  assert.match(first, /^> Maintainers need a clear origin for work\.$/m);
  assert.doesNotMatch(first, /PRIVATE_BODY_NOT_INJECTED/);
  const name = "REQUIREMENTS_DIFF_v1.1-FIXTURE.md";
  await writeFile(join(fixture, "authorities/diffs/", name), "# Fixture diff\n");
  await writeFile(index, initial.replace("| Active diff | none |", "| Active diff | " + name + " |")
    .replace("| Active state | none |", "| Active state | active head |")
    .replace("| none | none | none | No active or historical diffs have been registered yet |",
      "| " + name + " | fixture | active head | Fixture |"));
  await writeFile(join(fixture, "authorities/directions/vision.md"), "# Revised vision\n\nKeep project decisions recoverable.\n");
  const second = await compact(2);
  assert.match(second, /Route: normal-work/);
  assert.ok(second.includes(name));
  assert.ok(!second.includes(direction));
  assert.match(second, /^> Keep project decisions recoverable\.$/m);
  assert.doesNotMatch(second, /Maintainers need a clear origin for work\./);
  phase = 3;
  await api(sessionPath + "/prompt", { text: "Ordinary turn after recovery." });
  await waitFor(async () => turns.has(3) && await idle(), "ordinary turn");
  assert.doesNotMatch(turns.get(3), /Flow of Work documentary recovery/);
  assert.equal(summaries, 2);
  console.log(JSON.stringify({ version, checkpoints: checkpoints.length, directionRecovered: true,
    activeDiffRecovered: true, currentVisionRecovered: true, ordinaryTurnDeduped: true, provider: "isolated synthetic" }));
} finally {
  if (host && host.exitCode === null && host.signalCode === null) {
    const exited = once(host, "exit");
    host.kill("SIGTERM");
    const timer = setTimeout(() => host.kill("SIGKILL"), 3500);
    try { await exited; } finally { clearTimeout(timer); }
  }
  provider.closeAllConnections();
  if (provider.listening) await new Promise(resolve => provider.close(resolve));
  await rm(root, { recursive: true, force: true });
}
