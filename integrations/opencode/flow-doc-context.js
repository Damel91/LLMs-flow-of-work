import { execFile } from "node:child_process";
import { realpath, stat } from "node:fs/promises";
import { isAbsolute, join, relative, sep } from "node:path";
import { promisify } from "node:util";

const exec = promisify(execFile);
const routes = new Set(["manual-bootstrap", "code-bootstrap", "idle", "direction-definition", "normal-work"]);
const pointerKeys = ["document", "diff", "diff_index", "impl_index", "corrective", "review", "review_index", "campaign_index"];

function inScope(root, path) {
  const rel = relative(root, path);
  return rel && !isAbsolute(rel) && rel !== ".." && !rel.startsWith(".." + sep);
}

function projection(text, root) {
  const parts = text.split("\0");
  if (parts.pop() !== "" || parts.length % 2 !== 0) throw new Error("malformed context");
  const fields = new Map(), packets = [], unavailable = [];
  for (let i = 0; i < parts.length; i += 2) {
    const [key, value] = [parts[i], parts[i + 1]];
    if (key === "packet") {
      if (parts[i + 2] !== "packet_state") throw new Error("missing packet state");
      packets.push([value, parts[i + 3]]);
      i += 2;
    } else if (key === "packet_unavailable") {
      unavailable.push(value);
    } else {
      if (fields.has(key)) throw new Error("duplicate context field");
      fields.set(key, value);
    }
  }
  if (fields.get("schema") !== "flow-context-v1" || fields.get("root") !== root ||
      !routes.has(fields.get("route")) || !fields.has("diff_index") || packets.length + unavailable.length > 24) {
    throw new Error("unsupported scope");
  }
  return { fields, packets, unavailable };
}

function safeText(value, max = 180) {
  return value.replace(/[\x00-\x1f\x7f]/g, " ").slice(0, max);
}

async function recover(ctx, id, signal) {
  const session = await ctx.session.get({ sessionID: id }, { signal });
  const sessionDir = await realpath(session.location.directory);
  const env = { ...process.env };
  for (const name of ["GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE"]) delete env[name];
  const options = { cwd: sessionDir, signal, encoding: "utf8", maxBuffer: 128 * 1024, env };
  const git = async (...args) => (await exec("git", args, options)).stdout.trimEnd();
  const [repoPath, host] = await Promise.all([
    git("rev-parse", "--show-toplevel"), realpath(ctx.location.directory),
  ]);
  const root = await realpath(repoPath);
  if (host !== root && !inScope(root, host)) throw new Error("session is outside this plugin's worktree");
  const tool = await realpath(join(root, "tools", "flowctl.sh"));
  if (!inScope(root, tool) || !(await stat(tool)).isFile()) throw new Error("flowctl is outside the worktree");
  const revision = await git("rev-parse", "--verify", "HEAD");
  if (!/^[0-9a-f]{40}(?:[0-9a-f]{24})?$/.test(revision)) throw new Error("unresolved Git revision");
  const output = await exec("bash", [tool, "context", "."], { ...options, cwd: root });
  const data = projection(output.stdout, root);
  const paths = [...pointerKeys.filter(key => data.fields.has(key)).map(key => data.fields.get(key)),
    ...data.packets.map(([path]) => path)];
  const cleanPaths = new Map(await Promise.all(paths.map(async path => {
    if (!isAbsolute(path)) throw new Error("unscoped document");
    const actual = await realpath(path);
    if (!inScope(root, actual) || !(await stat(actual)).isFile()) throw new Error("document is outside the worktree");
    return [path, safeText(relative(root, actual), 300)];
  })));
  const current = await ctx.session.get({ sessionID: id }, { signal });
  if (await git("rev-parse", "--verify", "HEAD") !== revision ||
      await realpath(current.location.directory) !== sessionDir) throw new Error("scope moved while reading");

  const { fields, packets, unavailable } = data;
  const lines = [
    "# Flow of Work documentary recovery",
    "Checkout HEAD (not a session commit): " + revision,
    "Route: " + fields.get("route"),
  ];
  for (const [key, label] of [
    ["diff_index", "Diff register"], ["document", "Current document"], ["impl_index", "Implementation register"],
    ["corrective", "Review corrective"], ["review", "Review"], ["review_index", "Review register"],
    ["campaign_index", "Verification and acceptance register"],
  ]) {
    if (fields.has(key)) lines.push(label + ": " + cleanPaths.get(fields.get(key)));
  }
  if (fields.has("finding")) lines.push("Finding: " + safeText(fields.get("finding")));
  if (fields.has("family")) lines.push("Implementation family: " + safeText(fields.get("family")));
  for (const [path, state] of packets) {
    lines.push("- " + cleanPaths.get(path) + (state ? " (" + safeText(state) + ")" : ""));
  }
  for (const ref of unavailable) lines.push("- Declared packet unavailable: " + safeText(ref));
  if (fields.has("packet_projection") && fields.get("packet_projection") !== "active-plan") {
    lines.push("No matching packet plan projected. Read the current diff and implementation register.");
  }
  const omitted = fields.get("packet_omitted") ?? "0";
  if (/^[1-9]\d*$/.test(omitted)) lines.push(omitted + " more packet declarations; see the implementation register.");
  if (["idle", "direction-definition"].includes(fields.get("route"))) {
    lines.push("No implementation packet is active. Continue definition only as requested.");
  }
  lines.push("Verify these references before acting. This snapshot does not admit execution, verify work, or grant acceptance.");
  return lines.join("\n");
}

