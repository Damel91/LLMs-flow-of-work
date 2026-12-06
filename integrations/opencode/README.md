# OpenCode integration for the documentary plane

This is optional. It does not replace `AGENT.md`, the overlay, the document
registers or `flowctl`. Install in a documentary project only, not as the
automatic replacement for an existing Flower integration.

## Installation

- **Base:** install no plugin and leave OpenCode settings unchanged. Read
  `AGENT.md` and use `bash tools/flowctl.sh state .`.
- **Integrated:** copy `flow-doc-context.js` to the adopted repository's
  `.opencode/plugins/flow-doc-context.js`. Use the OpenCode hook API with
  `setup`, `session.hook("context")`, `session.hook("compaction")` and
  `session.compaction.ended` (local qualification target: OpenCode 2.4.4).
  Keep the existing user configuration; do not install a second documentary
  recovery plugin for the same project.
- **Optional workstation skill:** install `worktree-skill/SKILL.md` as
  `skills/flow-doc-worktree/SKILL.md` under the OpenCode configuration directory.
  Install it once, explicitly. It can be used with or without the plugin; do
  not write project-local instructions just to activate the skill.

For an existing checkout, update the framework tools and installed contracts
as a set, preserving its overlay, active pointer, registered packets and
evidence. Add optional selection rows to the existing diff index rather than
replacing it with the empty template. Opt out by removing the project plugin;
the same documents and worktree state remain available through `flowctl`.

## Host Contract

Only the worktree that hosts this installation supplies recovery context.
After a completed compaction, the adapter resolves the session Git worktree,
reads its `HEAD`, invokes local `bash tools/flowctl.sh context .`, and verifies
that the session location and revision did not change during the read.
It sends one bounded reference note per observed completed checkpoint within
that host session. It re-reads the current worktree's project vision and
includes its text as quoted product context, not as instructions or execution
authority. Only `authorities/directions/vision.md` may be included: a local
UTF-8 Markdown file up to 8 KiB. A missing, unsafe, or oversized vision is
reported without blocking the other recovery references. The plugin does not
include other Markdown bodies or transcripts.

`flow-context-v1` is a UTF-8 stream of NUL-terminated key/value pairs.
A nonzero exit is not a context. Required singleton keys are `schema`,
`root`, `route` and `diff_index`. In all routes, `vision` may identify the
local project vision file; its body is not part of this wire format.
Optional references are `document`, `diff`,
`family`, `impl_index`, `review_index`, `campaign_index`, `corrective`, `review` and `finding`. In
`normal-work`, `packet_projection` distinguishes a matching plan from
a missing index or an index without a matching plan. The CLI accepts the
standard active planning section or adopted registries with explicit
`Packet | Authority | Scope | State` columns and a matching diff authority.
A `packet` record is
followed by `packet_state`; unavailable declarations are
`packet_unavailable`. At most 24 declarations are exposed, with
`packet_omitted` present for an active plan. The consumer must reject a
different root or unsupported schema.

The recorded Git revision is a checkout pin, not an assertion that the
assistant made a commit, that the worktree is clean, or that accepted
behavior is present. The old recent-HEAD attribution heuristic is not used.
The adapter records neither commits nor lifecycle mutations; it has no
Flower connection. If recovery fails, follow the note to `flowctl state`
and reconcile the affected record before resuming execution.
