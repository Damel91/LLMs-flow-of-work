---
name: flow-doc-worktree
description: Prepare or resume a Markdown Flow of Work project in the current Git worktree. Use for first work in an adopted checkout, worktree switches, or recovery after compaction.
---

# Flow of Work document worktree

1. Establish the project and its authority from the task. This workflow applies
   to an adopted documentary project, not to the framework itself. Do not
   switch an existing Flower-managed project to Markdown because Flower is
   offline or because the repository happens to contain documents.
2. Resolve the real Git worktree with `git rev-parse --show-toplevel`. Check its
   branch and HEAD. From that root read `AGENT.md`, the project overlay and
   `bash tools/flowctl.sh state .`. Use `where` for adapted locations and
   `doctor . --mode workspace` when preparing or diagnosing an installation.
   Do not copy authority files from a sibling worktree.
3. If this checkout lacks the plane, check whether it is an older branch of an
   already adopted project. Report that mismatch without installing over it.
   Use the framework's Starter only for an unadopted project when requested.
4. Follow the route:
   - `manual-bootstrap` or `code-bootstrap`: use the named bootstrap document.
   - `idle`: no implementation packet is active. Explore or define a direction
     only for the task requested.
   - `direction-definition`: continue the selected direction and its open
     decisions. It does not admit execution.
   - `normal-work`: read the registered active diff, its active planning
     section in the IMPL index, the relevant packet and overlapping reviews.
     Follow a selected corrective only for its recorded review finding.
   - Registry error: inspect the reported pointers and records; do not choose
     an active head by date or invent approval.
5. After compaction, verify the scope again before acting. An OpenCode recovery
   note is a shortcut, not an authorization. With no note, repeat the same
   reads. If product intent matters and the vision was not included, read
   `authorities/directions/vision.md` in the current worktree. Run the focused
   checks or `flowctl handoff` before handoff.

The overlay and linked contracts define this project's rules. This procedure
does not redefine its requirements or save independent project state.