export default {
  id: "flow-doc-context",
  async setup(ctx) {
    const sessions = new Map(), registrations = [];
    const lifecycle = new AbortController();
    const stateFor = id => {
      if (!sessions.has(id)) {
        if (sessions.size >= 256) sessions.delete(sessions.keys().next().value);
        sessions.set(id, { generation: 0, checked: false, seen: undefined });
      }
      return sessions.get(id);
    };
    const rearm = id => {
      const state = stateFor(id);
      state.generation++;
      state.checked = false;
    };
    const dispose = async () => {
      lifecycle.abort();
      for (const registration of registrations.reverse()) await Promise.resolve(registration?.dispose?.()).catch(() => {});
      sessions.clear();
    };
    async function watch() {
      for await (const event of ctx.event.subscribe({ types: ["session.compaction.ended"], signal: lifecycle.signal })) {
        if (lifecycle.signal.aborted) return;
        if (event.type === "session.compaction.ended" && event.data?.sessionID) rearm(event.data.sessionID);
      }
    }

    try {
      registrations.push(await ctx.session.hook("compaction", event => rearm(event.sessionID)));
      registrations.push(await ctx.session.hook("context", async event => {
        const id = event.sessionID, state = stateFor(id), generation = state.generation;
        if (state.checked) return;
        const signal = AbortSignal.any([lifecycle.signal, AbortSignal.timeout(6000)]);
        const current = () => sessions.get(id) === state && generation === state.generation && !lifecycle.signal.aborted;
        let checkpoint;
        try {
          const entries = await ctx.session.context({ sessionID: id }, { signal });
          if (!current()) return;
          checkpoint = entries.findLast(entry => entry.type === "compaction");
        } catch {
          return;
        }
        if (checkpoint?.status === "running") return;
        if (checkpoint?.status !== "completed" || !checkpoint.id || checkpoint.id === state.seen) {
          state.checked = true;
          return;
        }
        let text;
        try {
          text = await recover(ctx, id, signal);
        } catch {
          text = "# Flow of Work documentary recovery unavailable\nRun bash tools/flowctl.sh state . in this session's worktree. Resolve reported scope or register errors before execution.";
        }
        if (!current() || state.seen === checkpoint.id) return;
        state.seen = checkpoint.id;
        state.checked = true;
        event.system.push({ type: "text", text });
      }));
      void watch().catch(() => {});
    } catch (error) {
      await dispose();
      throw error;
    }
    return dispose;
  },
};
